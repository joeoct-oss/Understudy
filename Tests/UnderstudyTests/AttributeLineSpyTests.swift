//
//  AttributeLineSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The spies of protocols with an access level, whose requirements have an attribute or a modifier
/// on a line of its own: the macro writes the access level before the word on the next line.
@Suite("Spies of requirements with an attribute on its own line")
struct AttributeLineSpyTests {
    @Test("A public protocol's functions and subscript are recorded, whatever is on the line above them")
    func publicProtocolWithAttributesOnTheirOwnLinesHasASpy() async throws {
        try await StrongboxSpy.withFreshSpies {
            let strongbox = StrongboxSpy(subscript: "Ring", save: 3, count: 4)

            let saved = strongbox.save("Ring")
            strongbox.empty()
            await strongbox.show()
            StrongboxSpy.openSpy.willReturn(true)

            #expect(saved == 3)
            #expect(strongbox.count() == 4)
            #expect(strongbox[shelf: 1] == "Ring")
            #expect(StrongboxSpy.open())
            #expect(strongbox.emptySpy.callCount == 1)
            #expect(strongbox.showSpy.callCount == 1)
        }
    }

    @Test("A package protocol's function is recorded, with its attribute on the line above")
    func packageProtocolWithAnAttributeOnItsOwnLineHasASpy() {
        let checkpoint = CheckpointSpy(admit: 7)

        checkpoint.admit("Ana")

        let expectedNames = ["Ana"]
        #expect(checkpoint.admitSpy.calls == expectedNames)
    }
}

/// Keeps valuables, with one requirement for each thing that can be on the line above it.
@GenerateSpies
public protocol Strongbox: Sendable {
    // swift-format-ignore
    /// Whether the box is open.
    static
    func open() -> Bool

    /// What is on `shelf`.
    @available(macOS 13, *)
    subscript(shelf shelf: Int) -> String { get }

    /// Puts `name` away, and gives the shelf it is on.
    @discardableResult
    func save(_ name: String) -> Int

    /// Takes everything out.
    @available(macOS 13, *)
    func empty()

    /// Shows what is inside, on the main actor.
    @MainActor
    func show()

    /// How many things are inside.
    #if compiler(>=6.0)
        @available(macOS 13, *)
    #endif
    func count() -> Int
}

/// Lets people in, one at a time.
@GenerateSpies
package protocol Checkpoint {
    @discardableResult
    func admit(_ name: String) -> Int
}
