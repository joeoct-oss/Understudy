//
//  UnqualifiedNames.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension SyntaxProtocol {
    /// The names this syntax writes on their own or after `Self.`, such as `Key` in `[Key]` and
    /// `ID` in `Self.ID`. A name after another type and a dot, such as `ID` in `Item.ID` or
    /// `Model` in `Outer.Model`, is that type's member, so it is left out.
    var unqualifiedNames: [String] {
        let tokens = Array(tokens(viewMode: .sourceAccurate))
        return tokens.indices.compactMap { index in
            guard index > 0, tokens[index - 1].tokenKind == .period else {
                return tokens[index].text
            }
            let isOwn = index > 1 && tokens[index - 2].tokenKind == .keyword(.Self)
            return isOwn ? tokens[index].text : nil
        }
    }
}
