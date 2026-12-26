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
