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

    /// The value of the `@SampleDefault` mark among a property's attributes, if it has one.
    static func value(in attributes: AttributeListSyntax) -> String? {
        let attribute = SampleAttributeName.first(named: "SampleDefault", in: attributes)
        return attribute?.arguments?.as(LabeledExprListSyntax.self)?.first?.expression.trimmedDescription
    }

    /// The marks on the stored properties of a member list, in the order they are written, one
    /// for each name a marked declaration binds.
    static func marks(in members: MemberBlockItemListSyntax) -> [SampleDefaultMark] {
        members
            .compactMap { member in member.decl.as(VariableDeclSyntax.self) }
            .flatMap { variable in marks(on: variable) }
    }

    /// The marks a property declaration gives: none without `@SampleDefault`, else one for each
    /// name it binds.
    private static func marks(on variable: VariableDeclSyntax) -> [SampleDefaultMark] {
        guard let attribute = SampleAttributeName.first(named: "SampleDefault", in: variable.attributes),
            let value = value(in: variable.attributes)
        else {
            return []
        }
        return variable.bindings.compactMap { binding in
            binding.pattern.as(IdentifierPatternSyntax.self).map { pattern in
                SampleDefaultMark(
                    attribute: attribute,
                    propertyName: pattern.identifier.text,
                    propertyType: binding.typeAnnotation?.type.trimmedDescription,
                    value: value
                )
            }
        }
    }

    /// Whether the mark is for an `init` parameter: one named like the property, by its label or
    /// by the name the `init` reads it with, whose type is written as the property's is.
    func isFor(_ parameter: FunctionParameterSyntax) -> Bool {
        let names = [parameter.firstName.text, parameter.secondName?.text]
        let sameType = propertyType.map { type in type == parameter.type.trimmedDescription } ?? true
        return names.contains(propertyName) && sameType
    }
}
