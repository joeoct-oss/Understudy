---
id: swift-style
paths:
  - "**/*.swift"
---

# Swift code style

The shared Swift style rules come from the organization's code guidelines. Report each broken
rule as an inline should-fix finding (major severity) that names the rule, never as a nitpick.
CI's fast checks run swift-format and SwiftLint (`scripts/lint.sh`), which catch most of them;
review catches what they miss. Apply a rule only to the lines the pull request adds or changes.

Understudy's own rules:

- An added or renamed file opens with the seven-line file header in
  `.gitar/rules/file-headers.md`: `//`, the file's own name, Understudy, `//`, "Created by Yousef
  Mohamed <youseef.elserwey@gmail.com>.", "Copyright © <year> Yousef Mohamed. MIT License." and
  `//`. Source fixtures in test string literals are not files.
- The comment rules apply to `Sources/` outside the DocC catalog. They don't apply to tests or to
  the DocC tutorial and guide example files (`Sources/Understudy/Understudy.docc/Resources/` and
  `Tests/UnderstudyTests/Guides/`), which follow the naming and layout rules, since readers copy
  them.
