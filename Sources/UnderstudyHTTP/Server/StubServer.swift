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
/// with no network, and each route is a ``ThrowingSpy`` that answers and records its requests.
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
/// test. Keep the server for as long as the test sends requests to it. A route's answer that
/// throws ``StubEncodingFailed``, because a stub it builds doesn't encode, fails the request with
/// `URLError(.badServerResponse)` and the test at the line that wrote the stub.
///
/// A report names a request by its method, scheme, host and port, with each part of its path
/// shown as `…` and only the names of its query items, so a credential in a path or a query never
/// reaches the test results. The route a request had no answer from is named by the path the
/// test gave it.
///
/// When the code under test cancels a request a route holds with `holdNextCall()`, the request
/// fails as cancelled at once and no longer keeps the server alive. An answer that throws
/// ``StubEncodingFailed`` after its request was cancelled is still reported: at ``verify()`` or
/// when the server goes away, or at once if the server is already gone. The hold is still the
/// test's: resuming it later changes nothing for the cancelled request.
///
/// Conformances:
/// - `@unchecked Sendable`, so the tasks that answer requests can reach it from any thread: every
///   stored value is read and written under `lock`, or is a `Sendable` constant.
public final class StubServer: @unchecked Sendable {
    /// A route's spy.
    public typealias Route = ThrowingSpy<RecordedRequest, StubResponse>

    /// The slot whose protocol class sends requests here.
    let slot: Int

    /// The clock each delayed answer waits on.
    private let clock: any Clock<Duration>

    /// Where the test made the server, where a request no route matches is reported.
    private let site: SourceLocation

    /// Guards every stored value below.
    private let lock = NSLock()

    /// The routes, by method, path and host, each with where the test made it. `var` because
    /// the test adds routes; only ``route(_:_:host:sourceLocation:)`` adds.
    private var routes: [RouteKey: (route: Route, site: SourceLocation)] = [:]

    /// The routes in the order the test made them, for a report. `var` because
    /// ``route(_:_:host:sourceLocation:)`` adds each new route's key.
    private var routeOrder: [RouteKey] = []

    /// What went wrong and where it is reported, oldest first. `var` because requests add
    /// problems; only ``recordProblem(_:at:)`` adds.
    private var problems: [(message: String, site: SourceLocation)] = []

    /// How many of ``problems`` have been reported. `var` because each report moves it on.
    private var reportedCount = 0

    /// Creates a server with no routes, whose delayed answers wait on `clock`.
    public init(clock: any Clock<Duration> = ContinuousClock(), sourceLocation: SourceLocation = #_sourceLocation) {
        self.clock = clock
        site = sourceLocation
        slot = ServerRegistry.shared.claimSlot()
        ServerRegistry.shared.place(self, inSlot: slot)
    }

    /// Reports every problem not reported yet, at the test that made it, and frees the slot.
    deinit {
        verify()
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

    /// Reports, as a Swift Testing issue, every problem not reported yet, each where it belongs,
    /// and gives them back: each request no route matched, each request a route had no answer
    /// for, and each answer whose stub didn't encode.
    @discardableResult
    public func verify() -> [String] {
        lock.lock()
        let unreported = problems[reportedCount...]
        reportedCount = problems.count
        lock.unlock()
        for problem in unreported {
            Issue.record(Comment(rawValue: problem.message), sourceLocation: problem.site)
        }
        return unreported.map(\.message)
    }

    /// What the server answers `request`: its route's answer, after the answer's delay, or the
    /// error the route throws. A request no route matches fails with `URLError(.unsupportedURL)`,
    /// and an answer that throws ``StubEncodingFailed`` fails it with
    /// `URLError(.badServerResponse)` and is reported at the line that wrote the stub.
    func answer(_ request: RecordedRequest) async -> Result<StubResponse, any Error> {
        guard let (key, matched) = matchingRoute(for: request) else {
            recordProblem("\(request) matched no route. \(routeList())", at: site)
            return .failure(URLError(.unsupportedURL))
        }
        // Holds the server weakly, so a route's answer still running after its request was
        // cancelled can report a broken stub without keeping the server alive. Once the server is
        // gone, the issue is recorded at once: the route's task carries the test's context.
        let reportBrokenStub: @Sendable (StubEncodingFailed) -> Void = { [weak self] encodingFailure in
            // Names only the masked request, not the route's path, which a test could write a
            // credential into; the report's line already points at the stub.
            let message = "The answer for \(request) didn't encode: \(encodingFailure.underlyingError)"
            guard let server = self else {
                Issue.record(Comment(rawValue: message), sourceLocation: encodingFailure.sourceLocation)
                return
            }
            server.recordProblem(message, at: encodingFailure.sourceLocation)
        }
        do {
            let response = try await routeAnswer(of: matched.route, to: request, reportingBrokenStub: reportBrokenStub)
            if let delay = response.delay {
                try await clock.sleep(for: delay)
            }
            return .success(response)
        } catch is NoAnswerScripted {
            recordProblem("\(key) has no answer for \(request)", at: matched.site)
            return .failure(URLError(.resourceUnavailable))
        } catch {
            return .failure(error)
        }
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

    /// Keeps `message`, to report at `problemSite`.
    private func recordProblem(_ message: String, at problemSite: SourceLocation) {
        lock.lock()
        problems.append((message, problemSite))
        lock.unlock()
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

/// `route`'s answer to `request`, or `CancellationError` as soon as the task that asks is
/// cancelled. The route answers in a task of its own that holds only the route and
/// `reportBrokenStub`, so a call the test holds, which waits until the test resumes it, never
/// keeps the server alive once its request is cancelled. An answer that throws
/// ``StubEncodingFailed`` goes to `reportBrokenStub`, even after the request was cancelled, and
/// fails the request with `URLError(.badServerResponse)`.
private func routeAnswer(
    of route: StubServer.Route,
    to request: RecordedRequest,
    reportingBrokenStub reportBrokenStub: @escaping @Sendable (StubEncodingFailed) -> Void
) async throws -> StubResponse {
    let outcome = RouteOutcome()
    Task {
        do {
            outcome.finish(.success(try await route.respond(to: request)))
        } catch let encodingFailure as StubEncodingFailed {
            reportBrokenStub(encodingFailure)
            outcome.finish(.failure(URLError(.badServerResponse)))
        } catch {
            outcome.finish(.failure(error))
        }
    }
    return try await withTaskCancellationHandler {
        try await outcome.value()
    } onCancel: {
        outcome.finish(.failure(CancellationError()))
    }
}

/// A route's answer, given once: the first of the answer and the cancellation of the task that
/// waits for it.
///
/// Conformances:
/// - `@unchecked Sendable`, so the route's task and the waiting task can both reach it: every
///   stored value is read and written under `lock`.
private final class RouteOutcome: @unchecked Sendable {
    /// Guards every stored value below.
    private let lock = NSLock()

    /// The answer, once given. `var` because ``finish(_:)`` sets it once.
    private var result: Result<StubResponse, any Error>?

    /// The task waiting in ``value()``, until the answer is given. `var` because ``value()`` sets
    /// it and ``finish(_:)`` takes it.
    private var waiting: CheckedContinuation<Result<StubResponse, any Error>, Never>?

    /// Gives `answer`, unless an answer was already given.
    func finish(_ answer: Result<StubResponse, any Error>) {
        lock.lock()
        result = result ?? answer
        lock.unlock()
        resumeWhenReady()
    }

    /// The answer, once given.
    func value() async throws -> StubResponse {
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
