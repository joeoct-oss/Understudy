//
//  AsyncAnswerTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// An answer scripted with an async closure, which the spy of an async requirement awaits.
@Suite("Answers that await")
struct AsyncAnswerTests {
    // The error the tests script.
    //
    // Conformances:
    // - `Error`, so a spy can throw it.
    // - `Equatable`, so a test can check which error came out.
    private enum LibraryError: Error, Equatable {
        case closed
    }

    // Titles kept on an actor, so an answer has to await them.
    private actor Library {
        // `var` because `close()` empties it.
        private var titles: [Int: String]

        init() {
            titles = [1: "Dune", 2: "Emma"]
        }

        func title(at shelf: Int) -> String {
            titles[shelf] ?? "nothing"
        }

        func openTitle(at shelf: Int) throws -> String {
            guard let title = titles[shelf] else {
                throw LibraryError.closed
            }
            return title
        }

        func close() {
            titles = [:]
        }
    }

    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let library: Library
    let catalog: CatalogueSpy

    init() {
        library = Library()
        catalog = CatalogueSpy()
    }

    @Test("An async answer is awaited for each call, and each call is recorded")
    func asyncAnswerIsAwaited() async throws {
        catalog.titleSpy.willAnswer { [library] shelf in
            await library.title(at: shelf)
        }
        catalog.openTitleSpy.willAnswer { [library] shelf in
            try await library.openTitle(at: shelf)
        }

        let titles = [await catalog.title(at: 1), await catalog.title(at: 2)]
        let opened = try await catalog.openTitle(at: 2)

        let expectedTitles = ["Dune", "Emma"]
        let expectedShelves = [1, 2]
        #expect(titles == expectedTitles)
        #expect(opened == "Emma")
        #expect(catalog.titleSpy.calls == expectedShelves)
        #expect(catalog.openTitleSpy.lastCall == 2)
    }

    @Test("An error an async answer throws reaches the caller")
    func asyncAnswerCanThrow() async {
        await library.close()
        catalog.openTitleSpy.willAnswer { [library] shelf in
            try await library.openTitle(at: shelf)
        }

        await #expect(throws: LibraryError.closed) {
            try await catalog.openTitle(at: 1)
        }
        #expect(catalog.openTitleSpy.callCount == 1)
    }

    @Test("A spy can start with an async answer")
    func spyCanStartWithAnAsyncAnswer() async throws {
        let titleSpy = Spy<Int, String>(answering: { [library] shelf in
            await library.title(at: shelf)
        })
        let openTitleSpy = ThrowingSpy<Int, String>(answering: { [library] shelf in
            try await library.openTitle(at: shelf)
        })

        let title = await titleSpy.respond(to: 1)
        let opened = try await openTitleSpy.respond(to: 2)

        #expect(title == "Dune")
        #expect(opened == "Emma")
    }

    @Test("An answer by argument and a queued answer come before an async one")
    func otherAnswersComeBeforeAnAsyncOne() async {
        catalog.titleSpy.willAnswer { [library] shelf in
            await library.title(at: shelf)
        }
        catalog.titleSpy.willReturn("by argument", for: 2)
        catalog.titleSpy.willReturnNext("queued")

        let titles = [await catalog.title(at: 2), await catalog.title(at: 1), await catalog.title(at: 1)]

        let expected = ["by argument", "queued", "Dune"]
        #expect(titles == expected)
    }

    @Test("Reset keeps an async answer")
    func resetKeepsAnAsyncAnswer() async {
        catalog.titleSpy.willAnswer { [library] shelf in
            await library.title(at: shelf)
        }

        catalog.titleSpy.reset()

        #expect(await catalog.title(at: 1) == "Dune")
    }

    @Test("A later answer replaces an async one")
    func laterAnswerReplacesAnAsyncOne() async {
        catalog.titleSpy.willAnswer { [library] shelf in
            await library.title(at: shelf)
        }

        catalog.titleSpy.willReturn("scripted")

        #expect(await catalog.title(at: 1) == "scripted")
    }

    @Test("A held call starts its async answer once the test resumes it with that answer")
    func heldCallStartsItsAsyncAnswerWhenResumed() async {
        let asked = Spy<Int, Void>()
        catalog.titleSpy.willAnswer { [library] shelf in
            asked(shelf)
            return await library.title(at: shelf)
        }
        let held = catalog.titleSpy.holdNextCall()

        async let title = catalog.title(at: 1)
        // Checked with no throw: a test that ended here would leave the call held.
        #expect(await held.arrived(within: callWindow) == 1)
        let askedWhileHeld = asked.wasCalled
        held.resumeWithScriptedAnswer()

        #expect(await title == "Dune")
        #expect(!askedWhileHeld)
        #expect(asked.callCount == 1)
    }

    @Test("A held call resumed with another answer never runs its async one")
    func heldCallResumedWithAnotherAnswerSkipsItsAsyncOne() async throws {
        let asked = Spy<Int, Void>()
        catalog.openTitleSpy.willAnswer { [library] shelf in
            asked(shelf)
            return try await library.openTitle(at: shelf)
        }
        let returning = catalog.openTitleSpy.holdNextCall()
        let throwing = catalog.openTitleSpy.holdNextCall()
        returning.resume(returning: "held")
        throwing.resume(throwing: LibraryError.closed)

        let title = try await catalog.openTitle(at: 1)
        await #expect(throws: LibraryError.closed) {
            try await catalog.openTitle(at: 2)
        }

        #expect(title == "held")
        #expect(!asked.wasCalled)
    }

    @Test("An async answer leaves an inout argument as it was passed")
    func asyncAnswerLeavesAnInoutArgument() async {
        catalog.renameSpy.willAnswer { [library] _ in
            await library.title(at: 2)
        }
        // `var` because `rename` takes it `inout`.
        var title = "Dune"

        let answer = await catalog.rename(&title)

        #expect(answer == "Emma")
        #expect(title == "Dune")
    }

    @MainActor
    @Test("An async answer runs for a caller on the main actor")
    func asyncAnswerRunsForAMainActorCaller() async {
        catalog.titleSpy.willAnswer { [library] shelf in
            await library.title(at: shelf)
        }

        let title = await catalog.title(at: 1)

        #expect(title == "Dune")
    }
}

// What the tests stand in for: a list of titles read across an actor.
//
// Conformances:
// - `Sendable`, so a test can call its spy from another task.
@GenerateSpies
protocol Catalogue: Sendable {
    func title(at shelf: Int) async -> String
    func openTitle(at shelf: Int) async throws -> String
    func rename(_ title: inout String) async -> String
}
