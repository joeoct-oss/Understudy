//
//  AnswerJob.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// What the session is given for a request: the server's answer, the request that got it, with
/// that request's timeout, and the request a redirect sends the session to, which the session is
/// asked to follow.
///
/// Conformances:
/// - `Sendable`, so the task that answers the request can hand it to the delivery queue: a
///   ``ServedAnswer``, requests and a duration, all `Sendable`.
struct AnswerReply: Sendable {
    /// The server's answer.
    let served: ServedAnswer

    /// The request that got it: the last one the stub followed a redirect to, else the request
    /// itself. The response names its URL, and its method decides the length header.
    let answered: URLRequest

    /// The timeout of ``answered``, which a paced body gives way to, or `nil` for none.
    let timeout: Duration?

    /// The request the session is asked to follow to instead of getting the answer, as on Apple
    /// platforms when no delegate can refuse it; `nil` for any other answer.
    let redirect: URLRequest?
}

/// One request's way through the server: the request as the stub records it, the server that
/// answers it, and every redirect the stub follows for the session.
///
/// Conformances:
/// - `Sendable`, so the task that answers the request can take it: its fields are `Sendable`
///   constants.
struct AnswerJob: Sendable {
    /// The request in its canonical form.
    let request: URLRequest

    /// The request as recorded, or the error reading its body failed with.
    let reading: Result<RecordedRequest, any Error>

    /// The slot of the server that answers it.
    let slot: Int

    /// The request's timeout on the server's clock, or `nil` for none.
    let timeout: Duration?

    /// The timeout the task's session gives its requests, in seconds, or `nil` where the session
    /// can't be found, read again for each request a redirect sends.
    let sessionTimeout: TimeInterval?

    /// The headers the task's session adds to each request a redirect sends, by name.
    let sessionHeaders: [String: String]

    /// The file the stub writes a download to, as on Linux; `nil` for any other request.
    let downloadFile: DownloadFile?

    /// Who decides on each redirect the stub follows.
    let decider: RedirectDecider

    /// Records `request`, sent by the task `place` is of, for the server in `slot`, with the
    /// timeout read from the request and the task's session. Call it on the task's queue, where the
    /// loading system starts the request.
    init(request: URLRequest, slot: Int, downloadFile: DownloadFile?, place: TaskPlace) {
        self.request = request
        reading = Result { try RecordedRequest(request) }
        self.slot = slot
        // Read once, since a session gives a new copy of its configuration each time.
        let configuration = place.session?.configuration
        sessionTimeout = configuration?.timeoutIntervalForRequest
        timeout = requestTimeout(of: request, sessionTimeout: sessionTimeout)
        sessionHeaders = UnderstudyHTTP.sessionHeaders(in: configuration)
        self.downloadFile = downloadFile
        decider = RedirectDecider(for: place)
    }

    /// What the session is given: the server's answer, after every redirect the stub follows; on
    /// Apple platforms, when no delegate can refuse a redirect, the answer with the request the
    /// redirect goes to, which the session follows.
    ///
    /// On Linux, Foundation stops the process when a protocol asks it to follow a redirect, so
    /// the stub always follows it. Apple's session can be asked, but it doesn't tell the protocol
    /// that its delegate refused, and a 3xx sent in case it does can end a request the session is
    /// following. So the stub asks a delegate that can refuse itself.
    func reply() async -> AnswerReply {
        let served = await answer(reading, inSlot: slot, timeout: timeout, downloadFile: downloadFile)
        #if !canImport(FoundationNetworking)
            if !decider.hasDelegate {
                let redirect = served.response.flatMap { response in
                    redirectedRequest(for: response, after: request, body: recordedBody(of: reading))
                }
                return AnswerReply(served: served, answered: request, timeout: timeout, redirect: redirect)
            }
        #endif
        return await followingRedirects(of: served)
    }

    /// `served`, the server's answer, with every redirect in it followed as Foundation's own
    /// loader follows one: each new request is decided by ``decider``, then answered by the
    /// server, within its own timeout, and recorded on its route. A refused redirect gives the
    /// 3xx; the 21st redirect in a row fails with `URLError(.httpTooManyRedirects)`; a request
    /// cancelled while its redirect is decided fails as cancelled at once, without waiting for
    /// the delegate or reaching the server again.
    private func followingRedirects(of served: ServedAnswer) async -> AnswerReply {
        // `var` because each followed redirect replaces the answer and the request, with its
        // record and timeout.
        var current = (served: served, request: request, reading: reading, timeout: timeout)
        // `var` because each followed redirect counts.
        var followedCount = 0
        while let response = current.served.response,
            let next = redirectedRequest(
                for: response,
                after: current.request,
                body: recordedBody(of: current.reading)
            ),
            let redirect = redirectResponse(response, answering: current.request)
        {
            guard followedCount < redirectLimit else {
                return failing(with: URLError(.httpTooManyRedirects), after: current.served, at: current.request)
            }
            let decision = await decider.decide(on: redirect, next: next)
            guard !Task.isCancelled else {
                return failing(with: CancellationError(), after: current.served, at: current.request)
            }
            guard let chosen = decision?.adding(sessionHeaders) else {
                break
            }
            followedCount += 1
            let chosenReading = Result { try RecordedRequest(chosen) }
            let chosenTimeout = requestTimeout(of: chosen, sessionTimeout: sessionTimeout)
            let followed = await answer(
                chosenReading,
                inSlot: slot,
                timeout: chosenTimeout,
                downloadFile: downloadFile
            )
            current = (followed, chosen, chosenReading, chosenTimeout)
        }
        return AnswerReply(
            served: current.served,
            answered: current.request,
            timeout: current.timeout,
            redirect: nil
        )
    }

    /// A reply that fails with `error`, given when `served` was, for `request`.
    private func failing(with error: any Error, after served: ServedAnswer, at request: URLRequest) -> AnswerReply {
        let failure = ServedAnswer(outcome: .failure(error), answeredAt: served.answeredAt, download: nil)
        return AnswerReply(served: failure, answered: request, timeout: nil, redirect: nil)
    }
}

extension ServedAnswer {
    /// The answer, or `nil` when the request fails.
    var response: StubResponse? {
        guard case .success(let response) = outcome else {
            return nil
        }
        return response
    }
}

/// The answer of the server in `slot` for the request `reading` recorded, given within `timeout`
/// on the server's clock, or the error that reading its body failed with. `downloadFile` is
/// passed on to the server.
private func answer(
    _ reading: Result<RecordedRequest, any Error>,
    inSlot slot: Int,
    timeout: Duration?,
    downloadFile: DownloadFile?
) async -> ServedAnswer {
    switch reading {
    case .success(let recorded):
        await ServerRegistry.shared.answer(recorded, inSlot: slot, timeout: timeout, downloadFile: downloadFile)
    case .failure(let error):
        ServedAnswer(outcome: .failure(error), answeredAt: ServerInstant(nowOn: ContinuousClock()), download: nil)
    }
}
