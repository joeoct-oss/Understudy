//
//  WrittenMember.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax
import SwiftSyntaxBuilder

/// One member of a double, as text. A spy class written next to a protocol joins the text of its
/// members and is parsed once, whole; a class the macro adds members to takes each one parsed.
struct WrittenMember {
    /// The documentation comment, with the line break after it; empty when there is none. Only a
    /// class the test target wrote keeps it, for whoever reads its members.
    let comment: String
    /// The member without its comment.
    let code: String

    /// The member parsed, for a class the macro adds members to.
    var declaration: DeclSyntax {
        "\(raw: comment + code)"
    }

    /// A member written as `code`, after the lines of `comment`, each of which starts with `///`.
    init(_ code: String, comment: String = "") {
        self.comment = comment.isEmpty ? "" : comment + "\n"
        self.code = code
    }
}
