---
id: swift-sources
paths:
  - "Sources/**/*.swift"
---

# Package sources

The shared Swift software rules come from the organization's code guidelines. Their Clean code
part is CodeRabbit's: report each broken Clean code rule as an inline should-fix finding (major
severity), never as a nitpick. The rest of `swift-software.md`, Swift 6 concurrency included, is
Gitar's, so don't repeat it. A breaking change to public API is the "Breaking change recorded"
pre-merge check's.

The Swift 6.0 floor and the Linux build are the compiler's: the lowest-versions Linux job builds
every pull request that changes `Sources/`, so Swift 6.1+ API without `#if compiler(>=6.x)`,
`@objc`, `#selector`, KVO and `URLSession` without `FoundationNetworking` fail there. Gitar's
Swift 6 concurrency check covers Apple-only code. Don't repeat either.

Not flagged: a plain `import Foundation`.
