//
//  PacedDelivery.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// How the parts of a paced body are timed: the wait before each, the instant on the server's
/// clock they count from, and the request's timeout, which a wait that reaches it gives way to.
///
/// Conformances:
/// - `Sendable`, so the task that answers the request holds it: durations and a
///   ``ServerInstant``.
struct Pacing: Sendable {
    /// The wait before each part.
    let interval: Duration

    /// When the server answered, which the first wait counts from. Each part is due a whole
    /// number of waits after it, so a test that advances the clock before a wait starts still
    /// gets the part on time.
    let start: ServerInstant

    /// The request's timeout, or `nil` for none.
    let timeout: Duration?

    /// The timeout, when the wait before a part reaches it, so the request times out first.
    var timeoutFirst: Duration? {
        timeout.flatMap { limit in limit <= interval ? limit : nil }
    }
}

/// Gives a request's session a response whose body is paced: the status and headers at once, then
/// each part once its wait has passed on the server's clock, then the end of the body or its
/// scripted failure. A wait that reaches the request's timeout fails the request with
/// `URLError(.timedOut)` once the timeout passes, after the parts already sent, as a real session
/// does when a server goes quiet. A reader that takes the body whole gets the parts joined at the
/// end. A cancel during a wait sends nothing more; any other error from the server's clock during
/// a wait fails the request with it.
///
/// Every callback runs on ``deliveryQueue``, a serial queue, so the parts keep their order, and
/// goes through ``gate``, so none runs once the loading attempt is stopped.
///
/// Conformances:
/// - `Sendable`, so the task that answers the request runs it: every field is a `Sendable`
///   constant.
struct PacedDelivery: Sendable {
    /// The response, with its parts.
    let response: StubResponse

    /// How the parts are timed.
    let pacing: Pacing

    /// The request the response answers, as ``AnswerReply/answered``.
    let answered: URLRequest

    /// The protocol instance the request is loading in.
    let request: LoadingRequest

    /// The download whose file the stub writes, as on Linux, or `nil`.
    let download: StubDownload?

    /// The gate of this loading attempt.
    let gate: DeliveryGate

    /// The serial queue every callback runs on: the queue the loading system runs the session's
    /// task on where there is one, as on Linux, or else one of this request's own.
    let deliveryQueue: DispatchQueue

    /// Sends the response, waiting before each part.
    func run() async {
        let takesWhole = await sendHead()
        let timeoutFirst = pacing.timeoutFirst
        // `var` because each part is added to it while a reader that takes the body whole waits.
        var heldBody = Data()
        // `var` because each part is due one wait after the one before.
        var partDue = pacing.start
        for part in response.parts {
            partDue = partDue.advanced(by: pacing.interval)
            do {
                try await (timeoutFirst.map { limit in pacing.start.advanced(by: limit) } ?? partDue).wait()
            } catch {
                // A cancel closes the gate or cancels the task first, so this sends nothing then;
                // any other error from the server's clock fails the request, as a delayed answer's
                // does.
                fail(with: error)
                return
            }
            guard timeoutFirst == nil else {
                fail(with: URLError(.timedOut))
                return
            }
            if takesWhole {
                heldBody.append(part)
                continue
            }
            send(part)
        }
        if takesWhole {
            send(heldBody)
        }
        end()
    }

    /// Sends the status and headers, and gives whether the request takes its body whole, which
    /// only the task's queue may read.
    private func sendHead() async -> Bool {
        await withCheckedContinuation { continuation in
            deliveryQueue.async {
                UnderstudyHTTP.sendHead(of: response, answering: answered, through: request, gate: gate)
                continuation.resume(returning: takesBodyWhole(request.loading.task))
            }
        }
    }

    /// Sends `part` of the body.
    private func send(_ part: Data) {
        deliver { loading in
            load(part, through: loading, download: download)
        }
    }

    /// Fails the request with `error`.
    private func fail(with error: any Error) {
        deliver { loading in
            endLoading(loading, failingWith: error, download: download)
        }
    }

    /// Ends the body: with the response's scripted failure, or normally.
    private func end() {
        guard let failure = response.failure else {
            deliver { _ in
                endBody(of: request, download: download)
            }
            return
        }
        fail(with: failure)
    }

    /// Runs `callback` with the loading protocol on ``deliveryQueue``, through ``gate``, unless the
    /// task was cancelled: Apple stops a cancelled task's loading later, on a queue of its own, so
    /// the gate can still be open when the clock passes the next wait.
    private func deliver(_ callback: @escaping @Sendable (URLProtocol) -> Void) {
        deliveryQueue.async {
            gate.send {
                _ = isCancelled(request.loading.task) ? () : callback(request.loading)
            }
        }
    }
}

/// Gives `request`'s session the status and headers of `response`, the answer to `answered`,
/// through `gate`.
func sendHead(
    of response: StubResponse,
    answering answered: URLRequest,
    through request: LoadingRequest,
    gate: DeliveryGate
) {
    let loading = request.loading
    let status = response.status
    let headers = headersWithLength(of: response, answering: answered)
    if let url = answered.url,
        let reply = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers)
    {
        gate.send {
            loading.client?.urlProtocol(loading, didReceive: reply, cacheStoragePolicy: .notAllowed)
        }
    }
}

/// `response`'s headers, with a `Content-Length` of its whole body added when the body is known up
/// front and the test named no length, as a real server sends it: a download delegate takes its
/// progress total from it. A body sent through a ``StubBodyStream`` has no length to give, and an
/// answer that carries no body by HTTP's rules, to a `HEAD` request or with a 1xx, 204 or 304
/// status, gets none, since there the length would describe the full resource, not this answer.
func headersWithLength(of response: StubResponse, answering request: URLRequest) -> [String: String] {
    let namesLength = response.headers.keys.contains { name in
        name.caseInsensitiveCompare("Content-Length") == .orderedSame
    }
    // Through HTTPMethod, which ignores case, the way a route matches the request's method.
    let method = HTTPMethod(rawValue: request.httpMethod ?? HTTPMethod.get.rawValue)
    let carriesNoBody = method == .head || hasNoBody(status: response.status)
    guard response.stream == nil, !namesLength, !carriesNoBody else {
        return response.headers
    }
    let lengthHeader = ["Content-Length": String(response.body.count)]
    return response.headers.merging(lengthHeader) { given, _ in given }
}

/// Whether HTTP gives an answer with `status` no body: an informational (1xx) answer, 204 No
/// Content or 304 Not Modified.
func hasNoBody(status: Int) -> Bool {
    let noContent = 204
    let notModified = 304
    return (100..<200).contains(status) || status == noContent || status == notModified
}
