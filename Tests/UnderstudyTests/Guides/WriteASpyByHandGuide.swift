//
//  WriteASpyByHandGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The examples of the "Write a spy by hand" article, as the article shows them.
@Suite("Guide: write a spy by hand")
struct WriteASpyByHandGuide {
    @Test("A spy written by hand records and answers as a macro's would")
    func handWrittenSpyRecordsAndAnswers() {
        let catalog = SpyCatalog()
        catalog.productSpy.willReturn(Product(name: "Lamp"))

        #expect(catalog.product(id: 4)?.name == "Lamp")
        #expect(catalog.productSpy.lastCall == 4)
    }

    @Test("A double in front of a working fake fails only the call the test scripts")
    func doubleInFrontOfAFake() async throws {
        let notebook = MemoryNotebook()
        let double = SpyNotebook(forwardingTo: notebook)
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

        double.title = "Errands"
        #expect(notebook.title == "Errands")
        #expect(double.title == "Errands")
        #expect(try await double.sync() == 1)
        double.syncSpy.willReturn(5)
        #expect(try await double.sync() == 5)
    }
}

/// A product in the shop.
///
/// Conformances:
/// - `Sendable`, so a spy can keep it as an answer.
private struct Product: Sendable {
    /// The product's name.
    let name: String
}

/// Where the app looks products up.
private protocol Catalog {
    func product(id productID: Int) -> Product?
}

/// A catalog double written by hand, with no macro.
///
/// Conformances:
/// - `Catalog`, so it stands in for the real catalog.
private final class SpyCatalog: Catalog {
    let productSpy: Spy<Int, Product?>

    init() {
        productSpy = Spy<Int, Product?>(returning: nil)
    }

    func product(id productID: Int) -> Product? {
        productSpy(productID)
    }
}

/// Why the notebook refuses a note.
///
/// Conformances:
/// - `Error`, so the notebook can throw it.
private enum NotebookError: Error {
    case full
}

/// Where the app keeps its notes.
private protocol Notebook: AnyObject {
    /// The notebook's name.
    var title: String { get set }

    /// Keeps `note`, or throws when there is no room for it.
    func add(_ note: String) throws
    /// Sends the notes to the server, and says how many it sent.
    func sync() async throws -> Int
}

/// A notebook that works, in memory.
///
/// Conformances:
/// - `Notebook`, so it can stand in for the one that writes files.
private final class MemoryNotebook: Notebook {
    /// Every note, oldest first. `var` because `add` keeps one more.
    private(set) var notes: [String]
    /// The notebook's name. `var` because the app renames it.
    var title: String

    /// Creates an empty notebook.
    init() {
        notes = []
        title = "Notes"
    }

    func add(_ note: String) throws {
        notes.append(note)
    }

    func sync() async throws -> Int {
        notes.count
    }
}

/// A double that records every call and lets a working notebook answer.
///
/// Conformances:
/// - `Notebook`, so it stands in for the real notebook.
private final class SpyNotebook: Notebook {
    let titleSpy: PropertySpy<String>
    let addSpy: ThrowingSpy<String, Void>
    let syncSpy: ThrowingSpy<Void, Int>
    private let notebook: MemoryNotebook

    var title: String {
        get {
            titleSpy.scriptedValue() ?? notebook.title
        }
        set {
            if titleSpy.shouldForwardSet(of: newValue) {
                notebook.title = newValue
            }
        }
    }

    init(forwardingTo notebook: MemoryNotebook) {
        titleSpy = .forwarding()
        addSpy = .forwarding()
        syncSpy = .forwarding()
        self.notebook = notebook
    }

    func add(_ note: String) throws {
        try addSpy.scriptedAnswer(to: note) ?? notebook.add(note)
    }

    func sync() async throws -> Int {
        if let count = try await syncSpy.scriptedResponse(to: ()) {
            return count
        }
        return try await notebook.sync()
    }
}

/// The code under test: saves a note and says what went wrong.
private final class Editor {
    /// Where it saves notes.
    private let notebook: any Notebook
    /// What it tells the user. `var` because a failed save sets it.
    private(set) var message: String?

    /// Creates an editor that saves to `notebook`.
    init(notebook: any Notebook) {
        self.notebook = notebook
        message = nil
    }

    /// Saves `note`, or says why it can't.
    func save(_ note: String) {
        do {
            try notebook.add(note)
        } catch {
            message = "The notebook is full"
        }
    }
}
