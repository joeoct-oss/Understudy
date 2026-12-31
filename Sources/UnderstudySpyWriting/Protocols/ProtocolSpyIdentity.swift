//
//  ProtocolSpyIdentity.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// How a protocol that inherits `Identifiable` shapes its spy: the generics its `id` and `ID`
/// need, and the `ID` constraints its spy's object identity can't meet.
extension ProtocolSpy {
    /// The associated type `Identifiable` declares for its `id`.
    private static let identityName = "ID"

    /// The first requirement that names the `ID` of an `Identifiable` protocol whose `where` clause
    /// doesn't say which type that is; `nil` for none. The extension that forwards to the spy can't
    /// tell that such an `ID` is the spy's.
    var requirementNamingIdentity: (any Requirement)? {
        let clauses = declaration.genericWhereClause?.requirements ?? []
        let isFixed = clauses.contains { clause in
            guard let sameType = clause.requirement.as(SameTypeRequirementSyntax.self) else {
                return false
            }
            let sides = [sameType.leftType.trimmedDescription, sameType.rightType.trimmedDescription]
            return sides.contains(Self.identityName) || sides.contains("Self." + Self.identityName)
        }
        return isIdentifiable && !isFixed ? requirements.first(where: \.namesIdentity) : nil
    }

    /// The spy's generics. An actor is `Sendable`, so its spy's nonisolated spies need `Sendable`
    /// values too; under a global actor, the nonisolated spy of an `Identifiable` protocol's `id`
    /// does as well. `Identifiable` asks its `ID` to be `Hashable`, which the spy keeps on the
    /// parameter a redeclared `ID`, or the one a `where` clause fixes it to, stands for.
    static func generics(
        of declaration: ProtocolDeclSyntax,
        isSendable: Bool,
        isIdentifiable: Bool,
        identityType: TypeSyntax?
    ) throws -> SpyGenerics {
        guard isIdentifiable else {
            return try SpyGenerics(of: declaration, isSendable: isSendable)
        }
        // An `id` of type `ID` that the protocol doesn't redeclare still needs a parameter, or
        // Swift would settle `ID` as the `ObjectIdentifier` it gives a class.
        let namesIdentity = identityType?.unqualifiedNames.contains(identityName) == true
        let generics = try SpyGenerics(
            of: declaration,
            isSendable: isSendable,
            sendableParameters: sendableIdentityTypes(of: declaration, identityType),
            hashableParameters: [identityName],
            inheritedNames: [identityName],
            implicitParameters: namesIdentity ? [identityName] : []
        )
        guard isSendable || declaration.attributes.hasGlobalActor, let identityType else {
            return generics
        }
        let parameters = Set(generics.parameters.map(\.name))
        let aliases = Dictionary(uniqueKeysWithValues: generics.aliases.map { alias in (alias.name, alias.type) })
        return generics.requiring(
            sendableMembers(of: identityType, among: parameters, through: aliases).map { member in
                member + ": " + GeneratedName.sendable
            }
        )
    }

    /// The type of the instance property named `id` that `declaration` declares; `nil` when it
    /// declares none.
    static func identityType(in declaration: ProtocolDeclSyntax) -> TypeSyntax? {
        let properties = declaration.memberBlock.members.compactMap { member in
            member.decl.as(VariableDeclSyntax.self)
        }
        let instanceProperties = properties.filter { property in
            !property.modifiers.contains { modifier in modifier.name.text == "static" }
        }
        let bindings = instanceProperties.flatMap(\.bindings)
        let identity = bindings.first { binding in
            binding.pattern.as(IdentifierPatternSyntax.self)?.identifier.text == "id"
        }
        return identity?.typeAnnotation?.type
    }

    /// The associated types of a global actor `declaration`, and the `ID` of `Identifiable`, that
    /// its `id`'s type, `identityType`, names, which its spy keeps `Sendable` for the `nonisolated`
    /// spy of `id`, and only those.
    /// Empty with no global actor, where that spy keeps its isolation, or with no `id`.
    static func sendableIdentityTypes(
        of declaration: ProtocolDeclSyntax,
        _ identityType: TypeSyntax?
    ) -> Set<String> {
        guard declaration.attributes.hasGlobalActor, let identityType else {
            return []
        }
        let associated = declaration.memberBlock.members.compactMap { member in
            member.decl.as(AssociatedTypeDeclSyntax.self)?.name.text
        }
        let named = identityType.unqualifiedNames
        return Set(associated + [identityName]).intersection(named)
    }

    /// The member types in `identityType` of the generic `parameters`, such as `Model.Key` in
    /// `var id: Model.Key`, written as in the spy: a root that a `where` clause fixes to a
    /// parameter, such as `Alias` in `where Alias == Model`, is written as that parameter, as the
    /// spy writes it. The nonisolated spy of `id` needs them `Sendable`, which `Sendable` on
    /// `Model` doesn't promise.
    private static func sendableMembers(
        of identityType: TypeSyntax,
        among parameters: Set<String>,
        through aliases: [String: String]
    ) -> [String] {
        let members = identityType.tokens(viewMode: .sourceAccurate).compactMap { token in
            token.parent?.as(MemberTypeSyntax.self)
        }
        let outermost = members.filter { member in member.parent?.as(MemberTypeSyntax.self) == nil }
        // A member path such as `Model.Key.Raw` starts at the name it is written from.
        return outermost.compactMap { member in
            let root = member.firstToken(viewMode: .sourceAccurate)?.text ?? ""
            let parameter = aliases[root] ?? root
            return parameters.contains(parameter) ? parameter + member.trimmedDescription.dropFirst(root.count) : nil
        }
    }

    /// Refuses an `Identifiable` protocol with no `id` and no parent spy that names its own `ID`,
    /// the associated type of `Identifiable`: in an associated type of that name, or in a `where`
    /// clause, on the protocol or on an associated type. Its spy's `id` would be the
    /// `ObjectIdentifier` Swift gives a class, which such a constraint can rule out.
    static func refuseIdentityConstraint(in declaration: ProtocolDeclSyntax) throws {
        // An associated type's default isn't a constraint, so only its inheritance and `where`
        // clauses count. Redeclaring `ID` itself, even bare or with a default, makes it the spy's
        // generic parameter, which an `ObjectIdentifier` can't be.
        let associatedTypes = declaration.memberBlock.members.compactMap { member in
            member.decl.as(AssociatedTypeDeclSyntax.self)
        }
        let constrainedType = associatedTypes.first { associated in
            if associated.name.text == "ID" {
                return true
            }
            let clauses = [
                associated.inheritanceClause.map(Syntax.init),
                associated.genericWhereClause.map(Syntax.init),
            ]
            .compactMap { clause in clause }
            return clauses.contains { clause in clause.unqualifiedNames.contains("ID") }
        }
        let protocolConstraint = declaration.genericWhereClause.flatMap { clause in
            clause.unqualifiedNames.contains("ID") ? Syntax(clause) : nil
        }
        guard let constraint = protocolConstraint ?? constrainedType.map(Syntax.init) else {
            return
        }
        let name = declaration.name.text
        throw UnderstudyError(
            "'\(name)' constrains the 'ID' of 'Identifiable' but declares no 'id', so its spy's 'id' would "
                + "be its ObjectIdentifier; declare 'var id: ID { get }' in '\(name)'",
            at: constraint
        )
    }
}
