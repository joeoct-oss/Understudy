//
//  UnqualifiedNames.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension SyntaxProtocol {
    /// The names this syntax writes on their own or after `Self.`, such as `Key` in `[Key]` and
    /// `ID` in `Self.ID`. A name after another type and a dot, such as `ID` in `Item.ID` or
    /// `Model` in `Outer.Model`, is that type's member, so it is left out, and so is a tuple
    /// element's label, such as `ID` in `(ID: Int, value: String)`.
    var unqualifiedNames: [String] {
        let tokens = Array(tokens(viewMode: .sourceAccurate))
        return tokens.indices.compactMap { index in
            if Self.isTupleLabel(tokens[index]) {
                return nil
            }
            guard index > 0, tokens[index - 1].tokenKind == .period else {
                return tokens[index].text
            }
            let isOwn = index > 1 && tokens[index - 2].tokenKind == .keyword(.Self)
            return isOwn ? tokens[index].text : nil
        }
    }

    private static func isTupleLabel(_ token: TokenSyntax) -> Bool {
        guard let element = token.parent?.as(TupleTypeElementSyntax.self) else {
            return false
        }
        return token.id == element.firstName?.id || token.id == element.secondName?.id
    }

    /// Whether this syntax names the type `typeName` on its own or after `Self.`. A label, a
    /// parameter's name or a member's own name spelled the same isn't a type.
    func namesType(_ typeName: String) -> Bool {
        tokens(viewMode: .sourceAccurate).contains { token in
            guard token.text == typeName else {
                return false
            }
            if let member = token.parent?.as(MemberTypeSyntax.self) {
                return member.baseType.trimmedDescription == "Self"
            }
            return token.parent?.is(IdentifierTypeSyntax.self) == true
        }
    }
}
