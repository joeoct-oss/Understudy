//
//  SameTypeGroups.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// Groups the types that the same-type requirements of a spy's `where` clause make one type, to
/// find a group that would leave a generic parameter of the spy fixed to one type, or the same
/// type as another parameter, which the compiler refuses in the Swift 6 language mode.
struct SameTypeGroups {
    /// Types one or more same-type requirements make the same, with the requirements that do.
    private struct Group<Clause> {
        /// The types, each once, by the text it is written with.
        let types: [String: TypeSyntax]
        /// The requirements that put the types in the group, in the order they are read.
        let clauses: [Clause]
    }

    /// The spy's generic parameters, by name.
    private let parameters: Set<String>
    /// The constraints of each generic parameter: the ones it inherits, and the conformance
    /// requirements on it.
    private let constraints: [String: [TypeSyntax]]

    /// The requirement in `clauses`, each with its `requirement` written for the spy, that makes
    /// a group of types fix a generic parameter of the spy, with `parameters` and their inherited
    /// `constraints`; `nil` when none does.
    static func refused<Clause>(
        in clauses: [Clause],
        requirement: (Clause) -> GenericRequirementSyntax,
        parameters: [String: [String]]
    ) -> Clause? {
        let inherited = parameters.mapValues { constraints in
            constraints.map { constraint in TypeSyntax("\(raw: constraint)") }
        }
        let conformances = clauses.compactMap { clause -> (subject: String, constraint: TypeSyntax)? in
            guard case .conformanceRequirement(let conformance) = requirement(clause).requirement else {
                return nil
            }
            return (subject: conformance.leftType.trimmedDescription, constraint: conformance.rightType)
        }
        let constraints = conformances.reduce(into: inherited) { constraints, conformance in
            constraints[conformance.subject]?.append(conformance.constraint)
        }
        let groups = Self(parameters: Set(parameters.keys), constraints: constraints)
        return groups.grouped(clauses, requirement: requirement).first(where: groups.isRefused)?.clauses.last
    }

    /// The groups the same-type requirements in `clauses` make, merging each requirement's two
    /// types with every group that has either.
    private func grouped<Clause>(
        _ clauses: [Clause],
        requirement: (Clause) -> GenericRequirementSyntax
    ) -> [Group<Clause>] {
        let none: [Group<Clause>] = []
        return clauses.reduce(into: none) { groups, clause in
            guard case .sameTypeRequirement(let sameType) = requirement(clause).requirement,
                let left = TypeSyntax(sameType.leftType), let right = TypeSyntax(sameType.rightType)
            else {
                return
            }
            let sides = [left.trimmed, right.trimmed]
            let pair = Dictionary(sides.map { side in (side.trimmedDescription, side) }) { kept, _ in kept }
            let (joined, apart) = groups.reduce(into: (joined: none, apart: none)) { split, group in
                if group.types.keys.contains(where: pair.keys.contains) {
                    split.joined.append(group)
                } else {
                    split.apart.append(group)
                }
            }
            let types = joined.map(\.types).reduce(pair) { merged, types in
                merged.merging(types) { kept, _ in kept }
            }
            let clauses = joined.flatMap(\.clauses) + CollectionOfOne(clause)
            groups = apart + CollectionOfOne(Group(types: types, clauses: clauses))
        }
    }

    /// Whether `group` fixes a generic parameter of the spy: it has two parameters, a parameter
    /// and a type that is no member of one, such as `Int`, two such types when one names a
    /// parameter, such as `[Item]` and `[Int]`, or a parameter and a member of one whose
    /// constraint has generic arguments that don't name it, such as `Base.Element` with
    /// `Base: Sequence<Int>`.
    private func isRefused<Clause>(_ group: Group<Clause>) -> Bool {
        let types = Array(group.types.values)
        let named = types.compactMap(parameterName(of:))
        let bases = types.compactMap(base(of:))
        let others = types.filter { type in parameterName(of: type) == nil && base(of: type) == nil }
        let anyOtherNamesParameter = others.contains { type in ClauseReader.names(type, anyOf: parameters) }
        return named.count > 1 || (!named.isEmpty && !others.isEmpty) || (others.count > 1 && anyOtherNamesParameter)
            || (!named.isEmpty && bases.contains { base in fixesMembers(of: base, apartFrom: named) })
    }

    /// The name of the generic parameter `type` is, when it is one written alone.
    private func parameterName(of type: TypeSyntax) -> String? {
        guard let identifier = type.as(IdentifierTypeSyntax.self), identifier.genericArgumentClause == nil,
            parameters.contains(identifier.name.text)
        else {
            return nil
        }
        return identifier.name.text
    }

    /// The name of the generic parameter `type` is a member of, through every member in between,
    /// such as `Base` for `Base.Element.Index`; `nil` when it is no member of one.
    private func base(of type: TypeSyntax) -> String? {
        guard type.is(MemberTypeSyntax.self) else {
            return nil
        }
        return sequence(first: type) { member in member.as(MemberTypeSyntax.self)?.baseType }
            .first { member in !member.is(MemberTypeSyntax.self) }
            .flatMap(parameterName(of:))
    }

    /// Whether a constraint on the generic parameter `base` has generic arguments that name none
    /// of `named`, such as `Sequence<Int>`, which may fix a member of it to another type.
    private func fixesMembers(of base: String, apartFrom named: [String]) -> Bool {
        (constraints[base] ?? []).contains { constraint in
            let hasArguments = constraint.tokens(viewMode: .sourceAccurate).contains { token in
                token.tokenKind == .leftAngle
            }
            return hasArguments && !ClauseReader.names(constraint, anyOf: Set(named))
        }
    }
}
