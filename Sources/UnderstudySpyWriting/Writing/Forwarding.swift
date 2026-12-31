//
//  Forwarding.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// The code that lets a child protocol's spy answer this protocol's requirements through this
/// protocol's spy.
extension ProtocolSpy {
    /// The protocol a child protocol's spy adopts to forward this protocol's requirements to
    /// this protocol's spy. A protocol that can't be forwarded, for one of the reasons in
    /// `whyNotForwarded`, gets one that is unavailable, whose message the child's spy shows.
    func forwardingProtocol() -> DeclSyntax {
        let forwarding = forwardingName(of: name)
        guard let why = whyNotForwarded else {
            let stored = own.property
            let inherited = ([name] + parents.map(\.forwarding) + ["AnyObject"]).joined(separator: ", ")
            let comment = GeneratedComment.documentation(
                "Lets the spy of a protocol that inherits `\(name)` answer its requirements through a "
                    + "`\(spyName)`, written by `@GenerateSpies`."
            )
            let start = comment + availability + actors + prefix
            return """
                \(raw: start)protocol \(raw: forwarding): \(raw: inherited) {
                    /// The spy that keeps the calls to `\(raw: name)`'s requirements.
                    var \(raw: stored): \(raw: spyName) { get }
                }
                """
        }
        let bareName = FunctionRequirement.unescaped(name)
        let message =
            "@GenerateSpies: '\(bareName)' \(why), so the spy of a protocol that inherits it can't "
            + "forward to its spy; use @GenerateSpies on a class or an actor that conforms to that protocol"
        let comment = GeneratedComment.documentation(
            "Stands in for the forwarding protocol `\(name)` can't have, so the spy of a protocol that "
                + "inherits it explains why, written by `@GenerateSpies`."
        )
        return """
            \(raw: comment)\(raw: availability)@available(*, unavailable, message: \(literal: message))
            \(raw: prefix)protocol \(raw: forwarding) { }
            """
    }

    /// The extension that answers this protocol's requirements, for a type that adopts its
    /// forwarding protocol, through the spy it stores; `nil` when it can't be forwarded. It also
    /// reaches this protocol's parents' spies through it, so a grandchild's spy forwards too.
    func forwardingExtension() -> ExtensionDeclSyntax? {
        guard whyNotForwarded == nil else {
            return nil
        }
        let spies = zip(requirements, spyNames).flatMap { requirement, spy in
            forwardedSpies(of: requirement, named: spy, through: own)
        }
        let grandparents = parents.map { parent in
            "\(prefix)var \(parent.property): \(parent.spyType) { self.\(own.property).\(parent.property) }"
        }
        let implementations = zip(requirements, spyNames).map { requirement, spy in
            inheritedImplementation(of: requirement, spy: spy)
        }
        let body = (spies + grandparents + implementations).joined(separator: "\n\n")
        let sendable = forwardsFromOffTheActor ? ", Self: \(GeneratedName.sendable)" : ""
        let source = """
            \(availability)\(actors)extension \(name) where Self: \(own.forwarding)\(sendable) {
            \(body.indented)
            }
            """
        return try? ExtensionDeclSyntax("\(raw: source)")
    }

    /// The requirement as the forwarding extension answers it: through the parent spy's own member,
    /// which asks for a scripted answer and then its fake. One the spy never passes on to a fake,
    /// such as one whose arguments a body can't hand to another call, calls `spy` itself.
    private func inheritedImplementation(of requirement: any Requirement, spy: String) -> String {
        guard let member = requirement as? any SpiedMember,
            forwardedSpies.contains(spy) || forwardedStatics.contains(spy)
        else {
            return implementation(of: requirement, spy: spy)
        }
        return member.passedOn(to: requirement.isStatic ? own.spyType : "self." + own.property, access: access)
    }

    /// The computed properties that reach `requirement`'s spies, and its stream feeds, in the
    /// stored parent spy, so a test reads them on the child's spy and the forwarded implementation
    /// calls them.
    private func forwardedSpies(
        of requirement: any Requirement,
        named spy: String,
        through own: Parent
    ) -> [String] {
        let holder = requirement.isStatic ? own.spyType : "self." + own.property
        let keyword = requirement.isStatic ? "static var" : "var"
        return requirement.testMembers(spy: spy).map { member in
            "\(prefix)\(keyword) \(member.name): \(member.type) { \(holder).\(member.name) }"
        }
    }
}

/// The name of the protocol that forwards `protocolName`'s requirements to its spy, such as
/// `BaseSpyForwarding` for `Base` or `` `Base` ``.
func forwardingName(of protocolName: String) -> String {
    unescapingLastName(of: protocolName) + spySuffix + "Forwarding"
}

/// `typeName` with the backticks taken off its last name only, such as `` `repeat`.Store `` for
/// `` `repeat`.`Store` ``: a module named with a keyword still needs them.
func unescapingLastName(of typeName: String) -> String {
    guard let lastDot = typeName.lastIndex(of: ".") else {
        return FunctionRequirement.unescaped(typeName)
    }
    let lastName = typeName[typeName.index(after: lastDot)...]
    return typeName[...lastDot] + FunctionRequirement.unescaped(String(lastName))
}
