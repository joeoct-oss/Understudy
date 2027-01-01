//
//  ActorSpyForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The spy `@GenerateSpies` writes next to an actor protocol, created with `init(forwardingTo:)`: a
/// call with no script goes to the working actor, and every call is recorded.
@Suite("Actor spies in front of a working actor")
struct ActorSpyForwardingTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let depot: WorkingDepot
    private let double: DepotSpy

    init() {
        depot = WorkingDepot()
        double = DepotSpy(forwardingTo: depot)
    }

    @Test("Calls of every kind reach the actor with the caller's arguments, and are recorded")
    func callsReachTheActorAndAreRecorded() async throws {
        try await double.store("Lamp", in: 2)
        await double.sweep()
        let echoed = await double.echo(7)
        let described = await double.describe("Lamp" + "s")
        let shipped = try await double.ship("Lamp")

        #expect(await depot.crates[2] == "Lamp")
        #expect(await depot.sweeps == 1)
        #expect(echoed == 7)
        #expect(described == "Lamps!")
        #expect(shipped == 1)
        #expect(double.storeSpy.lastCall?.item == "Lamp")
        #expect(double.storeSpy.lastCall?.bay == 2)
        #expect(double.sweepSpy.callCount == 1)
        #expect(double.echoSpy.callCount == 1)
        let expectedDescriptions = ["Lamps"]
        #expect(double.describeSpy.calls == expectedDescriptions)
        #expect(double.shipSpy.callCount == 1)
    }

    @Test("An async call changes the caller's inout argument to what the actor makes it")
    func inoutArgumentOfAnAsyncCallComesBack() async {
        // `var` because the call changes it.
        var label = "lamp"

        await double.relabel(&label)

        let expected = ["lamp"]
        #expect(label == "LAMP")
        #expect(double.relabelSpy.calls == expected)
    }

    @Test("A call that isn't async changes the caller's inout argument too, unless the test scripts it")
    func inoutArgumentComesBack() async {
        // `var` because the calls change it.
        var label = "lamp"

        await double.mend(&label)
        #expect(label == "lamp, mended")

        double.mendSpy.willReturn(())
        await double.mend(&label)

        let expected = ["lamp", "lamp, mended"]
        #expect(label == "lamp, mended")
        #expect(double.mendSpy.calls == expected)
    }

    @Test("A scripted answer or error is given, and the actor never gets that call")
    func scriptedAnswerComesBeforeTheActor() async throws {
        double.storeSpy.willGiveNext(.failure(DepotError.full))
        await #expect(throws: DepotError.full) {
            try await double.store("Lamp", in: 1)
        }
        double.shipSpy.willReturn(9)
        #expect(try await double.ship("Lamp") == 9)
        #expect(await depot.crates.isEmpty)

        try await double.store("Chair", in: 1)
        double.shipSpy.willForward()
        #expect(try await double.ship("Chair") == 1)
        #expect(await depot.crates[1] == "Chair")
    }

    @Test("An error of the actor reaches the caller as the type a typed throws names")
    func typedErrorOfTheActorReachesTheCaller() async {
        await #expect(throws: DepotError.empty) {
            try await double.remove(from: 4)
        }
        await #expect(throws: DepotError.empty) {
            try await double.ship("Nothing")
        }
        double.removeSpy.willThrow(DepotError.full)
        await #expect(throws: DepotError.full) {
            try await double.remove(from: 4)
        }
    }

    @Test("A property's and a subscript's get read the actor's value, and a set writes it")
    func propertyAndSubscriptReachTheActor() async {
        await double.rename(to: "Harbour")
        await double.put("Lamp", at: 3)

        #expect(await depot.name == "Harbour")
        #expect(await double.name == "Harbour")
        #expect(await double.sweepsMade == 0)
        #expect(await depot.crates[3] == "Lamp")
        #expect(await double[bay: 3] == "Lamp")
        let expectedSets = ["Harbour"]
        #expect(double.nameSpy.sets == expectedSets)
        #expect(double.subscriptBaySetSpy.lastCall?.newValue == "Lamp")

        double.nameSpy.willReturn("Scripted")
        double.subscriptBaySetSpy.willReturn(())
        await double.rename(to: "Not for the actor")
        await double.put("Not for the actor", at: 3)
        #expect(await depot.name == "Harbour")
        #expect(await depot.crates[3] == "Lamp")
    }

    @Test("A subscript whose get throws gives the caller the actor's error, typed or not")
    func throwingSubscriptOfTheActorThrows() async throws {
        await #expect(throws: DepotError.empty) {
            try await double[typed: 1]
        }
        await #expect(throws: DepotError.empty) {
            try await double[plain: 1]
        }
        await #expect(throws: DepotError.empty) {
            try await double[later: 1]
        }

        try await double.store("Lamp", in: 1)
        #expect(try await double[typed: 1] == "Lamp")
        #expect(try await double[plain: 1] == "Lamp")
        #expect(try await double[later: 1] == "Lamp")
    }

    @Test("A nonisolated function, property, subscript and id answer from the actor without await")
    func nonisolatedCallsNeedNoAwait() {
        let badge = BadgeReaderSpy(forwardingTo: WorkingBadgeReader())

        #expect(badge.title(of: "Ana") == "Badge of Ana")
        #expect(badge[floor: 3] == "Floor 3")
        #expect(badge.model == "Reader 2")
        #expect(badge.id == 100)
        #expect(badge.modelSpy.getCount == 1)
        #expect(badge.titleSpy.callCount == 1)
        #expect(badge.idSpy.getCount == 1)

        badge.titleSpy.willReturn("Scripted")
        #expect(badge.title(of: "Ana") == "Scripted")
    }

    @Test("The spy of a protocol with associated types reaches the actor through each kind of requirement")
    func associatedTypesReachTheActor() async throws {
        let crate = WorkingCrate()
        let packing = PackingSpy<String>(forwardingTo: crate)

        let expected = ["Dune"]
        #expect(try await packing.pack("Dune") == expected)
        await packing.keepLast("Emma")
        #expect(await packing.last == "Emma")
        #expect(await crate.last == "Emma")
        #expect(try await packing[0] == "Dune")
        await #expect(throws: DepotError.empty) {
            try await packing[1]
        }
        #expect(await packing.count(of: "Dune") == 1)
        #expect(packing.label(for: "Dune") == "Crate of Dune")
        #expect(packing.packSpy.calls == expected)
    }

    @Test("A protocol whose requirements are all async reaches an actor that keeps its own executor")
    func asyncRequirementsReachTheActor() async throws {
        let register = WorkingRegister()
        let registering = RegisteringSpy(forwardingTo: register)

        try await registering.record("Dune")

        let expected = ["Dune"]
        #expect(await register.lines == expected)
        #expect(registering.recordSpy.calls == expected)
    }

    @Test("Arguments with the names the macro's own code uses reach the actor")
    func sharedNamesReachTheActor() async {
        let naming = ActorNamingSpy<Int>(forwardingTo: WorkingActorNaming())

        #expect(await naming.add(__understudy_working: 1, __understudy_fake: 20) == 21)
    }
}

private enum DepotError: Error, Equatable {
    case full
    case empty
}

// One requirement for each way a call on an actor reaches another.
@GenerateSpies
private protocol Depot: Actor {
    var name: String { get set }
    var sweepsMade: Int { get }

    subscript(bay bay: Int) -> String? { get set }

    subscript(typed typed: Int) -> String { get throws(DepotError) }

    subscript(plain plain: Int) -> String { get throws }

    subscript(later later: Int) -> String { get async throws }

    func store(_ item: String, in bay: Int) throws
    func sweep()
    func remove(from bay: Int) throws(DepotError) -> String
    func echo<Value: Sendable>(_ value: Value) -> Value
    func describe(_ item: @autoclosure () -> String) -> String
    func ship(_ item: String) async throws -> Int
    func relabel(_ label: inout String) async
    func mend(_ label: inout String)
}

extension Depot {
    // Sets the name on the actor, as the protocol allows.
    func rename(to name: String) {
        self.name = name
    }

    // Sets a crate on the actor, as the protocol allows.
    func put(_ item: String, at bay: Int) {
        self[bay: bay] = item
    }
}

// A depot that works.
private actor WorkingDepot: Depot {
    // `var` because the protocol lets it be set.
    var name: String
    // `var` because `store` and the subscript fill it.
    private(set) var crates: [Int: String]
    // `var` because `sweep` counts up.
    private(set) var sweeps: Int

    var sweepsMade: Int {
        sweeps
    }

    init() {
        name = ""
        crates = [:]
        sweeps = 0
    }

    subscript(bay bay: Int) -> String? {
        get { crates[bay] }
        set { crates[bay] = newValue }
    }

    subscript(typed typed: Int) -> String {
        get throws(DepotError) {
            try crate(in: typed)
        }
    }

    subscript(plain plain: Int) -> String {
        get throws {
            try crate(in: plain)
        }
    }

    subscript(later later: Int) -> String {
        get async throws {
            try crate(in: later)
        }
    }

    func store(_ item: String, in bay: Int) throws {
        crates[bay] = item
    }

    func sweep() {
        sweeps += 1
    }

    func remove(from bay: Int) throws(DepotError) -> String {
        try crate(in: bay)
    }

    func echo<Value: Sendable>(_ value: Value) -> Value {
        value
    }

    func describe(_ item: @autoclosure () -> String) -> String {
        item() + "!"
    }

    func ship(_ item: String) async throws -> Int {
        guard crates.values.contains(item) else {
            throw DepotError.empty
        }
        return crates.count
    }

    func relabel(_ label: inout String) async {
        label = label.uppercased()
    }

    func mend(_ label: inout String) {
        label += ", mended"
    }

    private func crate(in bay: Int) throws(DepotError) -> String {
        guard let item = crates[bay] else {
            throw .empty
        }
        return item
    }
}

// Reads badges, which anyone may ask without waiting for the actor.
@GenerateSpies
private protocol BadgeReader: Actor, Identifiable {
    nonisolated var id: Int { get }
    nonisolated var model: String { get }

    nonisolated subscript(floor floor: Int) -> String { get }

    nonisolated func title(of name: String) -> String
}

private actor WorkingBadgeReader: BadgeReader {
    nonisolated let id: Int
    nonisolated let model: String

    init() {
        id = 100
        model = "Reader 2"
    }

    nonisolated subscript(floor floor: Int) -> String {
        "Floor \(floor)"
    }

    nonisolated func title(of name: String) -> String {
        "Badge of \(name)"
    }
}

// Packs items of a type each app picks.
@GenerateSpies
private protocol Packing<Item>: Actor {
    associatedtype Item: Equatable

    var last: Item? { get set }

    subscript(position: Int) -> Item { get throws(DepotError) }

    func pack(_ item: Item) throws -> [Item]
    func count(of item: Item) async -> Int
    nonisolated func label(for item: Item) -> String
}

extension Packing {
    // Sets the last item on the actor, as the protocol allows.
    func keepLast(_ item: Item) {
        last = item
    }
}

private actor WorkingCrate: Packing {
    // `var` because the protocol lets it be set.
    var last: String?
    // `var` because `pack` adds to it.
    private var items: [String]

    init() {
        last = nil
        items = []
    }

    subscript(position: Int) -> String {
        get throws(DepotError) {
            guard items.indices.contains(position) else {
                throw .empty
            }
            return items[position]
        }
    }

    func pack(_ item: String) throws -> [String] {
        items.append(item)
        return items
    }

    func count(of item: String) async -> Int {
        items.filter { packed in packed == item }.count
    }

    nonisolated func label(for item: String) -> String {
        "Crate of \(item)"
    }
}

// Records lines, waiting for its actor each time.
@GenerateSpies
private protocol Registering: Actor {
    func record(_ line: String) async throws
}

private actor WorkingRegister: Registering {
    // `var` because `record` adds to it.
    private(set) var lines: [String]

    init() {
        lines = []
    }

    func record(_ line: String) async throws {
        lines.append(line)
    }
}

// The names the code that reaches an actor's fake uses.
@GenerateSpies
private protocol ActorNaming<Number>: Actor {
    associatedtype Number

    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own names are what this tests
    func add(__understudy_working: Number, __understudy_fake: Int) -> Int
}

private actor WorkingActorNaming: ActorNaming {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own names are what this tests
    func add(__understudy_working: Int, __understudy_fake: Int) -> Int {
        __understudy_working + __understudy_fake
    }
}

// Swift 6.0 and 6.1 can't declare a requirement that throws its generic parameter.
#if compiler(>=6.2)
    extension ActorSpyForwardingTests {
        @Test("An error of the actor reaches the caller as the type the caller chose")
        func genericErrorOfTheActorReachesTheCaller() async {
            let auditing = AuditingSpy(forwardingTo: WorkingAuditor())

            await #expect(throws: DepotError.empty) {
                try await auditing.audit(failingWith: DepotError.empty)
            }
            auditing.auditSpy.willThrow(DepotError.full)
            await #expect(throws: DepotError.full) {
                try await auditing.audit(failingWith: DepotError.empty)
            }
            #expect(auditing.auditSpy.callCount == 2)
        }
    }

    // Throws what the caller gives it.
    @GenerateSpies
    private protocol Auditing: Actor {
        func audit<Failure: Error>(failingWith failure: Failure) throws(Failure)
    }

    private actor WorkingAuditor: Auditing {
        func audit<Failure: Error>(failingWith failure: Failure) throws(Failure) {
            throw failure
        }
    }
#endif
