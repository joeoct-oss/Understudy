//
//  InheritedMembersExpansionTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import Testing

/// The extension that answers a protocol's requirements for the spies of the protocols that inherit
/// it.
@Suite("Macros write inherited requirements as calls to the parent's spy")
struct InheritedMembersExpansionTests {
    /// The body that asks for a scripted answer and then the fake is written once, in the spy
    /// itself. A call with a variadic argument can't be handed on, so its body stays whole.
    @Test("A child's spy answers through its parent spy's own members, except where Swift can't hand the call on")
    func inheritedMembersCallTheParentsOwn() throws {
        let (expanded, diagnostics) = ForwarderRefusalExpansionTests.expand(
            """
            @GenerateSpies
            protocol Screen {
                var title: String { get set }
                func show(_ text: String, on page: Int) async throws -> Int
                static func reset()
                func list(_ rows: Int...)
                subscript(row: Int) -> String { get throws }
            }
            """
        )

        #expect(diagnostics.isEmpty)
        let written = expanded.description
        let opening = try #require(written.firstRange(of: "extension Screen where Self: ScreenSpyForwarding {"))
        let inherited = written[opening.upperBound...]
        #expect(inherited.contains("get { self.screenSpy.title }"))
        #expect(inherited.contains("set { self.screenSpy.title = newValue }"))
        #expect(inherited.contains("return try await self.screenSpy.show(text, on: page)"))
        #expect(inherited.contains("return ScreenSpy.reset()"))
        #expect(inherited.contains("get throws { try self.screenSpy[row] }"))
        #expect(inherited.contains("self.listSpy(rows)"))
    }
}
