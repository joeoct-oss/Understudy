//
//  FixtureResponseTests.swift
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

/// A route answers with a JSON file the test target ships, byte for byte, and a fixture name that
/// finds no file, or several, in a route's answer is a broken stub, reported at its line.
///
/// The files are in `JSONFixtures`: `profile.json`, and `Sessions/v1/session.json` and
/// `Sessions/v2/session.json`, which share a name.
@Suite("Routes answer with fixture files")
struct FixtureResponseTests {
    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    init() {
        server = StubServer()
    }

    @Test("A fixture response serves the file's bytes, its status and the JSON content type")
    func fixtureResponseServesTheBytes() async throws {
        server.route(.get, "/me").willReturn(try .fixture(named: "profile", in: .module, status: 201))

        let reply = try await fetch("https://api.example.com/me", through: server.session())

        #expect(reply.status == 201)
        #expect(reply.body == Data("{\"name\": \"Ana\"}\n".utf8))
        #expect(reply.headers["Content-Type"] == "application/json")
    }

    @Test("A content type the test gives, in any letter case, replaces the JSON one")
    func givenContentTypeReplacesTheJSONOne() throws {
        let headers = ["content-type": "application/problem+json", "Retry-After": "30"]

        let response = try StubResponse.fixture(named: "profile", in: .module, headers: headers)

        #expect(response.headers == headers)
    }

    @Test("A fixture response named with its folder serves that folder's file")
    func fixtureResponseNamedWithItsFolder() throws {
        let response = try StubResponse.fixture(named: "v2/session", in: .module)

        #expect(response.body == Data("{\"token\": \"second\"}\n".utf8))
    }

    @Test("A missing fixture in a route's answer fails the request, and the test at the stub's line")
    func missingFixtureInAnAnswerIsReportedAtItsLine() async {
        let stubSite = #_sourceLocation
        server.route(.get, "/me").willAnswer { _ in
            try .fixture(named: "profil", in: .module, sourceLocation: stubSite)
        }

        await withKnownIssue {
            let error = await fetchError("https://api.example.com/me", through: server.session())

            #expect(error?.code == .badServerResponse)
            let problems = server.verify()
            #expect(problems.count == 1)
            #expect(problems.first?.hasPrefix("No fixture named \"profil\" in ") == true)
        } matching: { issue in
            issue.sourceLocation == stubSite
        }
    }

    @Test("A fixture name two folders share, in a route's answer, is reported at the stub's line")
    func ambiguousFixtureInAnAnswerIsReportedAtItsLine() async {
        let stubSite = #_sourceLocation
        server.route(.get, "/session").willAnswer { _ in
            try .fixture(named: "session", in: .module, sourceLocation: stubSite)
        }

        await withKnownIssue {
            let error = await fetchError("https://api.example.com/session", through: server.session())

            #expect(error?.code == .badServerResponse)
            let problems = server.verify()
            #expect(problems.count == 1)
            #expect(problems.first?.hasPrefix("Several fixtures are named \"session\": ") == true)
        } matching: { issue in
            issue.sourceLocation == stubSite
        }
    }
}
