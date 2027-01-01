//
//  GeneratedNames.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// The names generated code uses for the types it reaches outside the double, each written with
/// its module, so a type of the same name in the test's own module can't take its place.
enum GeneratedName {
    static let spy = "Understudy.Spy"
    static let throwingSpy = "Understudy.ThrowingSpy"
    static let propertySpy = "Understudy.PropertySpy"
    static let streamFeeds = "Understudy.StreamFeeds"
    static let streamFeed = "Understudy.StreamFeed"
    static let throwingStreamFeed = "Understudy.ThrowingStreamFeed"
    static let staticSpies = "Understudy.StaticSpies"
    static let freshSpiesRun = "Understudy.FreshSpiesRun"
    static let workingFake = "Understudy.WorkingFake"
    static let workingActor = "Understudy.WorkingActor"
    static let workingFakeType = "Understudy.WorkingFakeType"
    static let fakeOnAnyActor = "Understudy.FakeOnAnyActor"
    static let unownedSerialExecutor = "_Concurrency.UnownedSerialExecutor"
    /// The spy's stored property that holds the working fake it stands in front of.
    static let storedFake = "__understudy_fake"
    /// The task local that holds a double's box of static spies.
    static let staticsBox = "__understudy_statics"
    /// The static function that runs a test with a fresh box of static spies.
    static let freshSpiesRunner = "__understudy_runWithFreshSpies"
    /// The static property that holds the working type a double's static members stand in front of.
    static let storedFakeType = "__understudy_fakeType"
    /// The name a body gives the fake on the fake's own actor.
    static let workingFakeParameter = "__understudy_working"
    /// The name a body gives its spy's scripted answer.
    static let answer = "__understudy_answer"
    static let void = "Swift.Void"
    static let bool = "Swift.Bool"
    static let sendable = "Swift.Sendable"
    static let hashable = "Swift.Hashable"
    static let copyable = "Swift.Copyable"
    static let fatalError = "Swift.fatalError"
    /// The name a wrong-typed error is caught as, which no generic parameter is likely to have:
    /// a bare `catch` names it `error`, which would hide a generic parameter named `error`.
    static let caughtError = "understudyCaughtError"
    /// The name the initializer gives the answer of a requirement named `self`, whose label
    /// `self` would hide the double itself as a parameter's name.
    static let selfAnswer = "understudySelfAnswer"
}

/// The name of the spy that keeps a subscript's sets, from the name of the one that keeps its
/// gets: `subscriptSetSpy` for `subscriptSpy`.
func setSpyName(for spy: String) -> String {
    spy.dropLast(spySuffix.count) + "Set" + spySuffix
}

/// The name of the list that keeps the feeds of the streams a spy answers with, from the spy's
/// name: `pricesFeeds` for `pricesSpy`.
func feedsName(for spy: String) -> String {
    spy.dropLast(spySuffix.count) + "Feeds"
}

/// `name` read as a value: as it is, or in backticks when Swift reads it as a keyword. A
/// keyword, `subscript` or `return`, is a label or a parameter's name as it is, but a value only
/// in backticks.
func valueReference(to name: String) -> String {
    let parsed = ExprSyntax("\(raw: name)")
    guard let reference = parsed.as(DeclReferenceExprSyntax.self), !parsed.hasError,
        case .identifier = reference.baseName.tokenKind
    else {
        return "`\(name)`"
    }
    return name
}

/// Names each requirement's spy: its base name, with its argument labels added when another
/// requirement shares the base name.
func spyNames(for requirements: [any Requirement]) throws -> [String] {
    // A name in backticks, `` `repeat` ``, is a keyword; its spy's name, `repeatSpy`, isn't. And
    // `` `run` `` is the same name as `run`, so the two are overloads of each other.
    let counts = Dictionary(grouping: requirements) { requirement in
        FunctionRequirement.unescaped(requirement.baseName)
    }
    .mapValues(\.count)
    let names = requirements.map { requirement in
        let baseName = FunctionRequirement.unescaped(requirement.baseName)
        guard counts[baseName, default: 0] > 1 else {
            return baseName + spySuffix
        }
        let labels = requirement.labels.filter { label in label != "_" }.map(FunctionRequirement.unescaped)
        return baseName + labels.map(capitalized).joined() + spySuffix
    }
    // `var` because each name is inserted as it is given, to find a repeat.
    var seen = Set<String>()
    for (requirement, name) in zip(requirements, names) where !seen.insert(name).inserted {
        throw UnderstudyError(
            "two requirements would both be spied on as '\(name)'; rename one",
            at: requirement.nameToken
        )
    }
    return names
}

/// Every spy's name ends with this, so a spy never shares its name with the function it stands in
/// for: `refreshSpy` for `refresh()`, `productSpy` for `product(id:)`.
let spySuffix = "Spy"

/// `label` with its first letter in upper case.
private func capitalized(_ label: String) -> String {
    label.prefix(1).uppercased() + label.dropFirst()
}
