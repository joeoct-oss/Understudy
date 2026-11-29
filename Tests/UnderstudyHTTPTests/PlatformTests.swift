//
//  PlatformTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import UnderstudyHTTP

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// Where Apple's loading system and Linux's differ: request bodies sent as streams, upload
/// bodies, and redirects. Each test pins what a test sees on both.
@Suite("Bodies and redirects on every platform")
struct PlatformTests {
    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A body sent as a stream is recorded in full")
    func postBodyIsRecordedFromTheStream() async throws {
        let server = StubServer()
        let route = server.route(.post, "/upload")
        route.willReturn(.status(204))
        // `var` because the method and body stream are set after it is made.
        var request = URLRequest(url: testURL("https://api.example.com/upload"))
        request.httpMethod = "POST"
        request.httpBodyStream = InputStream(data: Data(repeating: 7, count: 10_000))

        _ = try await server.session().data(for: request)

        #expect(route.lastCall?.body == Data(repeating: 7, count: 10_000))
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("An upload's body is recorded on Apple platforms, and is empty on Linux")
    func uploadBodyIsRecordedOnApple() async throws {
        let server = StubServer()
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

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A 302 reaches the client as a plain response, on every platform")
    func aThreeHundredIsAPlainResponse() async throws {
        let server = StubServer()
        let headers = ["Location": "https://api.example.com/new"]
        server.route(.get, "/old").willReturn(.data(Data(), status: 302, headers: headers))

        let reply = try await fetch("https://api.example.com/old", through: server.session())

        #expect(reply.status == 302)
        #expect(reply.headers["Location"] == "https://api.example.com/new")
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A configuration's sessions reach the server, for code that builds its own session")
    func configurationReachesTheServer() async throws {
        let server = StubServer()
        server.route(.get, "/me").willReturn(.status(204))

        let session = URLSession(configuration: server.configuration())
        let reply = try await fetch("https://api.example.com/me", through: session)

        #expect(reply.status == 204)
    }

    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("A request reaches its route with its URL as sent: port, path and query order")
    func requestReachesItsRouteAsSent() async throws {
        let server = StubServer()
        let route = server.route(.get, "/v2/me")
        route.willReturn(.status(204))
        let address = "https://api.example.com:8443/v2/me?b=2&a=1"

        _ = try await fetch(address, through: server.session())

        #expect(route.lastCall?.url.absoluteString == address)
    }

    // Linux's loading system never asks for the canonical form, so this asks the protocol class
    // a session of the server lists, as Apple's does.
    @available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
    @Test("The server's protocol class gives a request back unchanged as its canonical form")
    func canonicalFormIsTheRequestUnchanged() {
        let request = URLRequest(url: testURL("HTTPS://API.example.com:443/me/?b=2&a=1"))
        let protocolClass = StubServer().configuration().protocolClasses?.first as? URLProtocol.Type

        let served = protocolClass?.canonicalRequest(for: request)

        #expect(served == request)
    }
}
