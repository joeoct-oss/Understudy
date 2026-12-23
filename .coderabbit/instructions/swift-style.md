---
id: swift-style
paths:
  - "**/*.swift"
---

# Swift code style

The shared Swift style rules come from the organization's code guidelines. Report each broken
rule as an inline should-fix finding (major severity) that names the rule, never as a nitpick.
CI's fast checks run swift-format and SwiftLint (`scripts/lint.sh`): skip a rule tagged for one
of them, and never ask for what they reject or rewrite. Apply a rule only to the lines the pull
request adds or changes.

Understudy's own rules:

- The file header is the "New source files carry the author header" pre-merge check's, so don't
  repeat it inline.
- The comment rules apply to `Sources/` outside the DocC catalog. They don't apply to tests or to
  the DocC tutorial and guide example files (`Sources/Understudy/Understudy.docc/Resources/` and
  the `Guides/` folder of each test target), which follow the naming and layout rules, since readers copy
  them.
