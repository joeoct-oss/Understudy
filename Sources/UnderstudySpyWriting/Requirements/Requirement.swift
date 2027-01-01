//
//  Requirement.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// A requirement a double stands in for, with its own spy: a function, a property, a subscript or
/// an initializer.
protocol Requirement {
    /// The name the requirement is declared with, where errors about it point.
    var nameToken: TokenSyntax { get }
    /// The argument labels, which tell overloads apart; none for a property.
    var labels: [String] { get }
    /// The spy's type.
    var spyType: String { get }
    /// Whether the double's initializer must ask for the spy's first answer.
    var needsAnswer: Bool { get }
    /// The first answer when the initializer doesn't ask for one: `()` or `nil`.
    var defaultAnswer: String { get }
    /// The type the initializer takes the answer as, `@escaping` for a closure the spy keeps.
    var answerType: String { get }
    /// The answer the initializer gives when the test passes none, for a type with an obvious one,
    /// such as `""` for `String`; `nil` when the test must pass one.
    var obviousAnswer: String? { get }
    /// The type of a second spy that keeps the sets, for a settable subscript; `nil` for others.
    var setSpyType: String? { get }
    /// The type of the list that keeps the feeds of the streams the spy answers with, for a
    /// requirement that returns a stream a test can feed; `nil` for others.
    var streamFeedsType: String? { get }
    /// Whether it is `static`, so its spy lives in the double's box of static spies.
    var isStatic: Bool { get }

    /// The requirement written out to call `spy`, for the spy class next to a protocol. With a
    /// `fake`, an unscripted call goes on to it. It is text, since the class is parsed whole.
    func implementation(spy: String, access: String, fake: FakeReach?) -> String
}

extension Requirement {
    /// The name the spy is named after.
    var baseName: String {
        nameToken.text
    }

    /// No second spy: only a settable subscript has one.
    var setSpyType: String? {
        nil
    }

    /// No feeds: only a function and a subscript can return a stream a test feeds.
    var streamFeedsType: String? {
        nil
    }

    /// Not static, unless the requirement says so.
    var isStatic: Bool {
        false
    }
}

extension Requirement {
    /// The names and types of what a test reaches the requirement's calls through, when its spy is
    /// named `spy`: the spy, then the feeds of a stream, then the spy of a subscript's sets.
    func testMembers(spy: String) -> [(name: String, type: String)] {
        let feeds = streamFeedsType.map { type in (name: feedsName(for: spy), type: type) }
        let sets = setSpyType.map { type in (name: setSpyName(for: spy), type: type) }
        return [(name: spy, type: spyType)] + [feeds, sets].compactMap(\.self)
    }
}

/// A requirement a class marks with `@Spied` or `@SpiedProperty`, which reaches its spy through a
/// private forwarder `@GenerateSpies` writes into the class.
protocol SpiedMember: Requirement {
    /// Whether it is on its double's own actor and isn't async, so it can't await a fake that is
    /// another actor.
    var isOnActor: Bool { get }

    /// Whether a double with `isolation`, in front of a working fake, can pass an unscripted call
    /// on to it.
    func isForwardable(from isolation: DoubleIsolation) -> Bool

    /// What the requirement goes through to reach `spy` on a class, and the `fake` an unscripted
    /// call goes to, when it has one.
    func forwarder(spy: String, fake: FakeReach?) -> DeclSyntax

    /// The requirement written out to hand each call to the same member of `holder`, the spy of the
    /// protocol that declares it, for the spy of a protocol that inherits that one.
    func passedOn(to holder: String, access: String) -> String
}
