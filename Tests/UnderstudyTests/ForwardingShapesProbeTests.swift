//
//  ForwardingShapesProbeTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// A probe, not for merging: doubles written by hand in the shape a macro could write, to see that
/// an actor double on its fake's executor, and a static one with its fake's type in the box, run on
/// every toolchain.
@Suite("Probe: actor and static doubles in front of a working fake")
struct ForwardingShapesProbeTests {
    @Test("Sync, throwing, generic and async calls, a property and a subscript reach the fake")
    func everyShapeReachesTheFake() async throws {
        let shelf = MemoryShelf()
        let double = ShelfDouble(forwardingTo: shelf)

        try await double.add("Dune")
        let echoed = await double.echo(7)
        await double.rename(to: "Novels")
        let synced = try await double.sync()

        #expect(await shelf.books == ["Dune"])
        #expect(echoed == 7)
        #expect(await shelf.title == "Novels")
        #expect(await double.title == "Novels")
        #expect(await double[0] == "Dune")
        #expect(synced == 1)
        #expect(double.kind(of: "Dune") == "book Dune")
        #expect(double.addSpy.callCount == 1)
    }

    @Test("A typed error crosses, and a scripted one keeps the call from the fake")
    func errorsCross() async {
        let shelf = MemoryShelf()
        let double = ShelfDouble(forwardingTo: shelf)

        await #expect(throws: ShelfError.missing) {
            try await double.remove("Emma")
        }
        double.addSpy.willThrow(ShelfError.full)
        await #expect(throws: ShelfError.full) {
            try await double.add("Emma")
        }
        #expect(await shelf.books.isEmpty)
    }

    @Test("A double with no fake runs on an executor of its own")
    func doubleWithNoFakeRuns() async throws {
        let double = ShelfDouble()
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<500 {
                group.addTask {
                    try? await double.add("Book \(number)")
                }
            }
        }
        #expect(double.addSpy.callCount == 500)
        #expect(await double.countedOnTheActor == 500)
    }

    @Test("Calls to the double and to the fake at once never run together")
    func doubleAndFakeShareAnExecutor() async throws {
        let shelf = MemoryShelf()
        let double = ShelfDouble(forwardingTo: shelf)
        await withTaskGroup(of: Void.self) { group in
            for number in 0..<1000 {
                group.addTask {
                    try? await double.add("Book \(number)")
                    _ = try? await double.sync()
                }
                group.addTask {
                    try? await shelf.add("Other \(number)")
                }
            }
        }
        #expect(await shelf.books.count == 2000)
    }

    @Test("A held call reaches the fake once the test resumes it")
    func heldCallForwards() async throws {
        let shelf = MemoryShelf()
        let double = ShelfDouble(forwardingTo: shelf)
        let held = double.syncSpy.holdNextCall()
        async let synced = double.sync()
        #expect(await held.arrived(within: 10) != nil)
        try await double.add("Dune")
        held.resumeWithScriptedAnswer()
        #expect(try await synced == 1)
    }

    @Test("A fake on the main actor's executor takes the double there")
    func fakeOnTheMainExecutor() async throws {
        let shelf = MainShelf()
        let double = ShelfDouble(forwardingTo: shelf)
        try await double.add("Dune")
        #expect(await shelf.addedOnMain)
    }

    @Test("Associated types cross")
    func associatedTypesCross() async throws {
        let double = CrateDouble<String>(forwardingTo: MemoryCrate())
        #expect(await double.put("Dune") == ["Dune"])
    }

    @Test("Static calls reach the fake's type, per box")
    func staticCallsReachTheFakesType() async {
        await withTaskGroup(of: Bool.self) { group in
            for number in 0..<200 {
                group.addTask {
                    await FlagsDouble.withBox {
                        guard number.isMultiple(of: 2) else {
                            return FlagsDouble.isOn("editor") == false
                        }
                        FlagsDouble.forwardStatics(to: RealFlags.self)
                        let forwarded = FlagsDouble.isOn("editor") && FlagsDouble.unit == "s"
                        FlagsDouble.isOnSpy.willReturn(false, for: "editor")
                        return forwarded && !FlagsDouble.isOn("editor") && FlagsDouble.isOn("other")
                            && FlagsDouble.isOnSpy.callCount == 3
                    }
                }
            }
            for await passed in group {
                #expect(passed)
            }
        }
    }
}

private enum ShelfError: Error {
    case full
    case missing
}

private protocol Shelf: Actor {
    var title: String { get set }

    subscript(_ position: Int) -> String { get }

    func add(_ book: String) throws
    func remove(_ book: String) throws(ShelfError) -> Int
    func echo<Item: Sendable>(_ item: Item) -> Item
    func sync() async throws -> Int
    nonisolated func kind(of book: String) -> String
}

extension Shelf {
    func rename(to name: String) {
        title = name
    }
}

private actor MemoryShelf: Shelf {
    private(set) var books: [String] = []
    var title = ""

    subscript(_ position: Int) -> String {
        books[position]
    }

    func add(_ book: String) throws {
        books.append(book)
    }

    func remove(_ book: String) throws(ShelfError) -> Int {
        throw .missing
    }

    func echo<Item: Sendable>(_ item: Item) -> Item {
        item
    }

    func sync() async throws -> Int {
        await Task.yield()
        return books.count
    }

    nonisolated func kind(of book: String) -> String {
        "book " + book
    }
}

private actor MainShelf: Shelf {
    var title = ""
    private(set) var addedOnMain = false

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        MainActor.sharedUnownedExecutor
    }

    subscript(_: Int) -> String {
        ""
    }

    func add(_: String) throws {
        MainActor.preconditionIsolated()
        addedOnMain = true
    }

    func remove(_: String) throws(ShelfError) -> Int {
        0
    }

    func echo<Item: Sendable>(_ item: Item) -> Item {
        item
    }

    func sync() async throws -> Int {
        0
    }

    nonisolated func kind(of _: String) -> String {
        ""
    }
}

/// What the runtime would gain: the fake, and the actor the double runs on.
private struct WorkingActor<Fake>: Sendable where Fake: Sendable {
    private actor Spare { }

    private let fake: Fake?
    private let owner: any Actor

    var called: Fake {
        fake!
    }

    var executor: UnownedSerialExecutor {
        owner.unownedExecutor
    }

    init(_ fake: Fake?, on owner: (any Actor)? = nil) {
        self.fake = fake
        self.owner = owner ?? Spare()
    }
}

private actor ShelfDouble: Shelf {
    nonisolated let addSpy = ThrowingSpy<String, Void>(returning: ())
    nonisolated let removeSpy = ThrowingSpy<String, Int>(returning: 0)
    nonisolated let echoSpy = Spy<any Sendable, any Sendable>(returning: 0)
    nonisolated let syncSpy = ThrowingSpy<Void, Int>(returning: 0)
    nonisolated let kindSpy = Spy<String, String>(returning: "")
    nonisolated let titleSpy = PropertySpy<String>(returning: "")
    nonisolated let subscriptSpy = Spy<Int, String>(returning: "")
    nonisolated let fake: WorkingActor<any Shelf>
    private(set) var countedOnTheActor = 0

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        fake.executor
    }

    var title: String {
        get {
            if let answer = titleSpy.scriptedValue() {
                return answer
            }
            return fake.called.assumeIsolated { working in working.title }
        }
        set {
            if titleSpy.setIsForwarded(newValue) {
                fake.called.assumeIsolated { working in working.title = newValue }
            }
        }
    }

    init() {
        fake = .init(nil)
    }

    init(forwardingTo fake: some Shelf) {
        self.fake = .init(fake, on: fake)
        addSpy.willForward()
        removeSpy.willForward()
        echoSpy.willForward()
        syncSpy.willForward()
        kindSpy.willForward()
        titleSpy.willForward()
        subscriptSpy.willForward()
    }

    subscript(_ position: Int) -> String {
        if let answer = subscriptSpy.scriptedAnswer(to: position) {
            return answer
        }
        return fake.called.assumeIsolated { working in working[position] }
    }

    func add(_ book: String) throws {
        countedOnTheActor += 1
        if try addSpy.scriptedAnswer(to: book) != nil {
            return
        }
        return try fake.called.assumeIsolated { working in try working.add(book) }
    }

    func remove(_ book: String) throws(ShelfError) -> Int {
        let result: Result<Int, ShelfError> = fake.called.assumeIsolated { working in
            do throws(ShelfError) {
                return .success(try working.remove(book))
            } catch {
                return .failure(error)
            }
        }
        return try result.get()
    }

    func echo<Item: Sendable>(_ item: Item) -> Item {
        if let answer = echoSpy.scriptedAnswer(to: item) {
            return answer as! Item
        }
        return fake.called.assumeIsolated { working in working.echo(item) }
    }

    func sync() async throws -> Int {
        if let answer = try await syncSpy.scriptedResponse(to: ()) {
            return answer
        }
        return try await fake.called.sync()
    }

    nonisolated func kind(of book: String) -> String {
        if let answer = kindSpy.scriptedAnswer(to: book) {
            return answer
        }
        return fake.called.kind(of: book)
    }
}

private protocol Crate<Item>: Actor {
    associatedtype Item: Sendable

    func put(_ item: Item) -> [Item]
}

private actor MemoryCrate: Crate {
    private var items: [String] = []

    func put(_ item: String) -> [String] {
        items.append(item)
        return items
    }
}

private actor CrateDouble<Item: Sendable>: Crate {
    nonisolated let putSpy = Spy<Item, [Item]>(returning: [])
    nonisolated let fake: WorkingActor<any Crate<Item>>

    nonisolated var unownedExecutor: UnownedSerialExecutor {
        fake.executor
    }

    init(forwardingTo fake: some Crate<Item>) {
        self.fake = .init(fake, on: fake)
        putSpy.willForward()
    }

    func put(_ item: Item) -> [Item] {
        if let answer = putSpy.scriptedAnswer(to: item) {
            return answer
        }
        func forward<Working: Crate>(to working: Working) -> [Item] where Working.Item == Item {
            working.assumeIsolated { working in working.put(item) }
        }
        return forward(to: fake.called)
    }
}

private protocol Flags {
    static var unit: String { get }

    static func isOn(_ flag: String) -> Bool
}

private struct RealFlags: Flags {
    static var unit: String {
        "s"
    }

    static func isOn(_: String) -> Bool {
        true
    }
}

#if compiler(>=6.2)
    private typealias FakeOnAnyActor = SendableMetatype
#else
    private typealias FakeOnAnyActor = Any
#endif

private final class WorkingFakeType<FakeType>: @unchecked Sendable {
    private let lock = NSLock()
    private var fake: FakeType?

    var called: FakeType {
        lock.lock()
        defer { lock.unlock() }
        return fake!
    }

    func forward(to type: FakeType) {
        lock.lock()
        defer { lock.unlock() }
        fake = type
    }
}

private final class FlagsDouble: Flags {
    final class Statics: Sendable {
        let fake = WorkingFakeType<any Flags.Type>()
        let isOnSpy = Spy<String, Bool>(returning: false)
        let unitSpy = PropertySpy<String>(returning: "")
    }

    private static let box = TaskLocal(wrappedValue: Statics())

    static var isOnSpy: Spy<String, Bool> {
        box.get().isOnSpy
    }

    static var unit: String {
        if let answer = box.get().unitSpy.scriptedValue() {
            return answer
        }
        return box.get().fake.called.unit
    }

    static func withBox(_ body: () -> Bool) async -> Bool {
        box.withValue(Statics()) { body() }
    }

    static func forwardStatics(to type: (some Flags & FakeOnAnyActor).Type) {
        let statics = box.get()
        statics.fake.forward(to: type)
        statics.isOnSpy.willForward()
        statics.unitSpy.willForward()
    }

    static func isOn(_ flag: String) -> Bool {
        if let answer = isOnSpy.scriptedAnswer(to: flag) {
            return answer
        }
        return box.get().fake.called.isOn(flag)
    }
}
