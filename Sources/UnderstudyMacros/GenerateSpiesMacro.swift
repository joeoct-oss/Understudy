//
//  GenerateSpiesMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxMacros
import UnderstudySpyWriting

/// `@GenerateSpies`, as the compiler finds it: by this module's name and this type's name. The
/// spies are written by `UnderstudySpyWriting`, a library other tools can share, so a protocol
/// gets the same spy from each of them.
public struct GenerateSpiesMacro: MemberMacro, PeerMacro, ExtensionMacro {
    /// The writer this macro hands each expansion to.
    private typealias Writer = UnderstudySpyWriting.GenerateSpiesMacro

    /// Leaves the code as the writer laid it out. Laying it out again took swift-syntax more than
    /// a third of the work of an expansion, which every build of a test target waits for.
    public static var formatMode: FormatMode {
        .disabled
    }

    /// The spies, the forwarders and the initializer, for a class.
    public static func expansion(
        of node: AttributeSyntax,
        providingMembersOf declaration: some DeclGroupSyntax,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try Writer.expansion(of: node, providingMembersOf: declaration, conformingTo: protocols, in: context)
    }

    /// The spy class, for a protocol.
    public static func expansion(
        of node: AttributeSyntax,
        providingPeersOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [DeclSyntax] {
        try Writer.expansion(of: node, providingPeersOf: declaration, in: context)
    }

    /// The conformance to `StaticSpies` for a class or an actor with static spies, and the
    /// forwarding extension for a protocol.
    public static func expansion(
        of node: AttributeSyntax,
        attachedTo declaration: some DeclGroupSyntax,
        providingExtensionsOf type: some TypeSyntaxProtocol,
        conformingTo protocols: [TypeSyntax],
        in context: some MacroExpansionContext
    ) throws -> [ExtensionDeclSyntax] {
        try Writer.expansion(
            of: node,
            attachedTo: declaration,
            providingExtensionsOf: type,
            conformingTo: protocols,
            in: context
        )
    }
}
