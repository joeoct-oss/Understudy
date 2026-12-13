//
//  SampleInitMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftDiagnostics
import SwiftSyntax
import SwiftSyntaxMacros

/// `@SampleInit`: a mark `@Sample` reads on the `init` its `sample(...)` calls, when the type
/// declares more than one. It writes nothing itself, and only checks that it marks an `init` that
/// `@Sample` reads, so a mark that would be ignored is an error instead.
public struct SampleInitMacro: PeerMacro {
    /// Nothing: `@Sample` reads the mark. A mark on something that isn't an `init`, on an `init`
    /// in an extension or an enum, or in a type without `@Sample`, is an error at the mark.
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        if let message = refusal(of: declaration, in: context.lexicalContext.first) {
            context.diagnose(Diagnostic(node: node, message: SampleError(message, from: "SampleInit")))
        }
        return []
    }

    /// Why the mark can't stand on `declaration`, written in `container`, or `nil` when it can.
    private static func refusal(of declaration: some DeclSyntaxProtocol, in container: Syntax?) -> String? {
        if !declaration.is(InitializerDeclSyntax.self) {
            return "attach it to an init, the one the type's sample(...) calls"
        }
        if container?.is(ExtensionDeclSyntax.self) == true {
            return "move the init into the type's body, because @Sample reads only the body"
        }
        if container?.is(EnumDeclSyntax.self) == true {
            return "an enum's sample() returns a case, not an init; mark the case with @SampleCase instead"
        }
        let attributes = container?.asProtocol((any WithAttributesSyntax).self)?.attributes
        if let attributes, SampleAttributeName.first(named: "Sample", in: attributes) == nil {
            return "add @Sample to the type, because only @Sample reads this mark"
        }
        return nil
    }
}
