//
//  FreshSpies.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Runs a test with fresh static spies: the type of ``StaticSpies/withFreshSpies``.
///
/// It runs the test's body on the actor the test is on, so a `@MainActor` test can hand over its
/// body, and the body can use the test's own values that aren't `Sendable`.
///
/// A double written by hand writes this name too, and gives the property a function, since Swift
/// 6.2.0, which Xcode 26.0 has, refuses a closure as this type:
///
/// ```swift
/// static let withFreshSpies: FreshSpiesRun = runWithFreshSpies
///
/// private nonisolated(nonsending) static func runWithFreshSpies(
///     _ test: nonisolated(nonsending) () async throws -> Void
/// ) async throws {
///     try await $flashesSpy.withValue(Spy(returning: 0)) {
///         try await test()
///     }
/// }
/// ```
///
/// ``GenerateSpies()`` writes this name instead of the closure type, since a project's concurrency
/// settings, such as Xcode's Approachable Concurrency, change what a closure type written in it
/// means.
public typealias FreshSpiesRun =
    nonisolated(nonsending) @Sendable (_ test: nonisolated(nonsending) () async throws -> Void) async throws -> Void

/// A double with static spies, which ``GenerateSpies()`` writes for its static requirements: they
/// live in a box held in a task local, so each test can run with a box of its own.
public protocol StaticSpies {
    /// Runs a test with a fresh box of this double's static spies, which every task the test
    /// starts sees in place of the shared one. A closure, so a test trait can keep it without
    /// keeping the double's type.
    static var withFreshSpies: FreshSpiesRun { get }
}

#if canImport(Testing)
    import Testing

    /// A test trait that runs each test with fresh static spies for the doubles it names, so
    /// parallel tests never share a static spy's calls or answers. Use it as
    /// ``Testing/Trait/freshSpies(_:)``.
    ///
    /// Conformances:
    /// - `TestTrait` and `SuiteTrait`, so it goes on a test or on a suite, where every test in the
    ///   suite gets its own spies.
    /// - `TestScoping`, which runs each test inside the fresh spies.
    /// - `Sendable`: it stores only `@Sendable` closures that set up the spies.
    public struct FreshSpies: TestTrait, SuiteTrait, TestScoping {
        /// One per double the trait names, each running a test inside fresh spies for its double.
        private let fresheners: [FreshSpiesRun]

        /// Applies to every test in a suite, each with its own spies.
        public var isRecursive: Bool {
            true
        }

        init(_ fresheners: [FreshSpiesRun]) {
            self.fresheners = fresheners
        }

        /// Runs `test` inside each of `fresheners`, one inside another.
        nonisolated(nonsending) private static func run(
            _ test: nonisolated(nonsending) () async throws -> Void,
            inside fresheners: ArraySlice<FreshSpiesRun>
        ) async throws {
            guard let first = fresheners.first else {
                return try await test()
            }
            try await first {
                try await run(test, inside: fresheners.dropFirst())
            }
        }

        /// Provides the fresh spies around each test, not around a suite as a whole.
        public func scopeProvider(for _: Test, testCase: Test.Case?) -> Self? {
            testCase == nil ? nil : self
        }

        /// Runs the test, or one case of it, inside every double's `withFreshSpies`, so each of
        /// their static spies starts fresh and goes back to the shared one when the test ends.
        public func provideScope(
            for _: Test,
            testCase _: Test.Case?,
            performing function: @Sendable () async throws -> Void
        ) async throws {
            try await Self.run(function, inside: fresheners[...])
        }
    }

    extension Trait where Self == FreshSpies {
        /// Runs each test with fresh static spies for `doubles`, so parallel tests never see each
        /// other's calls or answers: `@Test(.freshSpies(SpyClock.self))`, or on a suite.
        public static func freshSpies(_ doubles: any StaticSpies.Type...) -> Self {
            FreshSpies(doubles.map { double in double.withFreshSpies })
        }
    }
#endif
