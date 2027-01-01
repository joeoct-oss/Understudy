//
//  SpiedMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxMacros
import UnderstudySpyWriting

/// `@Spied`, as the compiler finds it: by this module's name and this type's name. The body is
/// written by `UnderstudySpyWriting`.
public struct SpiedMacro: BodyMacro {
    /// Leaves the code as it was written, already laid out. Laying it out again took swift-syntax a
    /// share of each expansion's work, which every build of a test target waits for.
    public static var formatMode: FormatMode {
        .disabled
    }

    /// The body that calls the function's forwarder.
    public static func expansion(
        of node: AttributeSyntax,
        providingBodyFor declaration: some DeclSyntaxProtocol & WithOptionalCodeBlockSyntax,
        in context: some MacroExpansionContext
    ) throws -> [CodeBlockItemSyntax] {
        try UnderstudySpyWriting.SpiedMacro.expansion(of: node, providingBodyFor: declaration, in: context)
    }
}
