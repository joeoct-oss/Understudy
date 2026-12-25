---
id: breaking-change-recorded
name: "Breaking change recorded"
mode: error
report: coderabbit
paths:
  - "Sources/**/*.swift"
  - "Package.swift"
---

# Breaking change recorded

Fail if the PR removes or renames a public or open declaration under Sources/, changes a public signature, argument label, default argument, generic constraints or isolation, removes a public protocol conformance (Sendable included), adds a protocol requirement without a default, adds a case to a public enum, raises a platform minimum, swift-tools-version or the lowest swift-syntax in Package.swift, or changes what a public macro generates in a way user code can see, and neither a file added under changelog/ nor a line added under Unreleased in CHANGELOG.md says it is breaking. Additions alone pass.
