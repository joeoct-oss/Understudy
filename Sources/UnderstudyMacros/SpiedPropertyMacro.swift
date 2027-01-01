//
//  SpiedPropertyMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxMacros
import UnderstudySpyWriting

/// `@SpiedProperty`, as the compiler finds it: by this module's name and this type's name. The
/// accessors are written by `UnderstudySpyWriting`.
public struct SpiedPropertyMacro: AccessorMacro {
    /// Leaves the code as it was written, already laid out. Laying it out again took swift-syntax a
    /// share of each expansion's work, which every build of a test target waits for.
    public static var formatMode: FormatMode {
        .disabled
    }

    /// The getter and setter that call the property's forwarder.
    public static func expansion(
        of node: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        try UnderstudySpyWriting.SpiedPropertyMacro.expansion(of: node, providingAccessorsOf: declaration, in: context)
    }
}
