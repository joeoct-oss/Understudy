//
//  JSONBodyConditionTests.swift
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

/// A route picks its answer by the JSON body a request sent, by some of its fields or all of it.
@Suite("Routes answer by a request's JSON body")
struct JSONBodyConditionTests {
    /// A sign-in form the code under test sends.
    struct Login: Encodable {
        /// Who signs in.
        let username: String

        /// Their password.
        let password: String
    }

    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server = StubServer()

    /// A recorded request with `text` as its body.
    func recorded(_ text: String) -> RecordedRequest {
        RecordedRequest(method: .post, url: testURL("https://api.example.com/login"), body: Data(text.utf8))
    }

    /// The status `session` answers a sign-in with `body` with.
    func status(signingInWith body: String, through session: URLSession) async throws -> Int {
        let reply = try await fetch(
            "https://api.example.com/login",
            through: session,
            method: "POST",
            body: Data(body.utf8)
        )
        return reply.status
    }

    @Test("Two answers on one route are picked by the body's fields")
    func answersChosenByBody() async throws {
        let adaFields: [String: RecordedRequest.JSONValue] = ["username": "ada"]
        let loginRoute = server.route(.post, "/login")
        loginRoute.willReturn(.status(200), when: { request in request.hasJSONBody(containing: adaFields) })
        loginRoute.willReturn(.status(401), when: { request in request.jsonField("username") == "mallory" })
        let session = server.session()

        let adaStatus = try await status(signingInWith: #"{"username": "ada", "password": "secret"}"#, through: session)
        let malloryStatus = try await status(signingInWith: #"{"username": "mallory"}"#, through: session)

        #expect(adaStatus == 200)
        #expect(malloryStatus == 401)
        #expect(loginRoute.calls.count == 2)
    }

    @Test("A body containing the listed fields matches, whatever else it holds")
    func jsonBodyContainingMatchesASubset() {
        let request = recorded(#"{"user": {"name": "ada", "id": 9007199254740993}, "remember": true, "extra": [1]}"#)
        let nameAndRemember: [String: RecordedRequest.JSONValue] = ["user.name": "ada", "remember": true]
        let bigId: [String: RecordedRequest.JSONValue] = ["user.id": 9_007_199_254_740_993]
        let wrongName: [String: RecordedRequest.JSONValue] = ["user.name": "ada", "remember": false]
        let missingField: [String: RecordedRequest.JSONValue] = ["user.email": "ada@example.com"]
        let partialObject: [String: RecordedRequest.JSONValue] = ["user": ["name": "ada"]]
        let noFields: [String: RecordedRequest.JSONValue] = [:]

        #expect(request.hasJSONBody(containing: nameAndRemember))
        #expect(request.hasJSONBody(containing: bigId))
        #expect(!request.hasJSONBody(containing: wrongName))
        #expect(!request.hasJSONBody(containing: missingField))
        #expect(!request.hasJSONBody(containing: partialObject))
        #expect(request.hasJSONBody(containing: noFields))
        #expect(!recorded("username=ada").hasJSONBody(containing: noFields))
    }

    @Test("A body equals a value's JSON whatever its key order and spacing")
    func jsonBodyEqualIgnoresKeyOrder() throws {
        let login = Login(username: "ada", password: "secret")
        let reordered = recorded("{ \"password\" : \"secret\",\n \"username\" : \"ada\" }")

        #expect(try reordered.hasJSONBody(equalTo: login))
        #expect(try !reordered.hasJSONBody(equalTo: Login(username: "ada", password: "wrong")))
        #expect(try !recorded(#"{"username": "ada"}"#).hasJSONBody(equalTo: login))
        #expect(try !recorded("username=ada&password=secret").hasJSONBody(equalTo: login))
    }

    @Test("A value that doesn't encode throws, so the route chooses no answer and the test fails at its line")
    func jsonBodyEqualThrowsWhenEncodingFails() async {
        let comparisonSite = #_sourceLocation
        server.route(.get, "/me").willAnswer { request in
            try request.hasJSONBody(equalTo: Double.nan, sourceLocation: comparisonSite) ? .status(200) : .status(404)
        }

        await withKnownIssue {
            let error = await fetchError("https://api.example.com/me", through: server.session())

            #expect(error?.code == .badServerResponse)
            #expect(server.verify().count == 1)
        } matching: { issue in
            issue.sourceLocation == comparisonSite
        }
    }
}
