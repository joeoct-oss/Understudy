//
//  ClauseReader.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// Reads a protocol's `where` clauses for its spy: which associated types a same-type requirement
/// fixes to one type, such as `ID` in `where ID == Int`, and how the rest of the clauses read once
/// each fixed associated type is written as its type, since the spy's `where` clause can't see the
/// `typealias` the spy declares for it.
struct ClauseReader {
    /// The protocol's associated types, by name.
    private let names: Set<String>
    /// Each fixed associated type, and its type with every other fixed associated type in it
    /// written as its own type.
    let fixed: [String: TypeSyntax]

    /// Reads `requirements` for a protocol whose associated types have `names`, and gives the
    /// reader with every associated type they fix, and the requirements that fix none. A type
    /// fixed late, such as `Base` in `Item == Base.Element` before `Base == [Int]`, can let an
    /// earlier requirement fix another, so the requirements are read again until a pass fixes
    /// nothing more.
    static func read(
        _ requirements: [GenericRequirementSyntax],
        names: [String]
    ) -> (reader: Self, kept: [GenericRequirementSyntax]) {
        pass(over: requirements, with: Self(names: Set(names), fixed: [:]))
    }

    /// Whether `requirement` constrains a generic parameter of the spy, one of `parameters`: its
    /// subject names one, or either side of a same-type requirement does. One that doesn't, such
    /// as `Int: Hashable` once `ID` is fixed to `Int`, is left out, since the compiler checks it
    /// where the spy conforms to the protocol.
    static func constrains(_ requirement: GenericRequirementSyntax, anyOf parameters: Set<String>) -> Bool {
        switch requirement.requirement {
        case .sameTypeRequirement(let sameType):
            names(sameType, anyOf: parameters)
        case .conformanceRequirement(let conformance):
            names(conformance.leftType, anyOf: parameters)
        case .layoutRequirement(let layout):
            names(layout.type, anyOf: parameters)
        }
    }

    /// One reading of `requirements`, and another after it when this one fixed an associated type.
    private static func pass(
        over requirements: [GenericRequirementSyntax],
        with reader: Self
    ) -> (reader: Self, kept: [GenericRequirementSyntax]) {
        let unfixed: [GenericRequirementSyntax] = []
        let read = requirements.reduce(into: (reader: reader, kept: unfixed)) { reading, requirement in
            if let fixing = reading.reader.fixing(requirement) {
                reading.reader = fixing
            } else {
                reading.kept.append(requirement)
            }
        }
        return read.kept.count < requirements.count ? pass(over: read.kept, with: read.reader) : read
    }

    /// Whether `node` names one of `types` as a type of its own, not as a member of another, so
    /// `Base.Element` names `Base` and not `Element`.
    private static func names(_ node: some SyntaxProtocol, anyOf types: Set<String>) -> Bool {
        node.tokens(viewMode: .sourceAccurate).contains { token in
            token.parent?.is(IdentifierTypeSyntax.self) == true && types.contains(token.text)
        }
    }

    /// `node` with each associated type in `fixed` written as its type.
    private static func substituted<Node: SyntaxProtocol>(_ node: Node, fixed: [String: TypeSyntax]) -> Node {
        fixed.isEmpty ? node : FixedTypeRewriter(fixed: fixed).rewrite(node).cast(Node.self)
    }

    /// `node` with each fixed associated type in it written as its type.
    func substituted<Node: SyntaxProtocol>(_ node: Node) -> Node {
        Self.substituted(node, fixed: fixed)
    }

    /// This reader with one more associated type fixed, when `requirement` fixes one: a same-type
    /// requirement with the associated type alone on one side, and on the other a type that
    /// doesn't name it and isn't a member of another associated type, such as `Base.Element`,
    /// which a generic parameter can be the same type as. The compiler refuses a generic parameter
    /// that is the same type as any other type. `nil` when it fixes none.
    private func fixing(_ requirement: GenericRequirementSyntax) -> Self? {
        guard case .sameTypeRequirement(let sameType) = requirement.requirement,
            let left = TypeSyntax(sameType.leftType), let right = TypeSyntax(sameType.rightType)
        else {
            return nil
        }
        let written = (substituted(left), substituted(right))
        let sides = [written, (written.1, written.0)]
        for (subject, type) in sides {
            if let name = associatedName(of: subject), !Self.names(type, anyOf: Set(CollectionOfOne(name))),
                !isAssociatedMember(type)
            {
                let trimmed = type.trimmed
                let newlyFixed = [name: trimmed]
                let earlier = fixed.mapValues { earlier in Self.substituted(earlier, fixed: newlyFixed) }
                return Self(names: names, fixed: earlier.merging(newlyFixed) { kept, _ in kept })
            }
        }
        return nil
    }

    /// The name of the associated type `type` is, when it is one written alone. A fixed one is
    /// never found, since every type the reader looks at has been substituted first.
    private func associatedName(of type: TypeSyntax) -> String? {
        guard let identifier = type.as(IdentifierTypeSyntax.self), identifier.genericArgumentClause == nil,
            names.contains(identifier.name.text)
        else {
            return nil
        }
        return identifier.name.text
    }

    /// Whether `type` is a member of an associated type, such as `Base.Element`.
    private func isAssociatedMember(_ type: TypeSyntax) -> Bool {
        let root = sequence(first: type) { member in member.as(MemberTypeSyntax.self)?.baseType }
            .first { member in !member.is(MemberTypeSyntax.self) }
        return type.is(MemberTypeSyntax.self) && root.flatMap(associatedName(of:)) != nil
    }
}

/// Writes each fixed associated type as its type, in parentheses unless the type reads the same
/// with a member or `?` after it, such as `Int` or `[Element]`.
private final class FixedTypeRewriter: SyntaxRewriter {
    /// Each fixed associated type, and its type.
    private let fixed: [String: TypeSyntax]

    init(fixed: [String: TypeSyntax]) {
        self.fixed = fixed
        super.init()
    }

    override func visit(_ node: IdentifierTypeSyntax) -> TypeSyntax {
        guard node.genericArgumentClause == nil, let type = fixed[node.name.text] else {
            return super.visit(node)
        }
        let isPostfixSafe =
            type.is(IdentifierTypeSyntax.self) || type.is(MemberTypeSyntax.self) || type.is(ArrayTypeSyntax.self)
            || type.is(DictionaryTypeSyntax.self)
        let elements = [TupleTypeElementSyntax(type: type)]
        let written = isPostfixSafe ? type : TypeSyntax(TupleTypeSyntax(elements: TupleTypeElementListSyntax(elements)))
        return written.with(\.leadingTrivia, node.leadingTrivia).with(\.trailingTrivia, node.trailingTrivia)
    }
}
