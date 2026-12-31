//
//  FakeReach.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// What a double's code runs on, which decides what it can pass on to a working fake.
enum DoubleIsolation {
    /// On no actor.
    case none
    /// On a global actor, such as `@MainActor`, where the fake lives too.
    case globalActor
    /// On the double's own actor, which isn't the fake's.
    case ownActor

    /// What the double's static members run on: an actor's are on no actor instance.
    var ofStatics: Self {
        self == .ownActor ? .none : self
    }

    /// The isolation of a double with `attributes`, which is an actor or not.
    init(isActor: Bool, attributes: AttributeListSyntax) {
        guard !isActor else {
            self = .ownActor
            return
        }
        self = attributes.mayHoldGlobalActor ? .globalActor : .none
    }
}

/// How the code a macro writes reaches the working fake its double holds. The one place that
/// decides what goes around a call to the fake.
struct FakeReach {
    /// The effects a requirement's body handles when it calls the fake.
    struct Effects {
        /// Whether the call throws.
        let throwsError: Bool
        /// The error type a typed `throws` names; `nil` for none.
        let typedError: String?
        /// Whether the call is async.
        let isAsync: Bool
        /// The type the call gives, as the requirement writes it.
        let returnType: String

        /// What goes before the call, such as `try await `.
        var keywords: String {
            (throwsError ? "try " : "") + (isAsync ? "await " : "")
        }

        /// The effects of a function that makes the call, such as ` throws(StoreError)`.
        var specifiers: String {
            throwsError ? " throws" + (typedError.map { error in "(\(error))" } ?? "") : ""
        }
    }

    /// What holds the fake, such as `self.__understudy_fake`.
    let holder: String
    /// The actor protocol the fake conforms to, such as `Crate<Item>`, when the double is an actor;
    /// `nil` otherwise.
    let actorProtocol: String?

    /// The fake itself.
    private var fake: String {
        "\(holder).called"
    }

    /// `name`, with as many underscores after it as it takes for `call` not to have it, so it never
    /// hides one of the caller's own arguments.
    private static func unusedName(_ name: String, in call: String) -> String {
        call.contains(name) ? unusedName(name + "_", in: call) : name
    }

    /// The statements that return what `member` of the fake gives, such as `.save(note)`.
    /// `isOnActor` says that the requirement is on the double's actor and can't await the fake's:
    /// the double runs on the fake's executor, so it calls the fake as code of the fake's own.
    func returning(_ member: String, isOnActor: Bool, effects: Effects) -> String {
        guard let actorProtocol, isOnActor else {
            return "return \(effects.keywords)\(fake)\(member)"
        }
        let attempt = effects.throwsError ? "try " : ""
        return onActor(actorProtocol, effects: effects, keyword: "return ") { working in
            "\(attempt)\(working)\(member)"
        }
    }

    /// The statements that set `member` of the fake, such as `.title`, to `newValue`. `isOnActor`
    /// is as ``returning(_:isOnActor:effects:)`` takes it.
    func setting(_ member: String, isOnActor: Bool) -> String {
        guard let actorProtocol, isOnActor else {
            return "\(fake)\(member) = newValue"
        }
        let effects = Effects(
            throwsError: false,
            typedError: nil,
            isAsync: false,
            returnType: GeneratedName.void
        )
        return onActor(actorProtocol, effects: effects, keyword: "") { working in
            "\(working)\(member) = newValue"
        }
    }

    /// The statements that make `call`, given the fake's name there, on the fake's actor. `keyword`
    /// is what goes before them, `return ` for a call that answers.
    private func onActor(
        _ actorProtocol: String,
        effects: Effects,
        keyword: String,
        _ call: (_ working: String) -> String
    ) -> String {
        let written = call("")
        let working = Self.unusedName(GeneratedName.workingFakeParameter, in: written)
        let made = call(working)
        let attempt = effects.throwsError ? "try " : ""
        // `assumeIsolated` forgets the type of an error, so a typed one leaves it in a result.
        let (body, unwrapping) =
            effects.typedError.map { error in
                ("Swift.Result { () throws(\(error)) in\n\(made.indented)\n}", ".get()")
            } ?? (made, "")
        let isolated = { (fake: String) in
            "\(keyword)\(attempt)\(fake).assumeIsolated { \(working) in\n\(body.indented)\n}\(unwrapping)"
        }
        // Swift 6.0 crashes on `assumeIsolated` through `any` of a protocol with its associated
        // types named, so the call goes through a generic function there.
        guard actorProtocol.contains("<") else {
            return isolated(fake)
        }
        let function = Self.unusedName(GeneratedName.forwardingFunction, in: written)
        let parameter = Self.unusedName(GeneratedName.storedFake, in: written)
        return """
            func \(function)(to \(parameter): some \(actorProtocol))\(effects.specifiers) -> \(effects.returnType) {
            \(isolated(parameter).indented)
            }
            \(keyword)\(attempt)\(function)(to: \(fake))
            """
    }
}
