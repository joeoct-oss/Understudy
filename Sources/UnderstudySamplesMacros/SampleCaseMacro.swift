//
//  SampleCaseMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// `@SampleCase`: a mark `@Sample` reads on the enum case its `sample()` returns. It writes nothing
/// itself, and only checks that it marks an enum case of an enum with `@Sample`, so a mark that
/// would be ignored is an error instead.
public struct SampleCaseMacro: PeerMacro {
    /// Nothing: `@Sample` reads the mark. A mark on something that isn't an enum case, or on a case
    /// of an enum without `@Sample`, is an error at the mark.
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        if !declaration.is(EnumCaseDeclSyntax.self) {
            diagnose("attach it to an enum case, the one the enum's sample() returns", at: node, in: context)
        } else if let type = context.lexicalContext.first?.as(EnumDeclSyntax.self), !hasSample(type) {
            diagnose("add @Sample to the enum, because only @Sample reads this mark", at: node, in: context)
        }
        return []
    }

    /// Shows an error in the `@SampleCase:` voice at the mark.
    private static func diagnose(
        _ message: String,
        at node: AttributeSyntax,
        in context: some MacroExpansionContext
    ) {
        context.diagnose(Diagnostic(node: node, message: SampleError(message, from: "SampleCase")))
    }

    /// Whether an enum carries `@Sample`, written alone or with its module's name, with or without
    /// backticks.
    private static func hasSample(_ type: EnumDeclSyntax) -> Bool {
        type.attributes.contains { element in
            let name = element.as(AttributeSyntax.self)?.attributeName.trimmedDescription.filter { character in
                character != "`"
            }
            return name == "Sample" || name == "UnderstudySamples.Sample"
        }
    }
}
