//
//  AnswerByWhatTheRequestHoldsGuide.swift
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

/// The examples of the "Answer by what the request holds" guide, as the guide shows them.
@Suite("Guide: answer by what the request holds")
struct AnswerByWhatTheRequestHoldsGuide {
    let server: StubServer

    init() {
        server = StubServer()
    }

    @Test("A header picks the answer")
    func answersByHeader() async throws {
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(.status(401))
        profileRoute.willReturn(
            .status(200),
            when: { request in request.bearerToken == "good" }
        )

        let refused = try await fetch("https://api.example.com/me", through: server.session())
        let accepted = try await fetch(
            "https://api.example.com/me",
            through: server.session(),
            headers: ["Authorization": "Bearer good"]
        )

        #expect(refused.status == 401)
        #expect(accepted.status == 200)
    }

    @Test("A JSON field picks the answer")
    func answersByJSONField() async throws {
        let loginRoute = server.route(.post, "/login")
        let newSession = ["token": "good"]
        loginRoute.willReturn(
            try .json(newSession),
            when: { request in
                request.hasJSONBody(
                    containing: ["username": "ada", "remember": true]
                )
            }
        )
        loginRoute.willReturn(
            .status(401),
            when: { request in
                request.jsonField("username") == "mallory"
            }
        )

        let accepted = try await fetch(
            "https://api.example.com/login",
            through: server.session(),
            method: "POST",
            body: Data(#"{"username":"ada","password":"secret","remember":true}"#.utf8)
        )
        let refused = try await fetch(
            "https://api.example.com/login",
            through: server.session(),
            method: "POST",
            body: Data(#"{"username":"mallory","password":"guess"}"#.utf8)
        )

        #expect(accepted.status == 200)
        #expect(refused.status == 401)
    }

    @Test("A form field picks the answer")
    func answersByFormField() async throws {
        let tokenRoute = server.route(.post, "/token")
        tokenRoute.willReturn(.oauthToken(access: "new"))
        tokenRoute.willReturn(
            .status(400),
            when: { request in
                request.formValue("grant_type") != "refresh_token"
            }
        )

        let refused = try await fetch(
            "https://api.example.com/token",
            through: server.session(),
            method: "POST",
            headers: ["Content-Type": "application/x-www-form-urlencoded"],
            body: Data("grant_type=password".utf8)
        )

        #expect(refused.status == 400)
    }

    @Test("An answer is worked out from the request")
    func worksOutTheAnswer() async throws {
        let orderRoute = server.route(.post, "/orders")
        orderRoute.willAnswer { request in
            guard let product = request.jsonField("product") else {
                return .status(422)
            }
            let receipt = ["isLamp": product == "lamp"]
            return try .json(receipt)
        }

        let answered = try await fetch(
            "https://api.example.com/orders",
            through: server.session(),
            method: "POST",
            body: Data(#"{"product":"lamp"}"#.utf8)
        )
        let refused = try await fetch(
            "https://api.example.com/orders",
            through: server.session(),
            method: "POST",
            body: Data("{}".utf8)
        )

        #expect(answered.body == Data(#"{"isLamp":true}"#.utf8))
        #expect(refused.status == 422)
    }
}
