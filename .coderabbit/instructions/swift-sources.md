---
id: swift-sources
paths:
  - "Sources/**/*.swift"
---

# Package sources

Swift 6 language mode with strict concurrency. Code must build with Swift 6.0 through the newest release, on iOS 13, macOS 10.15 and Linux. Flag: an API newer than the platform floor in Package.swift without an availability check; Swift 6.1+ syntax or library API (6.2's @concurrent and nonisolated(nonsending), InlineArray, Span) not behind #if compiler(>=6.x); @unchecked Sendable or nonisolated(unsafe) without a comment naming the lock that guards the state; @preconcurrency on a conformance or import; MainActor.assumeIsolated or unsafeBitCast used to get around an isolation error; @MainActor or another global actor on a spy or on the code a macro generates (a generated member's isolation follows the requirement it implements); a mutable global or static var; an unstructured Task where async let or a task group would do; a semaphore or other blocking wait on async work; a Task in deinit that captures self; @objc, #selector, KVO, NSClassFromString or other Objective-C runtime APIs (Linux has none); URLSession without importing FoundationNetworking under #if canImport(FoundationNetworking). Flag a breaking change to public API (removed, renamed, relabelled or retyped declaration, changed generic constraints, dropped Sendable, changed default argument, new protocol requirement without a default, new public enum case, changed isolation of a public async function) that CHANGELOG.md does not record as breaking. Raise a concurrency issue only with a realistic sequence that triggers it. Clean code, each as an inline should-fix finding (major severity), never a nitpick: a function longer than about 40 lines, or nested more than three levels deep, that reads better split into named functions; a name that doesn't say what it holds or does (abbreviations, one or two characters, `$0`, vague words such as data, info, helper, manager, util, temp or flag); the same logic written twice where one named function or type would serve both; a boolean or bare literal argument whose meaning isn't clear at the call site; dead code, commented-out code, and a number or string that needs a named constant. Raise each only when the fix is concrete; don't flag a long function whose length is one flat list (a table of cases or diagnostics). Do not flag: missing Sendable on actors or global-actor types; a sending parameter; nonisolated on a member that reads only let state; a missing @MainActor (nonisolated is the right library default); @unchecked Sendable on a type whose mutable state is behind a lock named in a comment; a lock taken by hand instead of NSLock.withLock (that needs iOS 17); a plain import Foundation.

## Software rules

A break of one of these is a defect, reported as an inline should-fix finding (major severity):

- A class is `final` unless it is meant to be subclassed, and its comment says so.
- A `switch` over an enum this package owns lists every case: no `default:`, so a new case is a
  compile error, not a silent fallthrough.
- `guard` for an early exit; `defer` right after the setup it undoes.
- No force unwrap, except a value the code itself guarantees.
- Every error is handled, thrown or shown: no `catch` that drops the error, `try?` only where
  `nil` is handled on purpose, no `try!` on an error that can happen. New errors are typed enums.
- State is checked again after every `await` before it is used.
- A stored `Task` is cancelled by an explicit stop call.
- A closure that a longer-lived object stores captures `self` weakly; a delegate is `weak` and its
  protocol is `AnyObject`.
- One owner per piece of state: other types read it through `private(set)` or a computed property.
- The most restrictive access level that compiles; stored properties are `private` unless a rule
  above needs more.
- A lock is held only for the state change, never across a callback, an `await` or code the user
  supplies.
- Performance, only with a concrete cost: `some` over `any` where the concrete type is fixed, no
  existential or quadratic work in a path that runs per recorded call, `reserveCapacity` when the
  final size is known, and no repeated copies of a large collection in a loop. The benchmarks
  decide, not taste.
