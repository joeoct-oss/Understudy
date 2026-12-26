//
//  FakeStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// How a protocol's spy keeps the working fake it stands in front of, and the initializer that
/// takes one.
struct FakeStorage {
    /// The name of the spy's stored property that holds the fake.
    let name: String
    /// The protocol, with its associated types when it has any, such as `Repository<Item>`.
    let protocolType: String
    /// Whether the fake must be an object: a set through a copy of a struct would be lost.
    let isObject: Bool
    /// The requirements whose unscripted calls go to the fake, each with its spy's name.
    let forwarded: [(requirement: any Requirement, spy: String)]
    /// The names of the spies of the other requirements that aren't static.
    let keptSpies: [String]
    /// Whether nothing but the double reads the stored fake: a child's spy reads a protocol's.
    let isPrivate: Bool

    /// A comment that names the requirements the fake never gets; none when it gets them all.
    private var note: [String] {
        guard !keptSpies.isEmpty else {
            return []
        }
        let names = keptSpies.map { name in "`\(name)`" }.joined(separator: ", ")
        return ["// Never passed on to the fake, so scripted as usual: \(names)."]
    }

    /// The stored property that holds the fake, or none, and
    /// `init(forwardingTo:)`.
    func members(taking parents: [ProtocolSpy.Parent], and answers: [InitialAnswer], prefix: String) -> [DeclSyntax] {
        let access = isPrivate ? "private " : prefix
        return [
            """
            /// The working fake that unscripted calls go to, if there is one.
            \(raw: access)let \(raw: name): \(raw: GeneratedName.workingFake)<any \(raw: protocolType)>
            """,
            initializer(taking: parents, and: answers, prefix: prefix),
        ]
    }

    /// `init(forwardingTo:)`: it takes the fake, the parents' spies, and the `answers` of the
    /// requirements that can't be passed on, which its body names.
    private func initializer(
        taking parents: [ProtocolSpy.Parent],
        and answers: [InitialAnswer],
        prefix: String
    ) -> DeclSyntax {
        let kept = answers.filter { answer in keptSpies.contains(answer.name) }
        let (parameters, assignments) = GenerateSpiesMacro.parametersAndAssignments(taking: parents, and: kept)
        let created = forwarded.filter { requirement, _ in requirement.needsAnswer }
            .map { _, name in "self.\(name) = .forwarding()" }
        let started = forwarded.filter { requirement, _ in !requirement.needsAnswer }.map(\.1)
        let sets = forwarded.filter { requirement, _ in requirement.setSpyType != nil }
            .map { _, name in setSpyName(for: name) }
        let taken = ["forwardingTo \(name): some \(protocolType)" + (isObject ? " & Swift.AnyObject" : "")]
        // In two steps, with its type: Swift 6.0 crashes on one longer sum.
        let passed = (started + sets).map { name in "self.\(name).willForward()" }
        let statements: [String] = note + ["self.\(name) = .init(\(name))"] + assignments + created + passed
        return """
            /// Creates the double in front of a working fake, which answers every call the test
            /// scripts no answer for.
            \(raw: prefix)init(\(raw: (taken + parameters).joined(separator: ", "))) {
            \(raw: statements.joined(separator: "\n"))
            }
            """
    }
}
