### Fixed

- The spy of a global-actor protocol that inherits `Hashable`, such as `@MainActor protocol Ribbon: Hashable`, now builds in a project with the upcoming feature `InferIsolatedConformances` on, which Xcode's *Approachable Concurrency* setting includes. It failed in Swift 6 mode with "conformance of 'RibbonSpy' to protocol 'Ribbon' crosses into main actor-isolated code", and gave a warning in Swift 5 mode. From Swift 6.2 the spy names `nonisolated Swift.Hashable` itself, so it can be compared and hashed on any actor, as it already could with the feature off.
