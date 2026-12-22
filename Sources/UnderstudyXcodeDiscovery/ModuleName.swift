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

    /// `text` with each setting it uses, such as `$(TARGET_NAME)`, replaced by its value, or none
    /// when one is unknown or uses itself. A modifier, such as `:c99extidentifier`, is dropped: the
    /// whole name is made an identifier at the end.
    private static func expand(_ text: String, with settings: [String: String]) -> String? {
        let parts = text.split(separator: "$(", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        guard parts.count == 2, let before = parts.first, let after = parts.last else {
            return text
        }
        guard let end = after.firstIndex(of: ")") else {
            return nil
        }
        let name = String(after[..<end].prefix { character in character != ":" })
        // A setting is left out while its own value is expanded, so one that uses itself ends.
        let others = settings.filter { setting, _ in setting != name }
        guard
            let setting = settings[name],
            let value = expand(setting, with: others),
            let rest = expand(String(after[end...].dropFirst()), with: settings)
        else {
            return nil
        }
        return before + value + rest
    }
}
