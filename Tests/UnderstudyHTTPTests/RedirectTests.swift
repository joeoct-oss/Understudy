//
//  RedirectTests.swift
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

/// Redirects the session follows: `StubResponse.redirect(to:status:)` sends the session on to
/// another route of the same server, on Apple platforms and on Linux.
@Suite("Redirects the session follows")
struct RedirectTests {
    /// The redirect statuses that keep the method and body.
    static let methodKeepingStatuses = [307, 308]

    /// The redirect statuses that turn a `POST` into a `GET`.
    static let postToGetStatuses = [301, 302, 303]

    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    /// Starts each test with a server of its own.
    init() {
        server = StubServer()
    }

    @Test("A redirect lands on another route, and each route records its own request")
    func redirectIsFollowedToAnotherRoute() async throws {
        let oldRoute = server.route(.get, "/v1/profile")
        oldRoute.willReturn(.redirect(to: "/v2/profile", status: 308))
        let newRoute = server.route(.get, "/v2/profile")
        newRoute.willReturn(.data(Data("Ada".utf8)))

        let (body, response) = try await server.session().data(from: testURL("https://api.example.com/v1/profile"))

        #expect(body == Data("Ada".utf8))
        #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #expect(response.url?.absoluteString == "https://api.example.com/v2/profile")
        #expect(oldRoute.callCount == 1)
        #expect(newRoute.lastCall?.url.absoluteString == "https://api.example.com/v2/profile")
    }

    @Test("307 and 308 keep the method and body", arguments: methodKeepingStatuses)
    func redirectKeepsMethodAndBodyFor307And308(status: Int) async throws {
        server.route(.post, "/upload").willReturn(.redirect(to: "/v2/upload", status: status))
        let newRoute = server.route(.post, "/v2/upload")
        newRoute.willReturn(.status(201))

        let reply = try await fetch(
            "https://api.example.com/upload",
            through: server.session(),
            method: "POST",
            body: Data("payload".utf8)
        )

        #expect(reply.status == 201)
        #expect(newRoute.lastCall?.body == Data("payload".utf8))
    }

    @Test("301, 302 and 303 turn a POST into a GET with no body", arguments: postToGetStatuses)
    func redirectTurnsPostIntoGet(status: Int) async throws {
        server.route(.post, "/orders").willReturn(.redirect(to: "/orders/7", status: status))
        let newRoute = server.route(.get, "/orders/7")
        newRoute.willReturn(.status(200))

        let reply = try await fetch(
            "https://api.example.com/orders",
            through: server.session(),
            method: "POST",
            body: Data("order".utf8)
        )

        #expect(reply.status == 200)
        #expect(newRoute.lastCall?.body.isEmpty == true)
    }

    @Test("A request that turns into a GET loses the headers of its body")
    func getLosesBodyHeaders() async throws {
        server.route(.post, "/orders").willReturn(.redirect(to: "/orders/7", status: 303))
        let newRoute = server.route(.get, "/orders/7")
        newRoute.willReturn(.status(200))
        let jsonHeaders = ["Content-Type": "application/json", "Accept": "application/json"]

        _ = try await fetch(
            "https://api.example.com/orders",
            through: server.session(),
            method: "POST",
            headers: jsonHeaders,
            body: Data("{ }".utf8)
        )

        #expect(newRoute.lastCall?.header("Content-Type") == nil)
        #expect(newRoute.lastCall?.header("Accept") == "application/json")
    }

    @Test("A GET sent on by a 303 stays a GET and keeps its headers")
    func getKeepsItsHeadersThrough303() async throws {
        server.route(.get, "/search").willReturn(.redirect(to: "/results", status: 303))
        let newRoute = server.route(.get, "/results")
        newRoute.willReturn(.status(200))

        _ = try await fetch(
            "https://api.example.com/search",
            through: server.session(),
            headers: ["Content-Type": "application/json"]
        )

        #expect(newRoute.lastCall?.header("Content-Type") == "application/json")
    }

    @Test("A redirect to another host drops the credentials, and one on the same host keeps them")
    func credentialsStayOnTheirOrigin() async throws {
        server.route(.get, "/report").willReturn(.redirect(to: "https://storage.example.com/report"))
        server.route(.get, "/moved").willReturn(.redirect(to: "/profile"))
        let storageRoute = server.route(.get, "/report", host: "storage.example.com")
        storageRoute.willReturn(.status(200))
        let profileRoute = server.route(.get, "/profile")
        profileRoute.willReturn(.status(200))
        let credentials = ["Authorization": "Bearer secret", "Cookie": "session=secret"]

        _ = try await fetch("https://api.example.com/report", through: server.session(), headers: credentials)
        _ = try await fetch("https://api.example.com/moved", through: server.session(), headers: credentials)

        #expect(storageRoute.lastCall?.header("Authorization") == nil)
        #expect(storageRoute.lastCall?.header("Cookie") == nil)
        #expect(profileRoute.lastCall?.bearerToken == "secret")
    }

    @Test(
        "A redirect to another scheme or port of the same host drops the credentials",
        arguments: ["http://api.example.com/new", "https://api.example.com:8443/new"]
    )
    func redirectToAnotherSchemeOrPortDropsCredentials(address: String) async throws {
        server.route(.get, "/old").willReturn(.redirect(to: address))
        let newRoute = server.route(.get, "/new")
        newRoute.willReturn(.status(200))
        let credentials = ["Authorization": "Bearer secret", "Cookie": "session=secret"]

        _ = try await fetch("https://api.example.com/old", through: server.session(), headers: credentials)

        #expect(newRoute.callCount == 1)
        #expect(newRoute.lastCall?.header("Authorization") == nil)
        #expect(newRoute.lastCall?.header("Cookie") == nil)
    }

    @Test("A redirect that names its scheme's usual port stays on the same host and keeps the credentials")
    func usualPortIsTheSameOrigin() async throws {
        server.route(.get, "/old").willReturn(.redirect(to: "https://api.example.com:443/new"))
        let newRoute = server.route(.get, "/new")
        newRoute.willReturn(.status(200))
        let credentials = ["Authorization": "Bearer secret"]

        _ = try await fetch("https://api.example.com/old", through: server.session(), headers: credentials)

        #expect(newRoute.lastCall?.bearerToken == "secret")
    }

    @Test("303 turns a PUT into a GET, and 301 keeps it")
    func otherMethodsFollowTheirStatus() async throws {
        server.route(.put, "/seeOther").willReturn(.redirect(to: "/result", status: 303))
        server.route(.put, "/moved").willReturn(.redirect(to: "/result", status: 301))
        let getRoute = server.route(.get, "/result")
        getRoute.willReturn(.status(200))
        let putRoute = server.route(.put, "/result")
        putRoute.willReturn(.status(204))

        let seeOther = try await fetch("https://api.example.com/seeOther", through: server.session(), method: "PUT")
        let moved = try await fetch("https://api.example.com/moved", through: server.session(), method: "PUT")

        #expect(seeOther.status == 200)
        #expect(moved.status == 204)
        #expect(getRoute.callCount == 1)
        #expect(putRoute.callCount == 1)
    }

    @Test("A HEAD request stays a HEAD through a 303")
    func headStaysHeadThrough303() async throws {
        server.route(.head, "/file").willReturn(.redirect(to: "/storage/file", status: 303))
        let newRoute = server.route(.head, "/storage/file")
        newRoute.willReturn(.status(200))

        let reply = try await fetch("https://api.example.com/file", through: server.session(), method: "HEAD")

        #expect(reply.status == 200)
        #expect(newRoute.callCount == 1)
    }

    @Test("A redirect to a whole URL reaches a route for that host")
    func redirectReachesAnotherHost() async throws {
        let location = "https://storage.example.com/files/report.pdf"
        server.route(.get, "/report").willReturn(.redirect(to: location))
        let storageRoute = server.route(.get, "/files/report.pdf", host: "storage.example.com")
        storageRoute.willReturn(.data(Data("report".utf8)))

        let reply = try await fetch("https://api.example.com/report", through: server.session())

        #expect(reply.body == Data("report".utf8))
        #expect(storageRoute.callCount == 1)
    }

    @Test("A redirect that is itself redirected is followed to the end")
    func redirectChainIsFollowed() async throws {
        server.route(.get, "/first").willReturn(.redirect(to: "/second", status: 301))
        server.route(.get, "/second").willReturn(.redirect(to: "/third", status: 302))
        server.route(.get, "/third").willReturn(.status(204))

        let reply = try await fetch("https://api.example.com/first", through: server.session())

        #expect(reply.status == 204)
    }

    @Test("Every redirect is followed, however many run at once", arguments: [false, true])
    func everyRedirectIsFollowed(delegateIsAsked: Bool) async throws {
        // Each request has a session of its own, as in most tests. Without the fix for a 3xx
        // that came with the redirect, a few in a hundred of these requests end with the 302.
        let requestsAtOnce = 8
        let requestsInARow = 25
        let server = server
        server.route(.get, "/old").willReturn(.redirect(to: "/new"))
        let newRoute = server.route(.get, "/new")
        newRoute.willReturn(.status(200))
        let chooser = RedirectChooser(.follow)
        let delegate = delegateIsAsked ? chooser : nil

        try await withThrowingTaskGroup(of: Void.self) { group in
            for _ in 0..<requestsAtOnce {
                group.addTask {
                    for _ in 0..<requestsInARow {
                        let session = URLSession(
                            configuration: server.configuration(),
                            delegate: delegate,
                            delegateQueue: nil
                        )
                        let reply = try await fetch("https://api.example.com/old", through: session)
                        session.finishTasksAndInvalidate()
                        #expect(reply.status == 200)
                    }
                }
            }
            try await group.waitForAll()
        }

        let requestCount = requestsAtOnce * requestsInARow
        #expect(newRoute.callCount == requestCount)
        #expect(chooser.asked.count == (delegateIsAsked ? requestCount : 0))
    }

    @Test("A delegate that refuses the redirect gets the 3xx and its Location")
    func delegateRefusalGivesPlainResponse() async throws {
        server.route(.get, "/old").willReturn(.redirect(to: "/new", status: 301))
        let newRoute = server.route(.get, "/new")
        newRoute.willReturn(.status(200))
        let chooser = RedirectChooser(.refuse)
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)

        let reply = try await fetch("https://api.example.com/old", through: session)

        #expect(reply.status == 301)
        #expect(reply.headers["Location"] == "/new")
        let proposed = ["https://api.example.com/new"]
        #expect(chooser.asked.map(\.url?.absoluteString) == proposed)
        #expect(newRoute.callCount == 0)
    }

    @Test("A delegate that sends the request elsewhere has that request answered")
    func delegateCanSendTheRequestElsewhere() async throws {
        server.route(.get, "/old").willReturn(.redirect(to: "/new"))
        let elsewhereRoute = server.route(.get, "/elsewhere")
        elsewhereRoute.willReturn(.status(202))
        let chooser = RedirectChooser(.sendTo(testURL("https://api.example.com/elsewhere")))
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)

        let reply = try await fetch("https://api.example.com/old", through: session)

        #expect(reply.status == 202)
        #expect(elsewhereRoute.callCount == 1)
    }

    @Test("A delegate that turns HEAD into GET gets the length of the body it is sent")
    func delegateMethodDecidesTheLength() async throws {
        server.route(.head, "/old").willReturn(.redirect(to: "/new"))
        server.route(.get, "/new").willReturn(.data(Data("new".utf8)))
        let chooser = RedirectChooser(.sendWithMethod("GET"))
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)

        let reply = try await fetch("https://api.example.com/old", through: session, method: "HEAD")

        #expect(reply.status == 200)
        #expect(reply.headers["Content-Length"] == "3")
    }

    @Test("A delegate's new timeout is the one the redirected request waits for")
    func delegateTimeoutIsKept() async throws {
        let clock = TestClock()
        let clockedServer = StubServer(clock: clock)
        clockedServer.route(.get, "/old").willReturn(.redirect(to: "/new"))
        let newRoute = clockedServer.route(.get, "/new")
        // Past the first request's timeout, within the delegate's.
        newRoute.willReturn(.status(200).delayed(by: .seconds(200)))
        let chooser = RedirectChooser(.sendWithTimeout(300))
        let session = URLSession(configuration: clockedServer.configuration(), delegate: chooser, delegateQueue: nil)

        async let reply = fetch("https://api.example.com/old", through: session, timeout: 100)
        let newCall = await newRoute.nextCall(within: requestWindow)
        let sleeping = await clock.waitForSleep(endingWithin: .seconds(200), within: requestWindow)
        await clock.advance(by: .seconds(200))

        #expect(newCall != nil)
        #expect(sleeping)
        #expect(try await reply.status == 200)
    }

    @Test("A delegate that follows sees the new request the session will send")
    func delegateSeesTheNewRequest() async throws {
        server.route(.post, "/old").willReturn(.redirect(to: "/new", status: 302))
        server.route(.get, "/new").willReturn(.status(200))
        let chooser = RedirectChooser(.follow)
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)

        let reply = try await fetch("https://api.example.com/old", through: session, method: "POST")

        #expect(reply.status == 200)
        let proposedMethods = ["GET"]
        #expect(chooser.asked.map(\.httpMethod) == proposedMethods)
    }

    @Test("A request cancelled while its delegate decides fails as cancelled")
    func cancelWhileDecidingStopsTheRedirect() async throws {
        server.route(.get, "/old").willReturn(.redirect(to: "/new"))
        server.route(.get, "/new").willReturn(.status(200))
        let chooser = RedirectChooser(.hold)
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)

        let fetching = Task {
            await fetchError("https://api.example.com/old", through: session)
        }
        await chooser.waitUntilAsked()
        fetching.cancel()
        let error = await fetching.value
        // The delegate answers only after the request failed as cancelled, so the stub, which
        // waits for that answer, finds the request cancelled and sends no new request.
        chooser.followHeld()

        #expect(error?.code == .cancelled)
    }

    @Test("An async call's own delegate is asked on Apple platforms; on Linux it isn't, as for a real server")
    func taskDelegateOfAnAsyncCall() async throws {
        server.route(.get, "/old").willReturn(.redirect(to: "/new"))
        server.route(.get, "/new").willReturn(.status(200))
        let request = URLRequest(url: testURL("https://api.example.com/old"))

        let (_, response) = try await server.session().data(for: request, delegate: RedirectChooser(.refuse))

        #if canImport(FoundationNetworking)
            #expect((response as? HTTPURLResponse)?.statusCode == 200)
        #else
            #expect((response as? HTTPURLResponse)?.statusCode == 302)
        #endif
    }

    @Test("A redirect to a host with no route fails the request and is reported")
    func redirectToUnknownHostIsReported() async {
        let serverSite = #_sourceLocation
        await withKnownIssue {
            let reportingServer = StubServer(sourceLocation: serverSite)
            reportingServer.route(.get, "/old").willReturn(.redirect(to: "https://elsewhere.example.com/new"))
            reportingServer.route(.get, "/new", host: "api.example.com").willReturn(.status(200))

            let error = await fetchError("https://api.example.com/old", through: reportingServer.session())

            #expect(error?.code == .unsupportedURL)
            let routes = "Routes: GET /old, GET api.example.com/new."
            let problems = ["GET https://elsewhere.example.com/… matched no route. \(routes)"]
            #expect(reportingServer.verify() == problems)
        } matching: { issue in
            issue.sourceLocation == serverSite
        }
    }

    @Test("A plain 3xx, and a redirect with a status no session follows, stay unfollowed")
    func plainStatusStaysUnfollowed() async throws {
        let headers = ["Location": "/new"]
        server.route(.get, "/plain").willReturn(.data(Data(), status: 302, headers: headers))
        server.route(.get, "/notModified").willReturn(.redirect(to: "/new", status: 304))
        let newRoute = server.route(.get, "/new")
        newRoute.willReturn(.status(200))

        let plain = try await fetch("https://api.example.com/plain", through: server.session())
        let notModified = try await fetch("https://api.example.com/notModified", through: server.session())

        #expect(plain.status == 302)
        #expect(plain.headers["Location"] == "/new")
        #expect(notModified.status == 304)
        #expect(newRoute.callCount == 0)
    }

    @Test("A redirect and a plain 3xx with the same status and headers are not equal")
    func redirectDiffersFromPlainStatus() {
        let redirect = StubResponse.redirect(to: "/new", status: 302)
        let plain = StubResponse.data(Data(), status: 302, headers: ["Location": "/new"])

        #expect(redirect.followsRedirect)
        #expect(!plain.followsRedirect)
        #expect(redirect != plain)
        #expect(redirect.delayed(by: .seconds(1)).followsRedirect)
        #expect(redirect.failing(with: URLError(.networkConnectionLost)).followsRedirect)
        #expect(redirect.paced(every: .seconds(1)).followsRedirect)
    }

    @Test("A delayed redirect is followed once the server's clock reaches its delay")
    func delayedRedirectIsFollowed() async throws {
        let clock = TestClock()
        let clockedServer = StubServer(clock: clock)
        let oldRoute = clockedServer.route(.get, "/old")
        oldRoute.willReturn(.redirect(to: "/new").delayed(by: .seconds(2)))
        clockedServer.route(.get, "/new").willReturn(.status(200))

        async let reply = fetch("https://api.example.com/old", through: clockedServer.session())
        let firstCall = await oldRoute.nextCall(within: requestWindow)
        let sleeping = await clock.waitForSleep(endingWithin: .seconds(2), within: requestWindow)
        await clock.advance(by: .seconds(2))

        #expect(firstCall != nil)
        #expect(sleeping)

        #expect(try await reply.status == 200)
    }

    #if !canImport(FoundationNetworking)
        @Test(
            "On Apple platforms, the session's own headers go with a redirect to another host",
            arguments: [false, true]
        )
        func sessionHeadersGoWithARedirect(delegateIsAsked: Bool) async throws {
            server.route(.get, "/report").willReturn(.redirect(to: "https://storage.example.com/report"))
            let storageRoute = server.route(.get, "/report", host: "storage.example.com")
            storageRoute.willReturn(.status(200))
            let configuration = server.configuration()
            configuration.httpAdditionalHeaders = ["Authorization": "Bearer session"]
            let delegate = delegateIsAsked ? RedirectChooser(.follow) : nil
            let session = URLSession(configuration: configuration, delegate: delegate, delegateQueue: nil)

            _ = try await fetch("https://api.example.com/report", through: session)

            #expect(storageRoute.lastCall?.bearerToken == "session")
        }
    #endif

    @Test("A redirect loop a delegate follows stops after 20 redirects with httpTooManyRedirects")
    func redirectLoopStopsWithDelegate() async {
        let loopRoute = server.route(.get, "/loop")
        loopRoute.willReturn(.redirect(to: "/loop"))
        let chooser = RedirectChooser(.follow)
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)

        let error = await fetchError("https://api.example.com/loop", through: session)

        #expect(error?.code == .httpTooManyRedirects)
        #expect(loopRoute.callCount == 21)
        #expect(chooser.asked.count == 20)
    }

    #if canImport(FoundationNetworking)
        @Test("On Linux, a redirect loop with no delegate stops after 20 redirects with httpTooManyRedirects")
        func redirectLoopStopsOnLinux() async {
            let loopRoute = server.route(.get, "/loop")
            loopRoute.willReturn(.redirect(to: "/loop"))

            let error = await fetchError("https://api.example.com/loop", through: server.session())

            #expect(error?.code == .httpTooManyRedirects)
            #expect(loopRoute.callCount == 21)
        }
    #endif
}
