---
id: swift-macros
paths:
  - "Sources/*Macros/**/*.swift"
---

# Macro implementation

The shared Swift macro rules come from the organization's code guidelines. Report each broken rule
as an inline should-fix finding (major severity), never as a nitpick.

Understudy's own rules:

- Flag `fatalError`, `preconditionFailure`, `try!`, `as!` or force unwraps on the user's syntax;
  emit a `Diagnostic` instead.
- Flag generated code that names types without qualification where user code could shadow them:
  write `Swift.Int` and `Understudy.Spy`, not `Int` or `Spy`.
- Flag an attached macro whose `names:` list misses a member it generates, and generated code a
  person wouldn't write by hand: the code a macro writes reads like a double written by hand.
- Flag swift-syntax APIs newer than the lowest swift-syntax `Package.swift` allows that are not
  behind `#if canImport(SwiftSyntaxNNN)`.
- A change in what a public macro generates is a public API change.
- Where a change's test goes: a newly accepted spy shape goes in
  `Tests/UnderstudyMacrosTests/Fixtures/` and is used in source by a test in
  `Tests/UnderstudyTests/`; a new `@Sample` shape is pinned in `SampleExpansionTests` and
  `SampleTests.swift`. No test is needed when the description says why, such as a refactor that
  keeps `scripts/compare-expansions.sh` output the same.
- Braces and spacing inside the code strings a macro emits follow what the expansion needs, not
  the source style.
