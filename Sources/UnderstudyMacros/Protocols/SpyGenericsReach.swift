//
//  SpyGenericsReach.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// How a requirement on one associated type, such as `Sendable` or `Hashable`, reaches the
/// parameters the spy keeps for the associated types a `where` clause fixes it to.
extension SpyGenerics {
    /// `names` and every associated type, among `associated`, that a `typealias` in `fixed`
    /// stands for, so a name that a clause fixes to another associated type passes its
    /// `Sendable` on to the parameter the spy keeps for it.
    static func reached(
        from names: Set<String>,
        through fixed: [String: TypeSyntax],
        among associated: Set<String>
    ) -> Set<String> {
        // `var` because each pass adds the associated types the names found so far stand for.
        var reached = names
        // `var` because each pass looks only at the names the one before added.
        var pending = names
        while !pending.isEmpty {
            let named = pending.compactMap { name in fixed[name] }.flatMap(\.unqualifiedNames)
            pending = associated.intersection(named).subtracting(reached)
            reached.formUnion(pending)
        }
        return reached
    }

    /// `names` and every name that a `typealias` in `fixed` stands for when it is just another
    /// name, such as `Item` for `ID == Item`, so a requirement on the alias, such as `Hashable`
    /// on `ID`, reaches the parameter the spy keeps for it. A type built from other names, such
    /// as `[Item]`, asks nothing of them, so it is left out.
    static func aliased(from names: Set<String>, through fixed: [String: TypeSyntax]) -> Set<String> {
        // `var` because each pass adds the name the one before stands for.
        var aliased = names
        // `var` because each pass follows only the names the one before added.
        var pending = names
        while !pending.isEmpty {
            let named = pending.compactMap { name in
                fixed[name]?.as(IdentifierTypeSyntax.self).flatMap { type in
                    type.genericArgumentClause == nil ? type.name.text : nil
                }
            }
            pending = Set(named).subtracting(aliased)
            aliased.formUnion(pending)
        }
        return aliased
    }
}
