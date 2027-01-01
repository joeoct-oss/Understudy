//
//  SpyStorage.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// An answer the double's initializer takes: the spy it fills, the type it takes, the obvious
/// value it defaults to, if the type has one, and whether the spy makes stream feeds without it.
struct InitialAnswer {
    let name: String
    let output: String
    let obvious: String?
    let isFed: Bool
}

extension GenerateSpiesMacro {
    /// One stored spy per requirement, and an initializer that takes every answer with no safe
    /// default, defaulting those with an obvious value. An actor's spies are `nonisolated`, so a
    /// test reads them without `await`, and so is `nonisolatedSpy` under a global actor.
    static func storage(
        for requirements: [any Requirement],
        in typeName: String,
        access: String,
        isActor: Bool,
        isGlobalActor: Bool = false,
        parents: [ProtocolSpy.Parent] = [],
        nonisolatedSpy: String? = nil,
        fake: FakeStorage? = nil,
        fakeType: FakeTypeStorage? = nil
    ) throws -> [WrittenMember] {
        let names = try spyNames(for: requirements)
        let prefix = access.isEmpty ? "" : access + " "
        let spyPrefix = prefix + (isActor ? "nonisolated " : "")
        let statics = zip(requirements, names).filter { requirement, _ in requirement.isStatic }
        // `var` because the parents' spies, the instance spies and the initializer are added below.
        var declarations = try staticStorage(
            for: statics,
            in: typeName,
            prefix: prefix,
            isGlobalActor: isGlobalActor,
            fakeType: fakeType
        )
        for parent in parents {
            declarations.append(WrittenMember("\(spyPrefix)let \(parent.property): \(parent.spyType)"))
        }
        let instances = zip(requirements, names).filter { requirement, _ in !requirement.isStatic }
        let identitySpy = isActor ? nil : nonisolatedSpy
        let (spies, answers) = instanceSpies(for: instances, prefix: spyPrefix, nonisolatedSpy: identitySpy)
        declarations += spies
        declarations += fake?.members(taking: parents, and: answers, prefix: prefix) ?? []
        // Under a global actor, a `nonisolated` protocol `init` delegates to the spy's own
        // initializer, which must then be `nonisolated` too, or the call would cross into the
        // actor. An actor's own initializer is synchronous, which can't be `nonisolated`.
        let delegatesNonisolated =
            isGlobalActor
            && requirements.contains { requirement in
                (requirement as? InitializerRequirement)?.nonisolatedModifier != nil
            }
        let initializerPrefix = prefix + (delegatesNonisolated ? "nonisolated " : "")
        let replacesOwn = requirements.contains { requirement in
            (requirement as? InitializerRequirement)?.parameters.isEmpty == true
        }
        if let initializer = initializer(taking: parents, and: answers, fake: fake, prefix: initializerPrefix) {
            declarations.append(initializer)
        } else if delegatesNonisolated, !replacesOwn {
            // The implicit `init()` would be on the global actor, which the `init` can't call.
            let comment = "/// Creates the double off the global actor, for the `nonisolated` `init`."
            declarations.append(WrittenMember("\(initializerPrefix)init() { }", comment: comment))
        }
        return declarations
    }

    /// The stored spies of the requirements that aren't static, and the answers the initializer
    /// must take for them. A closure answer is taken `@escaping`, because the spy keeps it. An
    /// answer with an obvious value defaults to it, so the test passes only the answers that
    /// matter to it. The spies of `nonisolatedSpy` are `nonisolated`.
    private static func instanceSpies(
        for requirements: [(any Requirement, String)],
        prefix: String,
        nonisolatedSpy: String?
    ) -> (spies: [WrittenMember], answers: [InitialAnswer]) {
        // `var` because the loop adds each requirement's spies.
        var spies: [WrittenMember] = []
        // `var` because the loop adds the answer of each requirement that needs one.
        var answers: [InitialAnswer] = []
        for (requirement, name) in requirements {
            let prefix = name == nonisolatedSpy ? prefix + "nonisolated " : prefix
            if let setSpyType = requirement.setSpyType {
                spies.append(WrittenMember("\(prefix)let \(setSpyName(for: name)) = \(setSpyType)()"))
            }
            if let feedsType = requirement.streamFeedsType {
                spies.append(WrittenMember("\(prefix)let \(feedsName(for: name)) = \(feedsType)()"))
            }
            if requirement.needsAnswer {
                spies.append(WrittenMember("\(prefix)let \(name): \(requirement.spyType)"))
                let answer = InitialAnswer(
                    name: name,
                    output: requirement.answerType,
                    obvious: requirement.obviousAnswer,
                    isFed: requirement.streamFeedsType != nil
                )
                answers.append(answer)
            } else {
                let spy = "\(requirement.spyType)(returning: \(requirement.defaultAnswer))"
                spies.append(WrittenMember("\(prefix)let \(name) = \(spy)"))
            }
        }
        return (spies, answers)
    }

    /// The initializer, or `nil` when it would take nothing. It takes each parent protocol's spy
    /// first, then names each answer after its requirement: `init(now:)` fills `nowSpy`, and
    /// `init(subscript:)` fills `subscriptSpy`, with the keyword in backticks where it's a value.
    /// A double that can stand in front of a working `fake` starts with none.
    private static func initializer(
        taking parents: [ProtocolSpy.Parent],
        and answers: [InitialAnswer],
        fake: FakeStorage?,
        prefix: String
    ) -> WrittenMember? {
        guard !answers.isEmpty || !parents.isEmpty || fake != nil else {
            return nil
        }
        let (parameters, assignments) = parametersAndAssignments(taking: parents, and: answers)
        let what =
            parents.isEmpty
            ? "each requirement's answer"
            : "the spies of the protocols it inherits, and each requirement's answer"
        let promise = "Creates the double with \(what) until a test scripts another."
        let comment = GeneratedComment.lines(promise, marker: "///").joined(separator: "\n")
        let noFake = fake.map { storage in ["self.\(storage.name) = \(storage.none)"] } ?? []
        let written = """
            \(prefix)init(\(parameters.joined(separator: ", "))) {
            \((assignments + noFake).joined(separator: "\n").indented)
            }
            """
        return WrittenMember(written, comment: comment)
    }

    /// The parameters an initializer takes for the parents' spies and the first answers, and the
    /// statements that keep them.
    static func parametersAndAssignments(
        taking parents: [ProtocolSpy.Parent],
        and answers: [InitialAnswer]
    ) -> (parameters: [String], assignments: [String]) {
        let selfAnswer = selfAnswerName(
            avoiding: parents.map(\.label) + answers.map { answer in label(of: answer.name) }
        )
        let parameters =
            parents.map { parent in "\(parent.label): \(parent.spyType)" }
            + answers.map { answer in
                "\(parameter(for: answer.name, selfAnswer: selfAnswer)): \(answer.output)"
                    + (answer.obvious.map { value in " = \(value)" } ?? "")
            }
        let assignments =
            parents.map { parent in "self.\(parent.property) = \(valueReference(to: parent.label))" }
            + answers.map { answer in
                let value = answerValue(for: answer.name, selfAnswer: selfAnswer)
                let feeding = answer.isFed ? ", feeding: self.\(feedsName(for: answer.name))" : ""
                return "self.\(answer.name) = .init(returning: \(value)\(feeding))"
            }
        return (parameters, assignments)
    }

    /// The box of static spies, held in a task local so each test can have its own, and a static
    /// property per spy that reads the current box. Under a global actor they are `nonisolated`,
    /// so the conformance to `StaticSpies` doesn't cross into the actor's code and a test reads the
    /// spies without `await`. With a `fakeType`, the box also holds the working type a test sends
    /// unscripted calls to, and the double gets `forwardStatics(to:)`.
    private static func staticStorage(
        for statics: [(any Requirement, String)],
        in typeName: String,
        prefix: String,
        isGlobalActor: Bool,
        fakeType: FakeTypeStorage?
    ) throws -> [WrittenMember] {
        guard !statics.isEmpty else {
            return []
        }
        let box = GeneratedName.staticsBox
        let isolation = isGlobalActor ? "nonisolated " : ""
        let spies = try statics.map { requirement, name in
            try boxedSpy(of: requirement, named: name)
        }
        let stored = fakeType.map { storage in [storage.stored] } ?? []
        let members = (spies + stored + [boxInitializer(for: statics)].compactMap(\.self)).joined(separator: "\n")
        let readers = statics.flatMap { requirement, name in
            boxReaders(for: requirement, named: name, prefix: prefix + isolation)
        }
        let current = "_Concurrency.TaskLocal(wrappedValue: __UnderstudyStatics())"
        let boxClass = """
            \(prefix)final class __UnderstudyStatics: \(GeneratedName.sendable) {
            \(members.indented)
            }
            """
        // A function rather than a closure, since Swift 6.2.0 refuses a closure as this type.
        let parameter = "_ test: nonisolated(nonsending) () async throws -> \(GeneratedName.void)"
        let runner = """
            private nonisolated(nonsending) static func \(GeneratedName.freshSpiesRunner)(\(parameter)) async throws {
                try await \(typeName).\(box).withValue(__UnderstudyStatics()) {
                    try await test()
                }
            }
            """
        return [
            WrittenMember(
                boxClass,
                comment: "/// The static spies of one test, or of every test that runs without `.freshSpies(_:)`."
            ),
            WrittenMember("private \(isolation)static let \(box) = \(current)"),
            WrittenMember(runner),
            WrittenMember(
                "\(prefix)\(isolation)static let withFreshSpies: \(GeneratedName.freshSpiesRun) = "
                    + GeneratedName.freshSpiesRunner
            ),
        ] + readers + (fakeType?.members(prefix: prefix, isolation: isolation) ?? [])
    }

    /// The static properties a test reads `requirement`'s spy, and its stream feeds, through: each
    /// reads this test's box. `prefix` is what goes before `static`.
    private static func boxReaders(
        for requirement: any Requirement,
        named name: String,
        prefix: String
    ) -> [WrittenMember] {
        requirement.testMembers(spy: name).map { member in
            let what = member.name == name ? "spy" : "stream feeds"
            let comment = """
                /// The \(what) for `\(requirement.baseName)` in this test's box:
                /// `.freshSpies(_:)` gives each test its own.
                """
            let reader = """
                \(prefix)static var \(member.name): \(member.type) {
                    \(GeneratedName.staticsBox).get().\(member.name)
                }
                """
            return WrittenMember(reader, comment: comment)
        }
    }

    /// What the box declares for a static requirement: its spy, or, for one that returns a stream a
    /// test can feed, its feeds and then its spy, which the box's own initializer sets.
    private static func boxedSpy(of requirement: any Requirement, named name: String) throws -> String {
        guard let feedsType = requirement.streamFeedsType else {
            return "let \(name) = \(requirement.spyType)(returning: \(try firstStaticAnswer(of: requirement)))"
        }
        return "let \(feedsName(for: name)) = \(feedsType)()\nlet \(name): \(requirement.spyType)"
    }

    /// The box's initializer, which gives each static spy that answers with streams its feeds;
    /// `nil` when none does.
    private static func boxInitializer(for statics: [(any Requirement, String)]) -> String? {
        let assignments = statics.filter { requirement, _ in requirement.streamFeedsType != nil }
            .map { _, name in "self.\(name) = .init(feeding: self.\(feedsName(for: name)))" }
        return assignments.isEmpty ? nil : "init() {\n\(assignments.joined(separator: "\n").indented)\n}"
    }

    /// The answer a static spy starts with. No initializer takes it, so it is the obvious one; a
    /// requirement whose answer has none is refused.
    private static func firstStaticAnswer(of requirement: any Requirement) throws -> String {
        guard let first = requirement.needsAnswer ? requirement.obviousAnswer : requirement.defaultAnswer else {
            throw UnderstudyError(
                "'\(requirement.baseName)' is static, so no initializer takes its first answer, and "
                    + "'\(requirement.answerType)' has no obvious one; make it optional, or write its "
                    + "double by hand",
                at: requirement.nameToken
            )
        }
        return first
    }

    /// The initializer's label for a spy's answer: the spy's name without its suffix.
    static func label(of spy: String) -> String {
        String(spy.dropLast(spySuffix.count))
    }

    /// The initializer's parameter for `spy`'s answer: its label alone, or `self` with the name
    /// `selfAnswer`, since a parameter named `self` would hide the double.
    private static func parameter(for spy: String, selfAnswer: String) -> String {
        let label = label(of: spy)
        return label == "self" ? "self \(selfAnswer)" : label
    }

    /// The value the initializer reads `spy`'s answer from, the name ``parameter(for:selfAnswer:)``
    /// gives it.
    private static func answerValue(for spy: String, selfAnswer: String) -> String {
        let label = label(of: spy)
        return label == "self" ? selfAnswer : valueReference(to: label)
    }

    /// The name the answer of a requirement named `self` takes inside the initializer: the
    /// generated name, with a number after it when another parameter already has that name, as
    /// the answer of a requirement named `understudySelfAnswer` would.
    private static func selfAnswerName(avoiding labels: [String]) -> String {
        let taken = Set(labels)
        let numbered = (2...).lazy.map { number in GeneratedName.selfAnswer + String(number) }
        return taken.contains(GeneratedName.selfAnswer)
            ? numbered.first { name in !taken.contains(name) } ?? GeneratedName.selfAnswer
            : GeneratedName.selfAnswer
    }
}
