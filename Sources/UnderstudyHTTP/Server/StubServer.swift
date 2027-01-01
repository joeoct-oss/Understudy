//
//  StubServer.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A scripted server for one test: the code under test talks to it through a real `URLSession`,
/// with no network, and each route is a ``StubServer/Route``, an Understudy `ThrowingSpy` that
/// answers and records its requests.
///
/// ```swift
/// let server = StubServer()
/// let apiClient = APIClient(session: server.session())
/// let profileRoute = server.route(.get, "/me")
/// profileRoute.willReturn(try .json(User(name: "Ana")))
///
/// let user = try await apiClient.currentUser()
/// profileRoute.expect(times: 1, where: { request in request.bearerToken == "token" })
/// ```
///
/// Each server's sessions reach only that server, with no global registration, so tests that
/// each make their own run in parallel. `URLSession.shared` is never intercepted: the code under
/// test takes a session, or a configuration, from the test.
///
/// A request no route matches, and a request a route has no answer for, fail the request with a
/// `URLError` and fail the test: at ``verify()``, or when the server goes away at the end of the
/// test. XCTest keeps every test case until the run ends, so a server in a property of one needs
/// ``verify()``. Keep the server for as long as the test sends requests to it. A route's answer
/// that throws ``StubEncodingFailed``, because a stub it builds doesn't encode, or
/// `FixtureNotFound` or `FixtureNameAmbiguous`, because a fixture response it builds names no file
/// or several, fails the request with `URLError(.badServerResponse)` and the test at the line that
/// wrote the stub.
///
/// A report names a request by its method, scheme, host and port, with each part of its path
/// shown as `…` and only the names of its query items, so a credential in a path or a query never
/// reaches the test results. The route a request had no answer from is named by the path the
/// test gave it.
///
/// When the code under test cancels a request a route holds with `holdNextCall()`, the request
/// fails as cancelled at once and no longer keeps the server alive. An answer that throws a broken
/// stub, ``StubEncodingFailed`` or the fixture lookup errors `FixtureNotFound` and
/// `FixtureNameAmbiguous`, after its request was cancelled is still reported: at ``verify()`` or
/// when the server goes away, or, once the server is gone, as soon as that answer throws. Seeing
/// the request fail as cancelled doesn't mean its answer has finished: ``verify()`` reports only
/// what has happened so far. The hold is still the test's: resuming it later changes nothing for
/// the cancelled request.
///
/// A request times out on the server's clock, as on a real session: an answer the request hasn't
/// got by its timeout, because it is delayed with `delayed(by:)` or held with `holdNextCall()`,
/// fails it with `URLError(.timedOut)`, and the call stays recorded. The timeout is the request's
/// own `timeoutInterval`, or, when that is the 60 seconds `URLRequest` starts with, the session
/// configuration's `timeoutIntervalForRequest`, which is also 60 seconds unless the code under
/// test sets it. A request that sets exactly 60 seconds itself is read as one that sets none. On
/// Apple platforms the session's own timeout also runs, on real time, so a test with a real
/// timeout of a few seconds can see it fire first; on Linux only the server's runs.
///
/// Conformances:
/// - `@unchecked Sendable`, so the tasks that answer requests can reach it from any thread: every
///   stored value is read and written under `lock`, or is a `Sendable` constant.
public final class StubServer: @unchecked Sendable {
    /// A route's spy.
    public typealias Route = ThrowingSpy<RecordedRequest, StubResponse>

    /// The slot whose protocol class sends requests here.
    let slot: Int

    /// The clock each delayed answer, timeout and paced part waits on.
    let clock: any Clock<Duration>

    /// Where the test made the server, where a request no route matches is reported.
    private let site: SourceLocation

    /// Guards every stored value below.
    private let lock: NSLock

    /// The routes, by method, path and host, each with where the test made it. `var` because
    /// the test adds routes; only ``route(_:_:host:sourceLocation:)`` adds.
    private var routes: [RouteKey: (route: Route, site: SourceLocation)]

    /// The routes in the order the test made them, for a report. `var` because
    /// ``route(_:_:host:sourceLocation:)`` adds each new route's key.
    private var routeOrder: [RouteKey]

    /// What went wrong and where it is reported. A route's answer still running after its
    /// request was cancelled holds it, not the server.
    private let problemLog: ProblemLog

    /// Creates a server with no routes, whose delayed answers and timeouts wait on `clock`.
    public init(clock: any Clock<Duration> = ContinuousClock(), sourceLocation: SourceLocation = #_sourceLocation) {
        lock = NSLock()
        routes = [:]
        routeOrder = []
        problemLog = ProblemLog()
        self.clock = clock
        site = sourceLocation
        slot = ServerRegistry.shared.claimSlot()
        ServerRegistry.shared.place(self, inSlot: slot)
    }

    /// Reports every problem not reported yet, at the test that made it, has each later one
    /// reported as it comes, and frees the slot.
    deinit {
        problemLog.close()
        ServerRegistry.shared.releaseSlot(slot)
    }

    /// A new ephemeral configuration whose sessions send every request to this server, for code
    /// that builds its own session.
    public func configuration() -> URLSessionConfiguration {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [protocolClass(forSlot: slot)]
        return configuration
    }

    /// A new session that sends every request to this server.
    public func session() -> URLSession {
        URLSession(configuration: configuration())
    }

    /// The route for `method` and the exact `path`, on any host or only on `host`: a spy that
    /// answers and records the requests it matches. Asking again for the same route gives the
    /// same spy, and a route for a host is matched before the same route for any host.
    ///
    /// A route answers only what the test scripts: a request it has no answer for fails with
    /// `URLError(.resourceUnavailable)`, and the test fails at `sourceLocation`. Anything finer
    /// than the method and path, such as a header or a query item, is a condition on an answer,
    /// with `willReturn(_:when:)`.
    public func route(
        _ method: HTTPMethod,
        _ path: String,
        host: String? = nil,
        sourceLocation: SourceLocation = #_sourceLocation
    ) -> Route {
        let key = RouteKey(method: method, path: path, host: host)
        lock.lock()
        defer {
            lock.unlock()
        }
        if let existing = routes[key] {
            return existing.route
        }
        let route = Route(throwing: NoAnswerScripted())
        routes[key] = (route, sourceLocation)
        routeOrder.append(key)
        return route
    }

    /// Fails the test, a Swift Testing or an XCTest one, with every problem not reported yet, each
    /// where it belongs, and gives them back: each request no route matched, each request a route
    /// had no answer for, and each answer whose stub didn't encode or named no fixture file, or
    /// several.
    @discardableResult
    public func verify() -> [String] {
        problemLog.report()
    }

    /// What the server answers `request`: its route's answer, after the answer's delay, or the
    /// error the route throws. A request no route matches fails with `URLError(.unsupportedURL)`,
    /// and an answer that throws a broken stub's error, ``StubEncodingFailed`` or the fixture
    /// lookup errors `FixtureNotFound` and `FixtureNameAmbiguous`, fails it with
    /// `URLError(.badServerResponse)` and is reported at the line that wrote the stub.
    ///
    /// An answer not given within `timeout` on the server's clock, counted from now, as a held
    /// call or a long delay can make it, fails the request with `URLError(.timedOut)`, as a real
    /// session does. The call is still recorded, and a held call resumed later changes nothing.
    /// With no `timeout`, the request waits for its answer however long it takes. The answer
    /// comes with the instant on the server's clock it was given at, which paces its body.
    ///
    /// With a `downloadFile`, the request is a download whose file the stub writes, as on Linux:
    /// the answer comes with the ``StubDownload`` that writes the body to that file, and that
    /// reports at the route's line if the file can't be handed to the session.
    func answer(
        _ request: RecordedRequest,
        timeout: Duration?,
        downloadFile: DownloadFile?
    ) async -> ServedAnswer {
        guard let (key, matched) = matchingRoute(for: request) else {
            problemLog.record("\(request) matched no route. \(routeList())", at: site)
            return ServedAnswer(
                outcome: .failure(URLError(.unsupportedURL)),
                answeredAt: ServerInstant(nowOn: clock),
                download: nil
            )
        }
        // Read before the route is asked, so a test that advances the clock as soon as it sees
        // the call counts from the request's start.
        let start = ServerInstant(nowOn: clock)
        let timeoutTimer = timeout.map { limit in TimeoutTimer(deadline: start.advanced(by: limit)) }
        // Holds the problem log, not the server, so a route's answer still running after its
        // request was cancelled can report a broken stub without keeping the server alive. Once
        // the server is gone, the log reports it at once. The report names neither the request
        // nor the route, which a test could write a credential into; its line points at the stub.
        let reportBrokenStub: @Sendable (BrokenStub) -> Void = { [problemLog] brokenStub in
            problemLog.record(brokenStub.message, at: brokenStub.sourceLocation)
        }
        let answerOnTime: @Sendable () async throws -> RouteAnswer = { [clock] in
            try await delayedAnswer(
                of: matched.route,
                to: request,
                startingAt: start,
                on: clock,
                reportingBrokenStub: reportBrokenStub
            )
        }
        let outcome: Result<RouteAnswer, any Error>
        do {
            if let timeoutTimer {
                outcome = .success(try await timeoutTimer.race(answerOnTime))
            } else {
                outcome = .success(try await answerOnTime())
            }
        } catch is NoAnswerScripted {
            problemLog.record("\(key) has no answer for \(request)", at: matched.site)
            outcome = .failure(URLError(.resourceUnavailable))
        } catch {
            outcome = .failure(error)
        }
        let answeredAt = (try? outcome.get())?.answeredAt ?? ServerInstant(nowOn: clock)
        let download = downloadFile.map { file in stubDownload(writingTo: file, for: request, at: matched.site) }
        return ServedAnswer(outcome: outcome.map(\.response), answeredAt: answeredAt, download: download)
    }

    /// The download `request` is, written to `file`, which reports at `routeSite`, the route's
    /// line, when its file can't be handed to the session. The report names the request as every
    /// report does, never the route's path, which can hold a credential. It is made only when the
    /// download would end normally, so not for an error, a body that fails, or a download
    /// cancelled first. Holds the problem log, not the server, as a broken stub's report does.
    private func stubDownload(
        writingTo file: DownloadFile,
        for request: RecordedRequest,
        at routeSite: SourceLocation
    ) -> StubDownload {
        let report: @Sendable (String) -> Void = { [problemLog] problem in problemLog.record(problem, at: routeSite) }
        return StubDownload(file: file, requestDescription: "\(request)", reportProblem: report)
    }

    /// The route for `request`'s method, path and host, or else for its method and path on any
    /// host, with its key and where the test made it.
    private func matchingRoute(
        for request: RecordedRequest
    ) -> (key: RouteKey, entry: (route: Route, site: SourceLocation))? {
        // `URLComponents` keeps a trailing slash, which `URL.path` drops, so `/users/` and
        // `/users` stay different paths.
        let path = URLComponents(url: request.url, resolvingAgainstBaseURL: false)?.path ?? request.url.path
        let onHost = RouteKey(method: request.method, path: path, host: request.url.host)
        let anyHost = RouteKey(method: request.method, path: path, host: nil)
        lock.lock()
        defer {
            lock.unlock()
        }
        return [onHost, anyHost].lazy.compactMap { key in self.routes[key].map { entry in (key, entry) } }.first
    }

    /// The routes, in words, such as "Routes: GET /me, POST /oauth/token."
    private func routeList() -> String {
        lock.lock()
        defer {
            lock.unlock()
        }
        let names = routeOrder.map(\.description)
        return names.isEmpty ? "The server has no routes." : "Routes: \(names.joined(separator: ", "))."
    }
}

/// What a route matches: a method, an exact path, and a host or any host.
///
/// Conformances:
/// - `Hashable`, so a server keeps its routes by it.
/// - `Sendable`, so a route's unscripted answer can name it from any task: it stores only strings.
/// - `CustomStringConvertible`, so a report names a route as "GET /me" or "GET api.example.com/me".
struct RouteKey: Hashable, Sendable, CustomStringConvertible {
    /// The method.
    let method: HTTPMethod
    /// The exact path.
    let path: String
    /// The host, or `nil` for any host.
    let host: String?

    /// The route in words, such as "GET /me".
    var description: String {
        "\(method) \(host ?? "")\(path)"
    }
}

/// `route`'s answer to `request`, given once its delay has passed on `clock`, counted from when
/// the route answered: `start`, the request's start, for an answer given at once. Gives the
/// answer with the instant it is given at. A request cancelled while its answer waits stops the
/// stream it was to read, as a cancel does once the stream answers it.
private func delayedAnswer(
    of route: StubServer.Route,
    to request: RecordedRequest,
    startingAt start: ServerInstant,
    on clock: any Clock<Duration>,
    reportingBrokenStub reportBrokenStub: @escaping @Sendable (BrokenStub) -> Void
) async throws -> RouteAnswer {
    let answer = try await routeAnswer(
        of: route,
        to: request,
        startingAt: start,
        on: clock,
        reportingBrokenStub: reportBrokenStub
    )
    let response = answer.response
    guard let delay = response.delay else {
        return answer
    }
    let givenAt = answer.answeredAt.advanced(by: delay)
    do {
        try await givenAt.wait()
    } catch {
        response.stream?.stop(readBy: nil)
        throw error
    }
    return RouteAnswer(response: response, answeredAt: givenAt)
}

/// `route`'s answer to `request`, with the instant on `clock` when the route gave it, or
/// `CancellationError` as soon as the task that asks is cancelled. An answer given at once is
/// given at `start`, the request's start, read before the route recorded the call, so a test that
/// advances the clock as soon as it sees the call can't move it. A call the test held is answered
/// when the route's task sees the resume, and one whose answer awaits when it gives it. The route
/// answers in a task of its own that holds only the route, the clock and `reportBrokenStub`, so a
/// held call never keeps the server alive once its request is cancelled. An answer that throws a
/// ``BrokenStub`` error goes to `reportBrokenStub`, even after the request was cancelled, and
/// fails the request with `URLError(.badServerResponse)`. A stream answer the request no longer
/// waits for is stopped.
private func routeAnswer(
    of route: StubServer.Route,
    to request: RecordedRequest,
    startingAt start: ServerInstant,
    on clock: any Clock<Duration>,
    reportingBrokenStub reportBrokenStub: @escaping @Sendable (BrokenStub) -> Void
) async throws -> RouteAnswer {
    let outcome = RouteOutcome()
    Task {
        do {
            let (response, wasHeld) = try await route.respondNotingHold(to: request)
            let answeredAt = wasHeld ? ServerInstant(nowOn: clock) : start
            let taken = outcome.finish(.success(RouteAnswer(response: response, answeredAt: answeredAt)))
            _ = taken ? nil : response.stream?.stop(readBy: nil)
        } catch {
            guard let brokenStub = BrokenStub(error) else {
                outcome.finish(.failure(error))
                return
            }
            reportBrokenStub(brokenStub)
            outcome.finish(.failure(URLError(.badServerResponse)))
        }
    }
    return try await withTaskCancellationHandler {
        try await outcome.value()
    } onCancel: {
        outcome.finish(.failure(CancellationError()))
    }
}

/// A route's answer to a request, with the instant on the server's clock it was given at: when
/// the route gave it, or once its delay has passed.
///
/// Conformances:
/// - `Sendable`, so the route's task hands it to the task that waits: a ``StubResponse`` and a
///   ``ServerInstant``, both `Sendable`.
struct RouteAnswer: Sendable {
    /// The answer.
    let response: StubResponse

    /// When it was given.
    let answeredAt: ServerInstant
}

/// A route's answer, given once: the first of the answer and the cancellation of the task that
/// waits for it.
///
/// Conformances:
/// - `@unchecked Sendable`, so the route's task and the waiting task can both reach it: every
///   stored value is read and written under `lock`.
private final class RouteOutcome: @unchecked Sendable {
    /// Guards every stored value below.
    private let lock: NSLock

    /// The answer, once given. `var` because ``finish(_:)`` sets it once.
    private var result: Result<RouteAnswer, any Error>?

    /// The task waiting in ``value()``, until the answer is given. `var` because ``value()`` sets
    /// it and ``finish(_:)`` takes it.
    private var waiting: CheckedContinuation<Result<RouteAnswer, any Error>, Never>?

    /// Creates an outcome with no answer yet and no task waiting for one.
    init() {
        lock = NSLock()
    }

    /// Gives `answer`, unless an answer was already given, and says whether it was taken.
    @discardableResult
    func finish(_ answer: Result<RouteAnswer, any Error>) -> Bool {
        lock.lock()
        let taken = result == nil
        result = result ?? answer
        lock.unlock()
        resumeWhenReady()
        return taken
    }

    /// The answer, once given.
    func value() async throws -> RouteAnswer {
        try await withCheckedContinuation { continuation in
            lock.lock()
            waiting = continuation
            lock.unlock()
            resumeWhenReady()
        }.get()
    }

    /// Resumes the waiting task with the answer once both are here, whichever came first. The
    /// task is taken under `lock`, so it is resumed once.
    private func resumeWhenReady() {
        lock.lock()
        let answer = result
        let continuation = answer == nil ? nil : waiting
        waiting = answer == nil ? waiting : nil
        lock.unlock()
        if let answer {
            continuation?.resume(returning: answer)
        }
    }
}

/// What a route with no answer for a request throws inside the server, which reports it and
/// fails the request with `URLError(.resourceUnavailable)`. A held request the test resumes with
/// an answer never throws it.
///
/// Conformances:
/// - `Error`, so a route's spy throws it as its standing answer.
private struct NoAnswerScripted: Error { }
