---
id: swift-sources
paths:
  - "Sources/**/*.swift"
---

# Package sources

The shared Swift software and clean code rules come from the organization's code guidelines.
Report each broken rule as an inline should-fix finding (major severity), never as a nitpick.

Understudy's own rules:

- Code builds with Swift 6.0 through the newest release, on iOS 13, macOS 10.15 and Linux. Flag
  Swift 6.1+ syntax or library API (6.2's `@concurrent` and `nonisolated(nonsending)`,
  `InlineArray`, `Span`) not behind `#if compiler(>=6.x)`.
- Flag `@MainActor` or another global actor on a spy or on the code a macro generates: a generated
  member's isolation follows the requirement it implements.
- Flag `@objc`, `#selector`, KVO, `NSClassFromString` or other Objective-C runtime APIs (Linux has
  none), and `URLSession` without importing `FoundationNetworking` under
  `#if canImport(FoundationNetworking)`.
- A failed check in a spy reports through `Issue.record` with the call and the source location,
  never a silent `return`.
- No existential or quadratic work in a path that runs per recorded call.
- Flag a breaking change to public API (removed, renamed, relabelled or retyped declaration,
  changed generic constraints, dropped `Sendable`, changed default argument, new protocol
  requirement without a default, new public enum case, changed isolation of a public async
  function) that `CHANGELOG.md` does not record as breaking.
- Not flagged: a lock taken by hand instead of `NSLock.withLock` (that needs iOS 17), and a plain
  `import Foundation`.
