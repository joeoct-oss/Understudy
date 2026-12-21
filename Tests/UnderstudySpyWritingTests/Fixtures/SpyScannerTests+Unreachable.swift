//
//  SpyScannerTests+Unreachable.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

extension SpyScannerTests {
    /// Marked protocols the plugin can't reach, with the line and column of the error and how its
    /// reason starts.
    static let unreachable = [
        (
            "enum Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "struct Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "class Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "actor Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "extension Accounts {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "func make() {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "struct Shop {\n    init() {\n        // understudy:spy\n        protocol Store {}\n    }\n}", 4, 18,
            "is declared inside another declaration"
        ),
        (
            "var shop: Int {\n    // understudy:spy\n    protocol Store {}\n    return 1\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "let make = {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "do {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "if true {\n    // understudy:spy\n    protocol Store {}\n}", 3, 14,
            "is declared inside another declaration"
        ),
        (
            "switch 1 {\ncase 1:\n    // understudy:spy\n    protocol Store {}\ndefault:\n    break\n}", 4, 14,
            "is declared inside another declaration"
        ),
        (
            "// understudy:spy\nprivate protocol Store {}", 2, 18,
            "is private, so a spy in the test target can't see it"
        ),
        ("// understudy:spy\nfileprivate protocol Store {}", 2, 22, "is fileprivate"),
        (
            "// understudy:spy\n@_spi(Testing) public protocol Store {}", 2, 32,
            "is @_spi(Testing), which a plain import of its module can't see"
        ),
        (
            "// understudy:spy\n#if FEATURE\n@available(macOS 13, *)\n#else\n@_spi(Testing)\n#endif\n"
                + "public protocol Store {}", 7, 17,
            "is @_spi(Testing), which a plain import of its module can't see"
        ),
    ]
}
