//
//  InoutParameterTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a double of a requirement that takes an `inout` argument behaves, written by the macros in
/// both forms: next to a protocol and on a class or an actor.
@Suite("Doubles of functions with inout parameters")
struct InoutParameterTests {
    private let editor: EditorSpy
    private let spyEditor: SpyEditor

    init() {
        editor = EditorSpy()
        spyEditor = SpyEditor()
    }

    @Test("The spy records the argument as it was before the call, and the answer's change reaches the caller")
    func inoutAnswerWritesBack() {
        editor.normalizeSpy.willAnswerChanging { text in text = text.lowercased() }
        spyEditor.normalizeSpy.willAnswerChanging { text in text = text.uppercased() }

        let lowered = normalized("Hello", by: editor)
        let raised = normalized("Hello", by: spyEditor)

        let expectedCalls = ["Hello"]
        #expect(lowered == "hello")
        #expect(raised == "HELLO")
        #expect(editor.normalizeSpy.calls == expectedCalls)
        #expect(spyEditor.normalizeSpy.calls == expectedCalls)
    }

    @Test("Any other answer leaves the argument as it was passed")
    func inoutWithoutAnswerIsUnchanged() {
        // `var` because the call takes it `inout`.
        var (numbers, total) = ([1], 2)

        let first = editor.merge(&numbers, limit: 3, into: &total)
        editor.mergeSpy.willReturn(true)
        let second = editor.merge(&numbers, limit: 3, into: &total)

        let expectedNumbers = [1]
        #expect(!first)
        #expect(second)
        #expect(numbers == expectedNumbers)
        #expect(total == 2)
        #expect(normalized("Hello", by: editor) == "Hello")
    }

    @Test("Among several arguments, only the changes to the inout ones reach the caller")
    func everyInoutArgumentIsWrittenBack() {
        for (mergeSpy, double) in [(editor.mergeSpy, editor as any Editor), (spyEditor.mergeSpy, spyEditor)] {
            mergeSpy.willAnswerChanging { input in
                input.first.append(input.limit)
                input.second += 1
                input.limit = 0
                return true
            }
            // `var` because the call takes it `inout`.
            var (numbers, total) = ([1], 2)
            let merged = double.merge(&numbers, limit: 3, into: &total)

            let expectedNumbers = [1, 3]
            #expect(merged)
            #expect(numbers == expectedNumbers)
            #expect(total == 3)
            #expect(mergeSpy.lastCall?.limit == 3)
            #expect(mergeSpy.lastCall?.second == 2)
        }
    }

    @Test("An answer by argument stays in front of a queued one, and neither changes the argument")
    func otherAnswersStayInFront() {
        editor.normalizeSpy.willAnswerChanging { text in text = "changed" }
        editor.normalizeSpy.willReturn((), for: "kept")
        editor.normalizeSpy.willReturnNext(())

        #expect(normalized("kept", by: editor) == "kept")
        #expect(normalized("queued", by: editor) == "queued")
        #expect(normalized("standing", by: editor) == "changed")
    }

    @Test("willAnswerChanging drops the answers scripted before it, as willAnswer does")
    func changingAnswerReplacesEarlierOnes() {
        editor.normalizeSpy.willReturn((), for: "kept")
        editor.normalizeSpy.willReturnNext(())
        editor.normalizeSpy.willAnswerChanging { text in text = "changed" }

        #expect(normalized("kept", by: editor) == "changed")
    }

    @Test("An implicitly unwrapped optional and a closure are changed like any other value")
    func optionalAndClosureAreWrittenBack() {
        for (fillSpy, wrapSpy, double) in [
            (editor.fillSpy, editor.wrapSpy, editor as any Editor), (spyEditor.fillSpy, spyEditor.wrapSpy, spyEditor),
        ] {
            fillSpy.willAnswerChanging { name in name = "Ada" }
            wrapSpy.willAnswerChanging { action in
                let wrapped = action
                action = { wrapped() + 1 }
            }
            // `var` because the call takes it `inout`.
            var name: String! = nil
            // `var` because the call takes it `inout`.
            var action: @Sendable () -> Int = {
                1
            }

            double.fill(&name)
            double.wrap(&action)

            #expect(name == "Ada")
            #expect(action() == 2)
        }
    }

    @Test("A throwing function's answer changes the argument, and what it changed before throwing stays changed")
    func throwingAnswerKeepsItsChange() throws {
        for (parseSpy, double) in [(editor.parseSpy, editor as any Editor), (spyEditor.parseSpy, spyEditor)] {
            parseSpy.willAnswerChanging { text in
                guard let last = text.popLast(), last != "!" else {
                    throw EditError.stopped
                }
                return String(last)
            }
            // `var` because the call takes it `inout`.
            var text = "a!b"

            let last = try double.parse(&text)
            #expect(last == "b")
            #expect(text == "a!")

            #expect(throws: EditError.stopped) {
                try double.parse(&text)
            }
            #expect(text == "a")

            let expectedCalls = ["a!b", "a!"]
            #expect(parseSpy.calls == expectedCalls)
        }
    }

    @Test("A typed throws function rethrows its error as its type and writes the argument back")
    func typedThrowsWritesBack() {
        for (trimSpy, double) in [(editor.trimSpy, editor as any Editor), (spyEditor.trimSpy, spyEditor)] {
            trimSpy.willAnswerChanging { input in
                input.text = String(input.text.prefix(input.length))
                throw EditError.stopped
            }
            // `var` because the call takes it `inout`.
            var text = "abc"

            #expect(throws: EditError.stopped) {
                try double.trim(&text, to: 2)
            }
            #expect(text == "ab")
        }
    }

    @Test("An async function's answer changes the argument")
    func asyncAnswerWritesBack() async throws {
        for (fetchSpy, syncSpy, double) in [
            (editor.fetchSpy, editor.syncSpy, editor as any Editor),
            (spyEditor.fetchSpy, spyEditor.syncSpy, spyEditor),
        ] {
            fetchSpy.willAnswerChanging { text in text += " fetched" }
            syncSpy.willAnswerChanging { input in
                input.text += " synced"
                return input.page
            }
            // `var` because the call takes it `inout`.
            var text = "page"

            await double.fetch(&text)
            let page = try await double.sync(&text, page: 4)

            #expect(page == 4)
            #expect(text == "page fetched synced")
            #expect(fetchSpy.lastCall == "page")
            #expect(syncSpy.lastCall?.text == "page fetched")
        }
    }

    @Test("A held call shows the argument before the call, and keeps the scripted change however it is resumed")
    func heldCallKeepsTheChange() async throws {
        editor.syncSpy.willAnswerChanging { input in
            input.text += " synced"
            return 1
        }
        let held = editor.syncSpy.holdNextCall()
        let heldAgain = editor.syncSpy.holdNextCall()

        async let first = synced("one", by: editor)
        let arrived = await held.arrived(within: 60)
        held.resume(returning: 7)
        let (page, text) = try await first
        heldAgain.resumeWithScriptedAnswer()
        let (scriptedPage, scriptedText) = try await synced("two", by: editor)

        #expect(arrived?.text == "one")
        #expect(page == 7)
        #expect(text == "one synced")
        #expect(scriptedPage == 1)
        #expect(scriptedText == "two synced")
    }

    @Test("A call that isn't async leaves the hold for the next async call, when it may change its argument too")
    func callThatIsNotAsyncLeavesTheHold() async {
        let spy = Spy<String, Int>(returning: 0)
        let held = spy.holdNextCall()
        // Resumed before the calls, so the one that takes the hold returns this at once.
        held.resume(returning: 7)
        // `var` because the call takes it `inout`.
        var text = "a"

        #expect(spy(changing: &text) == 0)
        #expect(await spy.respond(toChanging: &text) == 7)
    }

    @Test("A rethrows function's spy records an inout closure, writes its change back and never calls it")
    func rethrowsWritesTheClosureBack() throws {
        let neverCalled: () throws -> Void = {
            Issue.record("the spy called the closure")
        }
        let runner = RunnerSpy()
        let spyRunner = SpyRunner()
        for (runSpy, retrySpy, double) in [
            (runner.runSpy, runner.retrySpy, runner as any Runner), (spyRunner.runSpy, spyRunner.retrySpy, spyRunner),
        ] {
            runSpy.willAnswerChanging { body in body = { throw EditError.stopped } }
            retrySpy.willAnswerChanging { body in body = { } }
            // `var` because the call takes it `inout`.
            var body = neverCalled

            try double.run(neverCalled, &body)
            #expect(throws: EditError.stopped) {
                try body()
            }

            try double.retry(&body)
            try body()
        }
    }

    @Test("A static function's answer changes the argument")
    func staticAnswerWritesBack() async throws {
        try await EditorSpy.withFreshSpies {
            EditorSpy.tidySpy.willAnswerChanging { text in text = "tidy" }
            // `var` because the call takes it `inout`.
            var text = "untidy"
            EditorSpy.tidy(&text)
            #expect(text == "tidy")
        }
        try await SpyEditor.withFreshSpies {
            SpyEditor.tidySpy.willAnswerChanging { text in text = "tidy" }
            // `var` because the call takes it `inout`.
            var text = "untidy"
            SpyEditor.tidy(&text)
            #expect(text == "tidy")
        }
    }

    @Test("A CallOrder sees calls of functions with inout parameters in order")
    func callOrderSeesInoutCalls() async {
        let order = CallOrder {
            Watched(editor.normalizeSpy, as: "normalize")
            Watched(editor.fetchSpy, as: "fetch")
        }
        // `var` because the calls take it `inout`.
        var text = "Hello"

        await editor.fetch(&text)
        editor.normalize(&text)

        let expected = ["fetch", "normalize"]
        #expect(order.names == expected)
    }

    @Test("A child protocol's spy writes the argument back through its parent's spy")
    func forwardedCallWritesBack() {
        let child = SpellerSpy(editor: editor)
        child.normalizeSpy.willAnswerChanging { text in text = "forwarded" }

        #expect(normalized("Hello", by: child) == "forwarded")
        #expect(editor.normalizeSpy.lastCall == "Hello")
    }

    @Test("An actor's and a main-actor double's answers change the argument")
    func isolatedDoublesWriteBack() async {
        let vault = VaultSpy()
        let spyVault = SpyVault()
        vault.sealSpy.willAnswerChanging { text in text += " sealed" }
        spyVault.sealSpy.willAnswerChanging { text in text += " sealed" }
        vault.openSpy.willAnswerChanging { input in input.text = String(input.code) }
        spyVault.openSpy.willAnswerChanging { input in input.text = String(input.code) }

        #expect(await sealed("note", in: vault) == "note sealed")
        #expect(await sealed("note", in: spyVault) == "note sealed")
        #expect(await opened("note", in: vault) == "42")
        #expect(await opened("note", in: spyVault) == "42")
        #expect(await layoutWidth(from: 1) == 2)
    }

    @Test("A static hash(into:) next to Hashable's own is spied on like any function")
    func staticHashIsSpiedOn() async throws {
        try await DigestSpy.withFreshSpies {
            DigestSpy.hashSpy.willAnswerChanging { hasher in hasher.combine(1) }
            // `var` because the call takes it `inout`.
            var (changed, expected) = (Hasher(), Hasher())
            expected.combine(1)

            DigestSpy.hash(into: &changed)

            #expect(DigestSpy.hashSpy.callCount == 1)
            #expect(changed.finalize() == expected.finalize())
            #expect(DigestSpy() != DigestSpy())
        }
    }

    @Test("An init's answer changes the argument, also when it throws or fails")
    func initWritesBack() async throws {
        try await MessageSpy.withFreshSpies {
            MessageSpy.initReadingSpy.willAnswerChanging { text in text.removeFirst() }
            MessageSpy.initReadingLimitSpy.willAnswerChanging { input in
                input.text.removeFirst(input.limit)
                throw EditError.stopped
            }
            MessageSpy.initSkippingSpy.willAnswerChanging { text in
                text = ""
                return false
            }
            // `var` because the call takes it `inout`.
            var text = "abcd"

            _ = MessageSpy(reading: &text)
            #expect(text == "bcd")

            #expect(throws: EditError.stopped) {
                try MessageSpy(reading: &text, limit: 2)
            }
            #expect(text == "d")

            let failed = await MessageSpy(skipping: &text)
            #expect(failed == nil)
            #expect(text.isEmpty)
        }
    }

    @Test("A hand-written double writes the argument back through the same spies")
    func handWrittenDoubleWritesBack() async throws {
        let spy = Spy<String, Int>(returning: 0)
        let throwingSpy = ThrowingSpy<String, Int>(returning: 0)
        spy.willAnswerChanging { text in
            text += "!"
            return text.count
        }
        throwingSpy.willAnswerChanging { text in
            text += "?"
            return text.count
        }
        // `var` because the call takes it `inout`.
        var text = "a"

        #expect(spy(changing: &text) == 2)
        #expect(await spy.respond(toChanging: &text) == 3)
        #expect(try throwingSpy(changing: &text) == 4)
        #expect(try await throwingSpy.respond(toChanging: &text) == 5)
        #expect(text == "a!!??")
        // Called with no inout argument, the same answer changes a copy.
        #expect(spy("b") == 2)
        #expect(try throwingSpy("b") == 2)
    }
}

/// `text` after `editor` normalizes it.
private func normalized(_ text: String, by editor: some Editor) -> String {
    // `var` because the call takes it `inout`.
    var changed = text
    editor.normalize(&changed)
    return changed
}

/// The page `editor` answers for `text`, and `text` after the call.
private func synced(_ text: String, by editor: EditorSpy) async throws -> (Int, String) {
    // `var` because the call takes it `inout`.
    var changed = text
    let page = try await editor.sync(&changed, page: 1)
    return (page, changed)
}

/// `text` after `vault` seals it.
private func sealed(_ text: String, in vault: isolated some Vault) -> String {
    // `var` because the call takes it `inout`.
    var changed = text
    vault.seal(&changed)
    return changed
}

/// `text` after `vault` opens it.
private func opened(_ text: String, in vault: isolated some Vault) async -> String {
    // `var` because the call takes it `inout`.
    var changed = text
    await vault.open(&changed, code: 42)
    return changed
}

/// `width` after a main-actor double that doubles it.
@MainActor
private func layoutWidth(from width: Int) -> Int {
    let poster = PosterSpy()
    poster.layoutSpy.willAnswerChanging { width in width *= 2 }
    // `var` because the call takes it `inout`.
    var changed = width
    poster.layout(&changed)
    return changed
}

private enum EditError: Error {
    case stopped
}

@GenerateSpies
private protocol Editor: Sendable {
    static func tidy(_ text: inout String)
    func normalize(_ text: inout String)
    func merge(_ first: inout [Int], limit: Int, into second: inout Int) -> Bool
    func fill(_ name: inout String!)
    func wrap(_ action: inout @Sendable () -> Int)
    func parse(_ text: inout String) throws -> String
    func trim(_ text: inout String, to length: Int) throws(EditError)
    func fetch(_ text: inout String) async
    func sync(_ text: inout String, page: Int) async throws -> Int
}

@GenerateSpies
private final class SpyEditor: Editor {
    @Spied static func tidy(_ text: inout String)
    @Spied func normalize(_ text: inout String)
    @Spied func merge(_ first: inout [Int], limit: Int, into second: inout Int) -> Bool
    @Spied func fill(_ name: inout String!)
    @Spied func wrap(_ action: inout @Sendable () -> Int)
    @Spied func parse(_ text: inout String) throws -> String
    @Spied func trim(_ text: inout String, to length: Int) throws(EditError)
    @Spied func fetch(_ text: inout String) async
    @Spied func sync(_ text: inout String, page: Int) async throws -> Int
}

@GenerateSpies
private protocol Runner {
    func run(_ work: () throws -> Void, _ body: inout () throws -> Void) rethrows
    func retry(_ body: inout () throws -> Void) rethrows
}

@GenerateSpies
private final class SpyRunner: Runner {
    @Spied func run(_ work: () throws -> Void, _ body: inout () throws -> Void) rethrows
    @Spied func retry(_ body: inout () throws -> Void) rethrows
}

@GenerateSpies
private protocol Speller: Editor {
    func check(_ word: String) -> Bool
}

@GenerateSpies
private protocol Vault: Actor {
    func seal(_ text: inout String)
    func open(_ text: inout String, code: Int) async
}

@GenerateSpies
private actor SpyVault: Vault {
    @Spied func seal(_ text: inout String)
    @Spied func open(_ text: inout String, code: Int) async
}

@MainActor
@GenerateSpies
private protocol Poster {
    func layout(_ width: inout Int)
}

@GenerateSpies
private protocol Digest: Hashable {
    static func hash(into hasher: inout Hasher)
}

@GenerateSpies
private protocol Message {
    init(reading text: inout String)
    init(reading text: inout String, limit: Int) throws(EditError)
    init?(skipping text: inout String) async
}
