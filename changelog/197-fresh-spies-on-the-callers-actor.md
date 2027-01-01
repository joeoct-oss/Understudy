### Changed

- **Breaking:** `withFreshSpies` runs its body on the actor the test is on. A `@MainActor` test can hand it its body, and the body can use values that aren't `Sendable`, such as a property of the test's suite, with every concurrency setting. Nothing changes for doubles the macros write. A double written by hand that spells out the closure's type for `StaticSpies.withFreshSpies` writes `FreshSpiesRun` instead, and gives it a function: Swift 6.2.0, which Xcode 26.0 has, refuses a closure as this type.
