---
id: swift-tests
paths:
  - "Tests/**/*.swift"
---

# Tests

The shared Swift testing rules come from the organization's code guidelines. Report each broken
rule as an inline should-fix finding (major severity), never as a nitpick. A test reaches the code
through the public API, or through the compiler by using a macro in source.

Understudy's own rules:

- Each test target has one file per feature, with shared doubles and tables under `Fixtures/`.
  Flag a new test file that mixes features.
- Macro tests: the macro test targets expand source in process and check what a person sees: the
  diagnostics (message, line, column, fix-its and the code a fix-it gives), and the parts of an
  expansion the compiler can't show in a running test (a stop message, the generated
  initializer's parameters, the access level, the `#if DEBUG` wrapper, a member that must not
  exist). Flag a check on anything else in the expanded text, and never suggest
  `assertMacroExpansion`, `expandedSource` or comparing a whole expansion to expected text: the
  package tests macros by behaviour on purpose, where the compiler builds the generated double.
- Flag Swift Testing API newer than Swift 6.2 not behind `#if compiler(>=6.x)`: issue severity and
  `Test.cancel`. Flag an exit test not behind `#if swift(>=6) && (os(macOS) || os(Linux))`: the
  tests also build in Swift 5 mode and on platforms that can't start a process.
- Not flagged: a test that checks a spy's calls, call count or call order (that is the spy's
  public promise); `@unchecked Sendable` on a lock-protected spy; source fixtures in string
  literals written the way a user writes a double, such as `{ @Spied get {} }`; a missing
  conformance-reason comment or mixed `///` comments in a test file.
