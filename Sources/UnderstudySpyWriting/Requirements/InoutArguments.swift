//
//  InoutArguments.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// What the body needs to write a changed `inout` argument back to its caller.
    struct InoutArgument {
        /// The parameter's type as written, without `inout`, which a class's forwarder takes it as.
        let type: String
        /// How the changed value turns back into the type as written when the spy records a generic
        /// parameter erased, such as `[any Tag]` for `[Value]`; `nil` when it records the type as
        /// written. A class's forwarder keeps the generic parameter in it.
        let erased: Erased?

        /// Reads a parameter; `nil` when it isn't `inout`. Refuses a `some` type, which has no name
        /// to cast the changed value back to.
        init?(_ parameter: FunctionParameterSyntax, generics: [String: String], in subject: String) throws {
            guard let attributed = parameter.type.as(AttributedTypeSyntax.self),
                attributed.specifiers.contains(where: isInout)
            else {
                return nil
            }
            if attributed.tokens(viewMode: .sourceAccurate).contains(where: { token in
                token.tokenKind == .keyword(.some)
            }) {
                throw UnderstudyError(
                    "\(subject) takes an inout 'some' parameter, whose type has no name for its spy to "
                        + "write it back as; give it a generic parameter instead, such as "
                        + "<Value: Equatable>(_: inout Value)",
                    at: parameter
                )
            }
            let otherSpecifiers = attributed.specifiers.filter { specifier in !isInout(specifier) }
            type = attributed.with(\.specifiers, otherSpecifiers).trimmedDescription
            let stored = try storableType(of: parameter, in: subject)
            erased =
                FunctionRequirement.erased(stored, generics: generics, keepingClosures: false)
                ?? erasedMetatype(stored, generics: generics)
        }
    }

    /// Whether a type's specifier is `inout`.
    static func isInout(_ specifier: TypeSpecifierListSyntax.Element) -> Bool {
        specifier.trimmedDescription == "inout"
    }
}
