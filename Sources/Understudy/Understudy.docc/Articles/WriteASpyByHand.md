# Write a spy by hand

Use the spies the macros use, for a double the macros don't write.

## Overview

The macros write calls to ``Spy``, ``ThrowingSpy`` and ``PropertySpy``. Use them yourself for anything the macros don't cover, such as a requirement they refuse:

```swift
final class SpyCatalog: Catalog {
    let productSpy: Spy<Int, Product?>

    init() {
        productSpy = Spy<Int, Product?>(returning: nil)
    }

    func product(id productID: Int) -> Product? {
        productSpy(productID)
    }
}
```

The spy records each call and answers as a macro's would, so a test scripts and reads it the same way. See <doc:ScriptASpyAndReadItsCalls>.

- ``ThrowingSpy`` does the same for functions that throw.
- In an `async` function, call `await productSpy.respond(to: productID)`, so the test can hold the call and script an answer that awaits. See <doc:TestCodeThatWaits>.
- For an `inout` parameter, call `normalizeSpy(changing: &text)`, or `await normalizeSpy.respond(toChanging: &text)` in an `async` function, so an answer scripted with ``Spy/willAnswerChanging(_:)`` changes it. See <doc:ScriptASpyAndReadItsCalls>.
- For a function that returns an `AsyncStream` or an `AsyncThrowingStream`, hold a ``StreamFeeds`` next to the spy and create the spy with ``Spy/init(returning:feeding:)``. Each call then gets a stream of its own, and the test yields its values and ends it through the call's ``StreamFeed`` or ``ThrowingStreamFeed``.
- For a property, use the ``Recorded`` property wrapper. See <doc:DoublePropertiesAndSubscripts>.

All three spies work under Swift 6 strict concurrency, in main-actor and `Sendable` doubles alike.

### Put a spy in front of a working fake

When you already have a fake that works, such as a notebook that keeps its notes in memory, a double can record every call and let the fake answer, and the test scripts only the failure it is about. Create each spy with ``ThrowingSpy/forwarding()`` and ask it for its scripted answer, which is `nil` when the test scripted none:

```swift
final class SpyNotebook: Notebook {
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
```

```swift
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
```

Every answer you script comes before the fake: a standing one, a queued one, one by argument, or the one you resume a held call with. A held call resumed with its scripted answer gets the one you scripted for it, and reaches the fake then if there is none. `reset()` keeps the calls going to the fake, and `willForward()` sends them there again after a standing answer. In a function that takes an `inout` argument, ask for `scriptedAnswer(toChanging: &text)` instead.

## See Also

- <doc:WhatTheMacrosRefuse>
