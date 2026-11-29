---
id: swift-tests
paths:
  - "Tests/**/*.swift"
---

# Tests

Report each broken rule in this block as an inline should-fix finding (major severity), never as a nitpick. Swift Testing only (import Testing, no XCTest). Each test pins one promise the package makes to its user, is named after it and reaches the code only the way that user does: the public API, or the compiler by using a macro in source. Every @Test has a display name that states its promise as a plain sentence in sentence case with no full stop, such as @Test("A spy keeps every input in order"), with arguments after it; flag a name that says what the test does instead of what is true, or that promises more or less than its checks show. Flag a test that checks private state or internal order, counts or timing; that sleeps to wait for an event instead of awaiting it or using confirmation; that repeats another test's promise (merge them); or that @testable imports a module. Macro tests: the macro test targets expand source in process and check what a person sees, which is allowed and wanted: the diagnostics (message, line, column, fix-its and the code a fix-it gives), and the parts of an expansion the compiler can't show in a running test (a stop message, the generated initializer's parameters, the access level, the #if DEBUG wrapper, a member that must not exist). Flag a check on anything else in the expanded text, and never suggest assertMacroExpansion, expandedSource or comparing a whole expansion to expected text: the package tests macros by behaviour on purpose, and how a generated double behaves is tested where the compiler builds it. Flag a force-unwrap where try #require belongs, and Swift Testing API newer than Swift 6.0 not behind #if compiler(>=6.x): exit tests, attachments, a range expectedCount in confirmation, the error returned by #expect(throws:), issue severity and Test.cancel. Do not flag: a test that checks a spy's calls, call count or call order (that is the spy's public promise); @unchecked Sendable on a lock-protected spy; @MainActor on a test; .serialized on a suite that shares state; withKnownIssue that gives a reason; source fixtures in string literals written the way a user writes a double, such as `{ @Spied get {} }`.

Also flag, from Swift Testing's documentation:

- A loop over independent inputs inside one test where `@Test(arguments:)` would run each input
  as its own case. Not a loop whose iterations build one sequence the test checks together.
- `#expect` on a `Bool` computed earlier instead of on the expression, so a failure can't print the
  values.
- Mutable state shared between tests without `.serialized` and a comment saying why.
- `fatalError` or `preconditionFailure` in a test helper, where `Issue.record` reports and lets
  the run go on.

Not flagged: a missing conformance-reason comment or mixed `///` comments in a test file; those
rules apply to `Sources/` only.
