//
//  FakeTypeStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// How a double's box of static spies keeps the working type they stand in front of, and the
/// `forwardStatics(to:)` that takes one.
struct FakeTypeStorage {
    /// The name of the box's property that holds the type, and of the static property that reads
    /// it.
    let name: String
    /// The protocol the type conforms to, such as `FeatureFlags`.
    let protocolType: String
    /// Whether the double calls the type only on a global actor, where a type whose conformance is
    /// on that actor is safe too.
    let staysOnActor: Bool
    /// The names of the static spies whose unscripted calls go to the type.
    let forwardedSpies: [String]
    /// The names of the spies of the other static requirements.
    let keptSpies: [String]
    /// Whether nothing but the double reads the type: a child's spy reads a protocol's.
    let isPrivate: Bool

    /// Whether the type conforms to more than one protocol, as in `Store & Sendable`.
    private var isComposition: Bool {
        protocolType.contains("&")
    }

    /// The type of what holds the working type, whatever the type is.
    private var holder: String {
        "\(GeneratedName.workingFakeType)<any \(isComposition ? "(\(protocolType))" : protocolType).Type>"
    }

    /// The box's property that holds the type, or none.
    var stored: String {
        "let \(name) = \(holder)()"
    }

    /// A comment that names the static requirements the type never gets; none when it gets them
    /// all.
    private var note: [String] {
        guard !keptSpies.isEmpty else {
            return []
        }
        let names = keptSpies.map { name in "`\(name)`" }.joined(separator: ", ")
        return GeneratedComment.lines("Never passed on to the type, so scripted as usual: \(names).", marker: "//")
    }

    /// The static property that reads this test's working type, for the double's bodies and those
    /// of a child's spy, and `forwardStatics(to:)`. `isolation` is what goes before `static`, such
    /// as `nonisolated `.
    func members(prefix: String, isolation: String) -> [WrittenMember] {
        let access = isPrivate ? "private " : prefix
        let passed = forwardedSpies.map { spy in "statics.\(spy).willForward()" }
        let constraint = staysOnActor ? protocolType : "\(protocolType) & \(GeneratedName.fakeOnAnyActor)"
        // The type first: a call from another task never finds a spy that forwards and no type.
        let statements =
            note + ["let statics = \(GeneratedName.staticsBox).get()", "statics.\(name).forward(to: type)"] + passed
        let workingType = """
            \(access + isolation)static var \(name): \(holder) {
                \(GeneratedName.staticsBox).get().\(name)
            }
            """
        let forwardingComment = """
            /// Puts this test's static spies in front of a working type, which answers every static
            /// call the test scripts no answer for. Answers scripted before for those are dropped.
            """
        let forwardStatics = """
            \(prefix + isolation)static func forwardStatics(to type: (some \(constraint)).Type) {
            \(statements.joined(separator: "\n").indented)
            }
            """
        return [
            WrittenMember(
                workingType,
                comment: "/// The working type that this test's unscripted static calls go to, if there is one."
            ),
            WrittenMember(forwardStatics, comment: forwardingComment),
        ]
    }
}
