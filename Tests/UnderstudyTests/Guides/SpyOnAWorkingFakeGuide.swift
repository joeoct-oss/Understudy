//
//  SpyOnAWorkingFakeGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Spy on a working fake" article, as the article shows them.
@Suite("Guide: spy on a working fake")
struct SpyOnAWorkingFakeGuide {
    @Test("The fake keeps every note but the one whose call the test scripts to fail")
    func onlyTheScriptedCallFails() {
        let notebook = MemoryNotebook()
        let double = NotebookSpy(forwardingTo: notebook)
        let editor = Editor(notebook: double)

        // the notebook keeps this note
        editor.save("Buy milk")
        // only this call fails
        double.addSpy.willGiveNext(.failure(NotebookError.full))
        editor.save("Call Ana")

        let kept = ["Buy milk"]
        #expect(notebook.notes == kept)
        #expect(editor.message == "The notebook is full")
        #expect(double.addSpy.callCount == 2)
    }

    @Test("A class that names the fake's protocol passes unscripted calls on")
    func classStandsInFrontOfTheFake() throws {
        let notebook = MemoryNotebook()
        let double = SpyNotebook(forwardingTo: notebook)

        try double.add("Buy milk")
        double.title = "Errands"

        #expect(notebook.notes.count == 1)
        #expect(notebook.title == "Errands")
    }

    @Test("A standing answer comes before the fake until the spy forwards again")
    func standingAnswerComesFirst() async throws {
        let notebook = MemoryNotebook()
        let double = NotebookSpy(forwardingTo: notebook)

        double.addSpy.willThrow(NotebookError.full)
        #expect(throws: NotebookError.full) {
            try double.add("Buy milk")
        }

        double.addSpy.willForward()
        try double.add("Buy milk")
        #expect(notebook.notes.count == 1)
        #expect(try await double.sync() == 1)
        double.title = "Errands"
        #expect(notebook.title == "Errands")
    }

    @Test("A child's spy and its parent's spy stand in front of one fake")
    func childAndParentShareAFake() {
        let lamp = MemoryDimmer()
        let double = DimmerSpy(forwardingTo: lamp, lamp: LampSpy(forwardingTo: lamp))

        double.dim(to: 4)
        #expect(double.isOn())
    }

    @Test("An actor's spy in front of a working actor fails only the call the test scripts")
    func forwardingToAnActorGuideRuns() async {
        let store = MemoryNoteStore()
        let double = NoteStoreSpy(forwardingTo: store)
        let drafts = Drafts(store: double)

        // the store keeps this note
        await drafts.save("Buy milk")
        // only this call fails
        double.saveSpy.willGiveNext(.failure(NoteStoreError.full))
        await drafts.save("Call Ana")

        let kept = ["Buy milk"]
        #expect(await store.notes() == kept)
        // read without await
        #expect(double.saveSpy.callCount == 2)
        #expect(await drafts.message == "The store is full")
    }

    @Test("An actor double that names its protocol stands in front of a working actor")
    func forwardingFromAnActorOfYourOwnRuns() async throws {
        let store = MemoryNoteStore()
        let double = SpyNoteStore(forwardingTo: store)

        try await double.save("Buy milk")

        let kept = ["Buy milk"]
        #expect(await double.notes() == kept)
        #expect(await store.notes() == kept)
        #expect(double.saveSpy.callCount == 1)
    }

    @Test("The shipped flags answer every flag but the one the test scripts")
    func staticForwardingGuideRuns() async throws {
        try await FeatureFlagsSpy.withFreshSpies {
            // the shipped flags, in this test only
            FeatureFlagsSpy.forwardStatics(to: LiveFeatureFlags.self)
            FeatureFlagsSpy.isEnabledSpy.willReturn(true, for: "new-editor")

            let screen = EditorScreen(flags: FeatureFlagsSpy.self)

            #expect(screen.usesNewEditor)
            #expect(!screen.showsRuler)
            #expect(FeatureFlagsSpy.isEnabledSpy.callCount == 2)
        }
    }

    // A trait that gives a test its own spies needs Swift 6.1.
    #if compiler(>=6.1)
        @Test("The old editor opens by default", .freshSpies(SpyFeatureFlags.self))
        func keepsTheOldEditorByDefault() {
            SpyFeatureFlags.forwardStatics(to: LiveFeatureFlags.self)

            #expect(!EditorScreen(flags: SpyFeatureFlags.self).usesNewEditor)
            // The shipped flags answer this one with `true`, and a spy with no type `false`.
            #expect(SpyFeatureFlags.isEnabled("autosave"))
        }
    #endif

    @Test("A child's static spies and its parent's each take the type")
    func childAndParentStaticsShareAType() async throws {
        try await LampSwitchSpy.withFreshSpies {
            try await DimmerSwitchSpy.withFreshSpies {
                LampSwitchSpy.forwardStatics(to: WallSwitch.self)
                DimmerSwitchSpy.forwardStatics(to: WallSwitch.self)

                #expect(DimmerSwitchSpy.voltage() == 230)
                #expect(DimmerSwitchSpy.steps() == 10)
            }
        }
    }
}

// Which features are on.
@GenerateSpies
private protocol FeatureFlags {
    static func isEnabled(_ flag: String) -> Bool
}

@GenerateSpies(forwardingTo: (any FeatureFlags).self)

private final class SpyFeatureFlags: FeatureFlags {
    @Spied static func isEnabled(_ flag: String) -> Bool
}

// The flags the app ships with: the new editor is still off.
private enum LiveFeatureFlags: FeatureFlags {
    static func isEnabled(_ flag: String) -> Bool {
        flag == "autosave"
    }
}

// The screen under test, which reads its flags as it opens.
private struct EditorScreen {
    let usesNewEditor: Bool
    let showsRuler: Bool

    init(flags: any FeatureFlags.Type) {
        usesNewEditor = flags.isEnabled("new-editor")
        showsRuler = flags.isEnabled("ruler")
    }
}

@GenerateSpies
private protocol LampSwitch {
    static func voltage() -> Int
}

@GenerateSpies
private protocol DimmerSwitch: LampSwitch {
    static func steps() -> Int
}

// A switch that works.
private enum WallSwitch: DimmerSwitch {
    static func voltage() -> Int {
        230
    }

    static func steps() -> Int {
        10
    }
}

// Keeps notes.
@GenerateSpies
private protocol Notebook {
    var title: String { get set }

    func add(_ note: String) throws
    func sync() async throws -> Int
}

@GenerateSpies(forwardingTo: (any Notebook).self)

private final class SpyNotebook: Notebook {
    @SpiedProperty var title: String

    @Spied func add(_ note: String) throws
    @Spied func sync() async throws -> Int
}

private enum NotebookError: Error {
    case full
}

// A notebook that works, in memory.
private final class MemoryNotebook: Notebook {
    // `var` because the protocol lets anyone set it.
    var title: String
    // `var` because `add` adds to it.
    private(set) var notes: [String]

    init() {
        title = ""
        notes = []
    }

    func add(_ note: String) throws {
        notes.append(note)
    }

    func sync() async throws -> Int {
        notes.count
    }
}

// The code under test: saves a note and says what went wrong.
private final class Editor {
    // `var` because a failed save sets it.
    private(set) var message: String?
    private let notebook: any Notebook

    init(notebook: any Notebook) {
        self.notebook = notebook
        message = nil
    }

    func save(_ note: String) {
        do {
            try notebook.add(note)
        } catch {
            message = "The notebook is full"
        }
    }
}

@GenerateSpies
private protocol Lamp {
    func isOn() -> Bool
}

@GenerateSpies
private protocol Dimmer: Lamp {
    func dim(to level: Int)
}

// A lamp that works.
private final class MemoryDimmer: Dimmer {
    // `var` because `dim(to:)` sets it.
    private var level: Int

    init() {
        level = 0
    }

    func isOn() -> Bool {
        level > 0
    }

    func dim(to level: Int) {
        self.level = level
    }
}

// Keeps notes, on an actor.
@GenerateSpies
private protocol NoteStore: Actor {
    func save(_ note: String) throws
    func notes() -> [String]
}

@GenerateSpies(forwardingTo: (any NoteStore).self)

private actor SpyNoteStore: NoteStore {
    @Spied func save(_ note: String) throws
    @Spied func notes() -> [String]
}

private enum NoteStoreError: Error {
    case full
}

// A store that works, in memory.
private actor MemoryNoteStore: NoteStore {
    // `var` because `save` adds to it.
    private var kept: [String]

    init() {
        kept = []
    }

    func save(_ note: String) throws {
        kept.append(note)
    }

    func notes() -> [String] {
        kept
    }
}

// The code under test: saves a draft and says what went wrong.
private actor Drafts {
    // `var` because a failed save sets it.
    private(set) var message: String?
    private let store: any NoteStore

    init(store: any NoteStore) {
        self.store = store
        message = nil
    }

    func save(_ note: String) async {
        do {
            try await store.save(note)
        } catch {
            message = "The store is full"
        }
    }
}
