//
//  BrokenStubTests.swift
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

/// A stub that doesn't encode is a broken test, reported at the line that wrote it, never an
/// answer the code under test has to make sense of.
@Suite("A broken stub is reported where it was written")
struct BrokenStubTests {
    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server = StubServer()

    @Test("A broken stub in a route's answer fails the request, and the test at the stub's line")
    func brokenStubInAnAnswerIsReportedAtItsLine() async {
        let stubSite = #_sourceLocation
        server.route(.get, "/me").willAnswer { _ in
            throw StubEncodingFailed(UnencodableProfile(), sourceLocation: stubSite)
        }

        await withKnownIssue {
            let error = await fetchError("https://api.example.com/me", through: server.session())

            #expect(error?.code == .badServerResponse)
            let problems = ["GET /me's answer for GET https://api.example.com/… didn't encode: UnencodableProfile()"]
            #expect(server.verify() == problems)
        } matching: { issue in
            issue.sourceLocation == stubSite
        }
    }

    @Test("Any other error a route's answer throws is still the route's answer, and nothing is reported")
    func scriptedErrorIsStillTheRoutesAnswer() async {
        server.route(.get, "/me").willAnswer { _ in
            throw URLError(.timedOut)
        }

        let error = await fetchError("https://api.example.com/me", through: server.session())

        #expect(error?.code == .timedOut)
        #expect(server.verify().isEmpty)
    }

    @Test("A JSON answer whose value doesn't encode throws, with the encoder's error and the stub's line")
    func jsonThatDoesNotEncodeThrowsAtItsLine() throws {
        let stubSite = #_sourceLocation

        let failure = encodingFailure {
            try StubResponse.json(Double.nan, sourceLocation: stubSite)
        }

        let thrown = try #require(failure)
        #expect(thrown.underlyingError is EncodingError)
        #expect(thrown.sourceLocation == stubSite)
    }

    @Test("A broken stub's error says why it didn't encode")
    func brokenStubSaysWhyItDidNotEncode() {
        let stubSite = #_sourceLocation

        let failure = StubEncodingFailed(UnencodableProfile(), sourceLocation: stubSite)

        #expect(failure.underlyingError is UnencodableProfile)
        #expect(failure.sourceLocation == stubSite)
        #expect(failure.description == "The stub response didn't encode: UnencodableProfile()")
    }
}

/// What a test's encoder throws for a profile it can't write.
private struct UnencodableProfile: Error { }
