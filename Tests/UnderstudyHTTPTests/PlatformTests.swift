//
//  PlatformTests.swift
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

/// Where Apple's loading system and Linux's differ: request bodies sent as streams, upload bodies,
/// a session's own headers, and what a followed redirect or a suspended task leaves behind. Each
/// test pins what a test sees on both.
@Suite("Bodies, headers and redirects on every platform")
struct PlatformTests {
    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    init() {
        server = StubServer()
    }

    @Test("A body sent as a stream is recorded in full")
    func postBodyIsRecordedFromTheStream() async throws {
        let route = server.route(.post, "/upload")
        route.willReturn(.status(204))
        // `var` because the method and body stream are set after it is made.
        var request = URLRequest(url: testURL("https://api.example.com/upload"))
        request.httpMethod = "POST"
        request.httpBodyStream = InputStream(data: Data(repeating: 7, count: 10_000))

        _ = try await server.session().data(for: request)

        #expect(route.lastCall?.body == Data(repeating: 7, count: 10_000))
    }

    @Test("An upload's body is recorded on Apple platforms, and is empty on Linux")
    func uploadBodyIsRecordedOnApple() async throws {
        let route = server.route(.put, "/avatar")
        route.willReturn(.status(204))
        // `var` because the method is set after it is made.
        var request = URLRequest(url: testURL("https://api.example.com/avatar"))
        request.httpMethod = "PUT"

        let (_, response) = try await server.session().upload(for: request, from: Data("picture".utf8))

        #expect((response as? HTTPURLResponse)?.statusCode == 204)
        #if canImport(FoundationNetworking)
            #expect(route.lastCall?.body.isEmpty == true)
        #else
            #expect(route.lastCall?.body == Data("picture".utf8))
        #endif
    }

    @Test("A configuration's sessions reach the server, for code that builds its own session")
    func configurationReachesTheServer() async throws {
        server.route(.get, "/me").willReturn(.status(204))

        let session = URLSession(configuration: server.configuration())
        let reply = try await fetch("https://api.example.com/me", through: session)

        #expect(reply.status == 204)
    }

    @Test("A request reaches its route with its URL as sent: host case, default port, path and query order")
    func requestReachesItsRouteAsSent() async throws {
        let route = server.route(.get, "/v2/me")
        route.willReturn(.status(204))
        let address = "https://API.example.com:443/v2/me?b=2&a=1"

        _ = try await fetch(address, through: server.session())

        #expect(route.lastCall?.url.absoluteString == address)
    }

    @Test("A recorded header keeps its name as written on Apple platforms, and with Foundation's case on Linux")
    func headerNameIsRecordedAsSent() async throws {
        let route = server.route(.get, "/me")
        route.willReturn(.status(200))
        // `var` because the header is set after it is made.
        var request = URLRequest(url: testURL("https://api.example.com/me"))
        request.setValue("secret", forHTTPHeaderField: "X-API-Key")

        _ = try await server.session().data(for: request)

        #if canImport(FoundationNetworking)
            #expect(route.lastCall?.headers["X-Api-Key"] == "secret")
        #else
            #expect(route.lastCall?.headers["X-API-Key"] == "secret")
        #endif
        #expect(route.lastCall?.header("x-api-key") == "secret")
    }

    @Test("Headers in the session's httpAdditionalHeaders are recorded on Apple platforms, and not on Linux")
    func sessionHeadersAreRecordedOnApple() async throws {
        let route = server.route(.get, "/me")
        route.willReturn(.status(204))
        let configuration = server.configuration()
        configuration.httpAdditionalHeaders = ["X-Client": "shop"]

        _ = try await fetch("https://api.example.com/me", through: URLSession(configuration: configuration))

        #if canImport(FoundationNetworking)
            #expect(route.lastCall?.header("X-Client") == nil)
        #else
            #expect(route.lastCall?.header("X-Client") == "shop")
        #endif
    }

    @Test("A redirect a delegate is asked about leaves the task's currentRequest at the first request")
    func followedRedirectKeepsTheCurrentRequest() async throws {
        server.route(.get, "/old").willReturn(.redirect(to: "/new"))
        server.route(.get, "/new").willReturn(.status(200))
        let chooser = RedirectChooser(.follow)
        let session = URLSession(configuration: server.configuration(), delegate: chooser, delegateQueue: nil)
        let finished = Spy<Int, Void>()
        let task = session.dataTask(with: testURL("https://api.example.com/old")) { _, response, _ in
            finished((response as? HTTPURLResponse)?.statusCode ?? 0)
        }

        task.resume()
        let status = await finished.nextCall(within: requestWindow)

        #expect(status == 200)
        #expect(chooser.asked.count == 1)
        #expect(task.currentRequest?.url?.path == "/old")
        session.invalidateAndCancel()
    }

    #if canImport(FoundationNetworking)
        @Test("On Linux, suspending a task stops its stream, and the resumed task fails with resourceUnavailable")
        func suspendedTaskStopsItsStream() async throws {
            let priceStream = StubBodyStream()
            server.route(.get, "/prices").willReturn(.stream(priceStream))
            let reader = LiveReader("https://api.example.com/prices", from: server)
            try await priceStream.send(line: "10", within: requestWindow)
            _ = await reader.nextStep()

            reader.task.suspend()
            reader.task.resume()
            let lastStep = await reader.nextStep()

            #expect(lastStep == .end(.resourceUnavailable))
            await #expect(throws: CancellationError.self) {
                try await priceStream.send(line: "12")
            }
        }
    #endif
}
