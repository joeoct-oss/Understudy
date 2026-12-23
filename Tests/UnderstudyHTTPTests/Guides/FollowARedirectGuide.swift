//
//  FollowARedirectGuide.swift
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

/// The example of the "Follow a redirect" guide, as the guide shows it.
@Suite("Guide: follow a redirect")
struct FollowARedirectGuide {
    @Test("The session follows the move, and each route records its own request")
    func followsAMovedProfile() async throws {
        let server = StubServer()
        let oldRoute = server.route(.get, "/v1/profile")
        oldRoute.willReturn(
            .redirect(to: "/v2/profile", status: 308)
        )
        let newRoute = server.route(.get, "/v2/profile")
        let profile = ["name": "Ada"]
        newRoute.willReturn(try .json(profile))

        let (body, _) = try await server.session().data(
            from: testURL("https://api.example.com/v1/profile")
        )

        #expect(body == Data(#"{"name":"Ada"}"#.utf8))
        #expect(oldRoute.callCount == 1)
        #expect(newRoute.callCount == 1)
    }
}
