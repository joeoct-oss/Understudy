//
//  SpiedPropertyMacro.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder
import SwiftSyntaxMacros

/// `@SpiedProperty`: writes the getter and setter of a `var` declared with a type, and maybe a
/// first value, in a `@GenerateSpies` class. They go through the private forwarder
/// `@GenerateSpies` wrote for the property, to its ``PropertySpy``.
public struct SpiedPropertyMacro: AccessorMacro {
    /// The getter and setter that call the property's forwarder.
    public static func expansion(
        of _: AttributeSyntax,
        providingAccessorsOf declaration: some DeclSyntaxProtocol,
        in context: some MacroExpansionContext
    ) throws -> [AccessorDeclSyntax] {
        guard let variable = declaration.as(VariableDeclSyntax.self) else {
            throw UnderstudyError("@SpiedProperty goes on a var")
        }
        guard SpiedMacro.isInsideUnderstudyType(context) else {
            throw UnderstudyError("@SpiedProperty needs @GenerateSpies on the class or actor it is in")
        }
        // `@GenerateSpies` explains a property it can't write, at the property.
        guard let property = try? PropertyRequirement(variable, inProtocol: false) else {
            return []
        }
        if WorkingFakeArgument.enclosing(context)?.gets(property) == true {
            return property.classAccessors.map { accessor in "\(raw: accessor.indented)" }
        }
        return accessors(spy: "self." + property.forwarderName).map { accessor in "\(raw: accessor.indented)" }
    }

    /// A property's getter and setter, which go through `spy`.
    static func accessors(spy: String) -> [String] {
        [
            "get { \(spy).get() }",
            "set { \(spy).set(newValue) }",
        ]
    }
}
