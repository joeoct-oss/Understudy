//
//  ModuleName.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// The name a target's module is imported by: `PRODUCT_MODULE_NAME`, which is the product's name
/// made an identifier unless a build setting says otherwise.
struct ModuleName {
    /// The name, always a Swift identifier.
    let value: String

    /// The name of `target`'s module under `settings`, or the target's own name when a setting
    /// uses one that isn't here.
    init(target: String, settings: [String: Any]) {
        let defaults = ["PRODUCT_NAME": "$(TARGET_NAME)", "PRODUCT_MODULE_NAME": "$(PRODUCT_NAME)"]
        let own = ["TARGET_NAME": target]
        let texts = settings.compactMapValues { setting in setting as? String }
        let known = defaults.merging(texts) { _, set in set }.merging(own) { _, name in name }
        value = Self.identifier(Self.expand("$(PRODUCT_MODULE_NAME)", with: known) ?? target)
    }

    /// `text` as a Swift identifier: every character one can't hold becomes `_`, as Xcode does.
    static func identifier(_ text: String) -> String {
        let characters = text.enumerated().map { offset, character in
            let fits = character == "_" || character.isLetter || (offset > 0 && character.isNumber)
            return fits ? character : "_"
        }
        return String(characters)
    }

    /// `text` with each setting it uses, such as `$(TARGET_NAME)` or `${TARGET_NAME}`, replaced by
    /// its value, or none when one is unknown, uses itself or has a modifier unknown here.
    private static func expand(_ text: String, with settings: [String: String]) -> String? {
        let pieces = text.split(separator: "$", omittingEmptySubsequences: false).map(String.init)
        let expanded = pieces.dropFirst().compactMap { piece in expandStart(of: piece, with: settings) }
        guard expanded.count == pieces.count - 1 else {
            return nil
        }
        return pieces.prefix(1).joined() + expanded.joined()
    }

    /// `piece`, what follows a `$`, with the setting that starts it, such as `(TARGET_NAME:lower)`,
    /// replaced by its value. A piece that starts with no setting keeps its `$`.
    private static func expandStart(of piece: String, with settings: [String: String]) -> String? {
        let brackets: [Character: Character] = ["(": ")", "{": "}"]
        guard let closing = piece.first.flatMap({ opening in brackets[opening] }) else {
            return "$" + piece
        }
        guard let end = piece.firstIndex(of: closing) else {
            return nil
        }
        let parts = piece[..<end].dropFirst().split(separator: ":", omittingEmptySubsequences: false).map(String.init)
        let name = parts.prefix(1).joined()
        // A setting is left out while its own value is expanded, so one that uses itself ends.
        let others = settings.filter { setting, _ in setting != name }
        let value = settings[name].flatMap { setting in expand(setting, with: others) }
        let modified = parts.dropFirst().reduce(value) { value, modifier in
            value.flatMap { text in apply(modifier, to: text) }
        }
        return modified.map { value in value + piece[end...].dropFirst() }
    }

    /// `value` as the build setting modifier `modifier` changes it, or none for one unknown here.
    private static func apply(_ modifier: String, to value: String) -> String? {
        switch modifier {
        case "c99extidentifier", "identifier":
            identifier(value)
        case "rfc1034identifier":
            // Changes only characters a module's name can't hold, which the whole name loses.
            value
        case "lower":
            value.lowercased()
        case "upper":
            value.uppercased()
        default:
            nil
        }
    }
}
