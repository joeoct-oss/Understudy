//
//  SampleDefaultMark.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// A `@SampleDefault(value)` mark on a stored property of a type whose `sample(...)` calls an
/// `init` the type declares, which the mark gives to the parameter of the property's name.
struct SampleDefaultMark {
    /// The `@SampleDefault` attribute, where an error about the mark is shown.
    let attribute: AttributeSyntax
    /// The name of the property the mark is on.
    let propertyName: String
    /// The property's type as written, or `nil` when it has none written.
    let propertyType: String?
    /// The value the mark gives, as written.
    let value: String
    /// Whether the chosen `init` must have a parameter for the mark: `false` for a lazy property,
    /// which an `init` may set but the memberwise initializer leaves out, so an unmatched mark on
    /// it is left alone, as without an `init`.
    let needsParameter: Bool

    /// The value of the `@SampleDefault` mark among a property's attributes, if it has one.
    static func value(in attributes: AttributeListSyntax) -> String? {
        let attribute = SampleAttributeName.first(named: "SampleDefault", in: attributes)
        return attribute?.arguments?.as(LabeledExprListSyntax.self)?.first?.expression.trimmedDescription
    }

    /// The marks on the properties of a member list that an `init` can set, in the order they are
    /// written, one for each name a marked declaration binds. A mark on a property no `init` can
    /// set, which the memberwise initializer leaves out too, is left out: a static or computed
    /// one, and a `let` that has its value. A stored `var` can be set by an `init` even with an
    /// initial value, so its mark is kept, and is an error when the chosen `init` has no parameter
    /// for it, as for any other stored property. A lazy one's mark is kept too, and used when a
    /// parameter matches it, but never an error.
    ///
    /// - Throws: `SampleError` at a mark inside an `#if`, at any depth: `sample(...)` is written
    ///   once for every build, so it can't follow a clause that may not be the active one.
    static func marks(in members: MemberBlockItemListSyntax) throws -> [SampleDefaultMark] {
        try requireNoMarkInsideCondition(in: members, isInsideCondition: false)
        return
            members
            .compactMap { member in member.decl.as(VariableDeclSyntax.self) }
            .filter { variable in
                !variable.modifiers.contains { modifier in ["static", "class"].contains(modifier.name.text) }
            }
            .flatMap { variable in marks(on: variable) }
    }

    /// Checks that no property inside an `#if` of a member list, at any depth, has a mark.
    ///
    /// - Throws: `SampleError` at the first such mark.
    private static func requireNoMarkInsideCondition(
        in members: MemberBlockItemListSyntax,
        isInsideCondition: Bool
    ) throws {
        for member in members {
            // Only a mark that would set a parameter is refused, as one on a static property or a
            // `let` with its value is left alone anywhere.
            if isInsideCondition, let variable = member.decl.as(VariableDeclSyntax.self),
                !variable.modifiers.contains(where: { modifier in ["static", "class"].contains(modifier.name.text) }),
                !marks(on: variable).isEmpty,
                let attribute = SampleAttributeName.first(named: "SampleDefault", in: variable.attributes)
            {
                throw SampleError(
                    "move @SampleDefault out of #if; sample(...) is written once for every build, so it "
                        + "can't follow a clause that may not be the active one",
                    at: attribute
                )
            }
            let nestedLists =
                member.decl.as(IfConfigDeclSyntax.self)?.clauses
                .compactMap { clause in clause.elements?.as(MemberBlockItemListSyntax.self) } ?? []
            for nested in nestedLists {
                try requireNoMarkInsideCondition(in: nested, isInsideCondition: true)
            }
        }
    }

    /// Checks that every mark that needs one is for a parameter of the `init` that `sample(...)`
    /// calls.
    ///
    /// - Throws: `SampleError` at the first mark that is for none of them.
    static func requireUsed(_ marks: [SampleDefaultMark], by parameters: [FunctionParameterSyntax]) throws {
        let unused = marks.first { mark in
            mark.needsParameter && mark.parameterIndex(in: parameters) == nil
        }
        guard let unused else {
            return
        }
        throw SampleError(
            "'\(unused.propertyName)' isn't set by the init sample(...) calls, so this default has "
                + "nowhere to go; give that init a '\(unused.propertyName)' parameter of the same "
                + "type, or remove the mark",
            at: unused.attribute
        )
    }

    /// The marks a property declaration gives: none without `@SampleDefault`, else one for each
    /// name it binds.
    private static func marks(on variable: VariableDeclSyntax) -> [SampleDefaultMark] {
        guard let attribute = SampleAttributeName.first(named: "SampleDefault", in: variable.attributes),
            let value = value(in: variable.attributes)
        else {
            return []
        }
        let isLet = variable.bindingSpecifier.tokenKind == .keyword(.let)
        let isLazy = variable.modifiers.contains { modifier in modifier.name.text == "lazy" }
        let setBindings = variable.bindings.filter { binding in
            SampleParameter.isStored(binding) && !(isLet && binding.initializer != nil)
        }
        return setBindings.compactMap { binding in
            binding.pattern.as(IdentifierPatternSyntax.self).map { pattern in
                SampleDefaultMark(
                    attribute: attribute,
                    propertyName: pattern.identifier.text,
                    propertyType: binding.typeAnnotation?.type.trimmedDescription,
                    value: value,
                    needsParameter: !isLazy
                )
            }
        }
    }

    /// The place of the one `init` parameter the mark sets, or `nil` when none fits: of the
    /// parameters whose type is written as the property's is, the first one the `init` reads by the
    /// property's name, or else the first one labeled with it. So a mark sets one parameter only,
    /// even when the property's name is one parameter's label and another's inner name.
    func parameterIndex(in parameters: [FunctionParameterSyntax]) -> Int? {
        let sameType = parameters.map { parameter in
            propertyType.map { type in type == parameter.type.trimmedDescription } ?? true
        }
        let readByName = parameters.indices.first { index in
            let parameter = parameters[index]
            // `count _: Int` reads nothing, so it can only be found by its label, below.
            let readsNothing = parameter.secondName?.tokenKind == .wildcard
            let innerName = parameter.secondName ?? parameter.firstName
            return !readsNothing && innerName.text == propertyName && sameType[index]
        }
        return readByName
            ?? parameters.indices.first { index in
                parameters[index].firstName.text == propertyName && sameType[index]
            }
    }
}
