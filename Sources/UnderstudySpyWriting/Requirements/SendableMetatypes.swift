//
//  SendableMetatypes.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension SyntaxProtocol {
    /// Whether it names a metatype that may not be `Sendable`, which Swift 6.2 and later don't
    /// let from one actor to another: any but that of a type written with `Sendable` or `Error`,
    /// such as `(any Decodable & Sendable).Type`, or of one of `generics` declared with one. A
    /// macro can't see what `Note.Type` names, which may be a protocol.
    func namesUnsendableMetatype(generics: GenericParameterClauseSyntax?) -> Bool {
        if let metatype = self.as(MetatypeTypeSyntax.self) {
            let base = FunctionRequirement.withoutParentheses(metatype.baseType)
            let constraint = generics?.parameters.first { parameter in
                parameter.name.text == base.trimmedDescription
            }?.inheritedType
            return !(constraint ?? base).namesSendable
        }
        return children(viewMode: .sourceAccurate).contains { child in
            child.namesUnsendableMetatype(generics: generics)
        }
    }
}

extension TypeSyntax {
    /// Whether it is, or is composed with, a protocol whose types are always `Sendable`.
    fileprivate var namesSendable: Bool {
        let sendables: Set = ["Sendable", "Swift . Sendable", "Error", "Swift . Error"]
        let type = FunctionRequirement.withoutParentheses(self)
        if let opaque = type.as(SomeOrAnyTypeSyntax.self) {
            return opaque.constraint.namesSendable
        }
        if let composition = type.as(CompositionTypeSyntax.self) {
            return composition.elements.contains { element in element.type.namesSendable }
        }
        return sendables.contains(FunctionRequirement.spelling(of: type))
    }
}
