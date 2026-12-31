//
//  RoutingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// A route is a spy behind a real session: it answers what the test scripts and records what
/// the code under test sent.
@Suite("Routes answer and record requests")
struct RoutingTests {
    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    init() {
        server = StubServer()
    }

    @Test("A route answers a request through a real session with its status, headers and body")
    func routeAnswersARequestThroughARealSession() async throws {
        let headers = ["X-Request-Count": "1"]
        server.route(.get, "/me").willReturn(.data(Data("hello".utf8), status: 201, headers: headers))

        let reply = try await fetch("https://api.example.com/me", through: server.session())

        #expect(reply.status == 201)
        #expect(String(bytes: reply.body, encoding: .utf8) == "hello")
        #expect(reply.headers["X-Request-Count"] == "1")
    }

    @Test("A request is recorded with its method, URL, headers and body")
    func requestIsRecordedWithItsBody() async throws {
        let signUpRoute = server.route(.post, "/users")
        signUpRoute.willReturn(.status(201))

        let keyHeader = ["X-API-Key": "secret"]
        _ = try await fetch(
            "https://api.example.com/users?invite=yes",
            through: server.session(),
            method: "post",
            headers: keyHeader,
            body: Data(#"{"name":"Ana"}"#.utf8)
        )

        let recorded = try #require(signUpRoute.lastCall)
        #expect(recorded.method == .post)
        #expect(recorded.url.absoluteString == "https://api.example.com/users?invite=yes")
        #expect(recorded.header("x-api-key") == "secret")
        #expect(recorded.header("X-Missing") == nil)
        #expect(recorded.decodedBody(as: User.self) == User(name: "Ana"))
        #expect(recorded.decodedBody(as: [String: Int].self) == nil)
        #expect(recorded.description == "POST https://api.example.com/…?invite=…")
    }

    @Test("Queued answers come in order, then the standing answer")
    func queuedAnswersComeInOrder() async throws {
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(.status(200))
        profileRoute.willGiveNext(.success(.status(401)), then: .success(.status(202)))
        let session = server.session()

        // `var` because each request adds its status.
        var statuses: [Int] = []
        for _ in 1...3 {
            statuses.append(try await fetch("https://api.example.com/me", through: session).status)
        }

        let expectedStatuses = [401, 202, 200]
        #expect(statuses == expectedStatuses)
    }

    @Test("An answer by condition picks a request by its headers")
    func answerByConditionPicksOnHeaders() async throws {
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(.status(401), when: { request in request.bearerToken == "old" })
        profileRoute.willReturn(try .json(User(name: "Ana")), when: { request in request.bearerToken == "new" })
        let session = server.session()

        let oldTokenHeader = ["Authorization": "Bearer old"]
        let newTokenHeader = ["Authorization": "Bearer new"]
        let refused = try await fetch(
            "https://api.example.com/me",
            through: session,
            headers: oldTokenHeader
        )
        let accepted = try await fetch(
            "https://api.example.com/me",
            through: session,
            headers: newTokenHeader
        )

        #expect(refused.status == 401)
        #expect(accepted.status == 200)
        #expect(try JSONDecoder().decode(User.self, from: accepted.body) == User(name: "Ana"))
        #expect(accepted.headers["Content-Type"] == "application/json")
    }

    @Test("A JSON answer has its status, the encoder's body and a JSON content type")
    func jsonThatEncodesHasTheBodyAndHeader() async throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .sortedKeys
        let profile = ["name": "Ana", "city": "Cairo"]
        server.route(.get, "/me").willReturn(try .json(profile, status: 201, encoder: encoder))

        let reply = try await fetch("https://api.example.com/me", through: server.session())

        #expect(reply.status == 201)
        #expect(String(bytes: reply.body, encoding: .utf8) == #"{"city":"Cairo","name":"Ana"}"#)
        #expect(reply.headers["Content-Type"] == "application/json")
    }

    @Test("A thrown error reaches the session as that URLError")
    func thrownErrorReachesTheSessionAsURLError() async {
        server.route(.get, "/me").willThrow(URLError(.notConnectedToInternet))

        let error = await fetchError("https://api.example.com/me", through: server.session())

        #expect(error?.code == .notConnectedToInternet)
    }

    @Test("Asking again for a route gives the same spy, whatever the letter case of its method")
    func askingAgainGivesTheSameRoute() {
        let anyHostRoute = server.route(.get, "/status")
        let apiHostRoute = server.route(.get, "/status", host: "api.example.com")

        #expect(server.route(.get, "/status") === anyHostRoute)
        #expect(server.route(HTTPMethod(rawValue: "get"), "/status", host: "api.example.com") === apiHostRoute)
        #expect(anyHostRoute !== apiHostRoute)
    }

    @Test("A response made by hand answers with its status, headers and body")
    func responseMadeByHandAnswers() async throws {
        let headers = ["X-Shelf": "fiction"]
        let response = StubResponse(status: 203, headers: headers, body: Data("Dune".utf8))
        server.route(.get, "/book").willReturn(response)

        let reply = try await fetch("https://api.example.com/book", through: server.session())

        #expect(reply.status == 203)
        #expect(reply.headers["X-Shelf"] == "fiction")
        #expect(reply.body == Data("Dune".utf8))
        #expect(StubResponse() == .status(200))
        #expect(StubResponse(status: 204, delay: .seconds(2)) == .status(204).delayed(by: .seconds(2)))
    }

    @Test("A route for one host answers that host before the route for any host does")
    func hostRouteIsMatchedFirst() async throws {
        server.route(.get, "/status").willReturn(.status(200))
        server.route(.get, "/status", host: "api.example.com").willReturn(.status(204))
        let session = server.session()

        let onAPIHost = try await fetch("https://api.example.com/status", through: session)
        let onOtherHost = try await fetch("https://cdn.example.com/status", through: session)

        #expect(onAPIHost.status == 204)
        #expect(onOtherHost.status == 200)
    }

    @Test("A URL written relative to a base reaches the route for its whole path")
    func relativeURLReachesItsRoute() async throws {
        let userRoute = server.route(.get, "/v1/users")
        userRoute.willReturn(.status(204))
        let baseURL = testURL("https://api.example.com/v1/")
        let userURL = try #require(URL(string: "users?page=2", relativeTo: baseURL))

        let (_, response) = try await server.session().data(from: userURL)

        #expect((response as? HTTPURLResponse)?.statusCode == 204)
        #expect(userRoute.lastCall?.url.absoluteString == "https://api.example.com/v1/users?page=2")
    }

    @Test("A path with a trailing slash is a route of its own")
    func trailingSlashIsItsOwnRoute() async throws {
        server.route(.get, "/users").willReturn(.status(200))
        server.route(.get, "/users/").willReturn(.status(201))
        let session = server.session()

        let plain = try await fetch("https://api.example.com/users", through: session)
        let slashed = try await fetch("https://api.example.com/users/", through: session)

        #expect(plain.status == 200)
        #expect(slashed.status == 201)
    }

    @Test("A body stream that fails to read fails the request before any route sees it")
    func failingBodyStreamFailsTheRequest() async {
        let uploadRoute = server.route(.post, "/upload")
        uploadRoute.willReturn(.status(204))
        let missingFile = FileManager.default.temporaryDirectory.appendingPathComponent("no-such-body-\(UUID())")
        // `var` because the method and body stream are set after it is made.
        var request = URLRequest(url: testURL("https://api.example.com/upload"))
        request.httpMethod = "POST"
        request.httpBodyStream = InputStream(url: missingFile)

        await #expect(throws: (any Error).self) {
            _ = try await server.session().data(for: request)
        }
        #expect(uploadRoute.callCount == 0)
    }

    @Test("A method reads as its uppercased name, whatever case it was written in")
    func methodsReadAsUppercasedNames() {
        let methods: [HTTPMethod] = [.put, .patch, .delete, .head, .options, HTTPMethod(rawValue: "get")]
        let methodNames = ["PUT", "PATCH", "DELETE", "HEAD", "OPTIONS", "GET"]
        #expect(methods.map(\.rawValue) == methodNames)
        #expect(methods.map(\.description) == methodNames)
    }

    @Test("A request no route matches fails with a URLError and fails the test at the server's line")
    func unmatchedRequestFailsTheTestAndTheRequest() async {
        let serverSite = #_sourceLocation
        await withKnownIssue {
            let reportingServer = StubServer(sourceLocation: serverSite)
            reportingServer.route(.get, "/me").willReturn(.status(200))
            reportingServer.route(.post, "/oauth/token", host: "auth.example.com").willReturn(.status(200))

            let error = await fetchError("https://api.example.com/missing", through: reportingServer.session())

            #expect(error?.code == .unsupportedURL)
            let routes = "Routes: GET /me, POST auth.example.com/oauth/token."
            let problems = ["GET https://api.example.com/… matched no route. \(routes)"]
            #expect(reportingServer.verify() == problems)
            #expect(reportingServer.verify().isEmpty)
        } matching: { issue in
            issue.sourceLocation == serverSite
        }
    }

    @Test("A report never shows a request's path or query values, only the path's shape and the query's names")
    func reportLeavesOutPathAndQueryValues() async {
        let serverSite = #_sourceLocation
        await withKnownIssue {
            let reportingServer = StubServer(sourceLocation: serverSite)
            let address = "https://api.example.com:8443/reset/secret-token?page=2&token=secret"

            let error = await fetchError(address, through: reportingServer.session())

            #expect(error?.code == .unsupportedURL)
            let reported = "GET https://api.example.com:8443/…/…?page=…&token=…"
            let problems = ["\(reported) matched no route. The server has no routes."]
            #expect(reportingServer.verify() == problems)
        } matching: { issue in
            issue.sourceLocation == serverSite
        }
    }

    @Test("A server goes on answering after a request matched no route")
    func serverGoesOnAfterAnUnmatchedRequest() async throws {
        let session = server.session()
        server.route(.get, "/me").willReturn(.status(204))

        let error = await fetchError("https://api.example.com/missing", through: session)
        let status = try await fetch("https://api.example.com/me", through: session).status

        #expect(error?.code == .unsupportedURL)
        #expect(status == 204)
        withKnownIssue {
            _ = server.verify()
        }
    }

    @Test("A server that goes away reports what it found at the end of the test")
    func serverReportsWhenItGoesAway() async {
        let serverSite = #_sourceLocation
        let problems = ["GET https://api.example.com/… matched no route. The server has no routes."]
        await withKnownIssue {
            let reportingServer = StubServer(sourceLocation: serverSite)
            let error = await fetchError("https://api.example.com/missing", through: reportingServer.session())
            #expect(error?.code == .unsupportedURL)
        } matching: { issue in
            issue.sourceLocation == serverSite && issue.comments.map(\.rawValue) == problems
        }
    }

    @Test("A route with no answer scripted fails the request and the test at the route's line")
    func routeWithNoAnswerFailsTheTestAndTheRequest() async {
        let routeSite = #_sourceLocation
        await withKnownIssue {
            let profileRoute = server.route(.get, "/me", sourceLocation: routeSite)
            profileRoute.willReturn(.status(200), when: { request in request.bearerToken == "token" })

            let error = await fetchError("https://api.example.com/me", through: server.session())

            #expect(error?.code == .resourceUnavailable)
            let problems = ["GET /me has no answer for GET https://api.example.com/…"]
            #expect(server.verify() == problems)
        } matching: { issue in
            issue.sourceLocation == routeSite
        }
    }

    @Test("A route's unmet expectation fails the test where it is verified")
    func unmetRouteExpectationFailsAtItsLine() async throws {
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(.status(200))
        _ = try await fetch("https://api.example.com/me", through: server.session())

        let verifySite = #_sourceLocation
        withKnownIssue {
            profileRoute.expect(times: 2)
            profileRoute.verify(sourceLocation: verifySite)
        } matching: { issue in
            issue.sourceLocation == verifySite
        }
    }
}
