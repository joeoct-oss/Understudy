//
//  SampleAttributeName.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// How the sample macros recognise their own attributes in a source: by name, written alone or
/// with the module's name, with or without backticks.
enum SampleAttributeName {
    /// Whether `attribute` is the sample attribute named `name`, such as `SampleInit`, written as
    /// `@SampleInit`, `` @`SampleInit` `` or `@UnderstudySamples.SampleInit`.
    static func matches(_ attribute: AttributeSyntax, _ name: String) -> Bool {
        let written = attribute.attributeName.trimmedDescription.filter { character in character != "`" }
        return written == name || written == "UnderstudySamples." + name
    }

    /// The first attribute in `attributes` that is the sample attribute named `name`, if any.
    static func first(named name: String, in attributes: AttributeListSyntax) -> AttributeSyntax? {
        attributes
            .compactMap { element in element.as(AttributeSyntax.self) }
            .first { attribute in matches(attribute, name) }
    }
}
