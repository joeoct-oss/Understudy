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
    /// Whether the double is an actor, whose fake is one too.
    let isActor: Bool

    /// Whether the double runs on its fake's executor: it is an actor, and a requirement on it must
    /// call the fake without `await`.
    var sharesExecutor: Bool {
        isActor && forwarded.contains { requirement, _ in (requirement as? any SpiedMember)?.isOnActor == true }
    }

    /// The value the stored property has with no fake.
    var none: String {
        sharesExecutor ? ".init()" : ".init(nil)"
    }

    /// A comment that names the requirements the fake never gets; none when it gets them all.
    private var note: [String] {
        guard !keptSpies.isEmpty else {
            return []
        }
        let names = keptSpies.map { name in "`\(name)`" }.joined(separator: ", ")
        return GeneratedComment.lines("Never passed on to the fake, so scripted as usual: \(names).", marker: "//")
    }

    /// The stored property that holds the fake, or none, the executor of a double that runs on its
    /// fake's, and `init(forwardingTo:)`.
    func members(taking parents: [ProtocolSpy.Parent], and answers: [InitialAnswer], prefix: String) -> [WrittenMember]
    {
        let access = (isPrivate ? "private " : prefix) + (isActor ? "nonisolated " : "")
        let holder = sharesExecutor ? GeneratedName.workingActor : GeneratedName.workingFake
        let stored = WrittenMember(
            "\(access)let \(name): \(holder)<any \(protocolType)>",
            comment: "/// The working fake that unscripted calls go to, if there is one."
        )
        let unownedExecutor = """
            \(prefix)nonisolated var unownedExecutor: \(GeneratedName.unownedSerialExecutor) {
                self.\(name).unownedExecutor
            }
            """
        let executor = WrittenMember(
            unownedExecutor,
            comment: "/// The double runs where its fake runs, so it can call the fake without `await`."
        )
        return [stored] + (sharesExecutor ? [executor] : [])
            + [initializer(taking: parents, and: answers, prefix: prefix)]
    }

    /// `init(forwardingTo:)`: it takes the fake, the parents' spies, and the `answers` of the
    /// requirements that can't be passed on, which its body names.
    private func initializer(
        taking parents: [ProtocolSpy.Parent],
        and answers: [InitialAnswer],
        prefix: String
    ) -> WrittenMember {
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
        let holder = sharesExecutor ? ".init(\(name), on: \(name))" : ".init(\(name))"
        let statements: [String] = note + ["self.\(name) = \(holder)"] + assignments + created + passed
        let comment = """
            /// Creates the double in front of a working fake, which answers every call the test
            /// scripts no answer for.
            """
        let written = """
            \(prefix)init(\((taken + parameters).joined(separator: ", "))) {
            \(statements.joined(separator: "\n").indented)
            }
            """
        return WrittenMember(written, comment: comment)
    }
}
