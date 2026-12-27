//
//  ProtocolStaticForwardingShapesTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The protocols whose static members can stand in front of a working type: on a global actor, an
/// actor's, with parents or an `init`, and the static requirements that stay with the spy.
@Suite("Shapes of protocols whose static spies stand in front of a working type")
struct ProtocolStaticForwardingShapesTests {
    // Whether the statics of a child's spy and its parent's answer as they should with fresh spies
    // of both, in front of a type or not.
    private static func parentStaticsAreApart(forwarding: Bool) async throws -> Bool {
        // `var` because the fresh spies' block sets it.
        var isApart = false
        try await LanternSpy.withFreshSpies {
            try await StormLanternSpy.withFreshSpies {
                if forwarding {
                    LanternSpy.forwardStatics(to: WorkingLantern.self)
                    StormLanternSpy.forwardStatics(to: WorkingLantern.self)
                }
                await Task.yield()
                let fuel = StormLanternSpy.fuel(for: "night")
                let wind = StormLanternSpy.windLimit
                isApart =
                    fuel == (forwarding ? 5 : 0) && wind == (forwarding ? 40 : 0)
                    && LanternSpy.fuelSpy.callCount == 1 && StormLanternSpy.brand == (forwarding ? "Dietz" : "")
            }
        }
        return isApart
    }

    @Test("A main actor protocol's statics reach the type, which a test gives without await")
    func mainActorStaticsReachTheType() async throws {
        try await Workshop.CanvasSpy.withFreshSpies {
            Workshop.CanvasSpy.forwardStatics(to: WorkingCanvas.self)

            #expect(await Workshop.CanvasSpy.size(of: "icon") == 4)
            #expect(await Workshop.CanvasSpy.scale == 2)
            #expect(Workshop.CanvasSpy.sizeSpy.callCount == 1)
            #expect(Workshop.CanvasSpy.name() == "")
            #expect(await Workshop.CanvasSpy.pixels() == 0)
        }
    }

    @Test("An actor protocol's statics reach the type")
    func actorProtocolStaticsReachTheType() async throws {
        try await VaultSpy.withFreshSpies {
            VaultSpy.forwardStatics(to: WorkingVault.self)

            #expect(VaultSpy.capacity() == 12)
            #expect(await VaultSpy.audit() == "audited")
            #expect(await VaultSpy.label() == "vault")
            #expect(VaultSpy.kind == "steel")
            #expect(await VaultSpy().count() == 0)
            #expect(VaultSpy.capacitySpy.callCount == 1)
        }
    }

    @Test("A parent's statics, called on the child's spy, reach the type the parent's spy was given")
    func parentStaticsReachTheTypeThroughTheChild() async throws {
        try await withThrowingTaskGroup(of: Bool.self) { group in
            for index in 0..<100 {
                group.addTask {
                    try await Self.parentStaticsAreApart(forwarding: index.isMultiple(of: 2))
                }
            }
            for try await isApart in group {
                #expect(isApart)
            }
        }
    }

    @Test("A protocol with an init passes its static functions on, and its init still makes the double")
    func initSpyIsNotForwarded() async throws {
        try await EngineSpy.withFreshSpies {
            EngineSpy.forwardStatics(to: WorkingEngine.self)

            let engine = EngineSpy(name: "V8")

            #expect(EngineSpy.cylinders(of: "V8") == 8)
            #expect(engine.power() == 0)
            let expected = ["V8"]
            #expect(EngineSpy.initSpy.calls == expected)
        }
    }

    @Test("Statics marked deprecated, on an actor, overloaded or beside a standard library parent reach the type")
    @available(*, deprecated)
    func otherStaticShapesForward() async throws {
        try await Workshop.PaletteSpy.withFreshSpies {
            Workshop.PaletteSpy.forwardStatics(to: WorkingPalette.self)

            #expect(Workshop.PaletteSpy.mix("red", with: "blue") == "red and blue")
            #expect(Workshop.PaletteSpy.mix("red", over: 2) == "red over 2")
            #expect(await Workshop.PaletteSpy.shown() == "shown")
            #expect(Workshop.PaletteSpy.`default`() == "white")
            #expect(Workshop.PaletteSpy.isPaint("red"))
            #expect(Workshop.PaletteSpy.mixWithSpy.callCount == 1)
        }
    }

    @Test("A requirement with the name of the macro's own property, and one with its parameters, reach the type")
    func macrosOwnNamesReachTheType() async throws {
        try await CuratorSpy.withFreshSpies {
            CuratorSpy.forwardStatics(to: WorkingCurator.self)

            #expect(CuratorSpy.__understudy_fakeType == 3)
            #expect(CuratorSpy.read(1, statics: 2, type: 3) == 6)
        }
    }

    @Test("Statics the type can't get answer from the spy after forwardStatics, and take a script")
    func keptStaticsStayWithTheSpy() async throws {
        try await Workshop.PressureGaugeSpy.withFreshSpies {
            Workshop.PressureGaugeSpy.forwardStatics(to: WorkingPressureGauge.self)

            #expect(Workshop.PressureGaugeSpy.reading() == 100)
            #expect(Workshop.PressureGaugeSpy.sum(1, 2) == 0)
            #expect(Workshop.PressureGaugeSpy.log("full") == 0)
            #expect(Workshop.PressureGaugeSpy.level == 0)
            #expect(Workshop.PressureGaugeSpy.size == 0)
            #expect(Workshop.PressureGaugeSpy.recent == 0)
            #expect(!Workshop.PressureGaugeSpy.matches(ObjectIdentifier(WorkingPressureGauge())))

            Workshop.PressureGaugeSpy.sumSpy.willReturn(7)
            #expect(Workshop.PressureGaugeSpy.sum(1, 2) == 7)
        }
    }

    @Test("A child that names the ID its parent has keeps those functions, and passes the others on")
    func inheritedIdentityStaysWithTheSpy() async throws {
        try await Workshop.LedgerSpy.withFreshSpies {
            Workshop.LedgerSpy.forwardStatics(to: WorkingLedger.self)
            let ledger = WorkingLedger()
            let double = Workshop.LedgerSpy(forwardingTo: ledger, numbered: NumberedSpy(forwardingTo: ledger))
            let identity = ObjectIdentifier(ledger)

            #expect(Workshop.LedgerSpy.pages() == 90)
            #expect(!Workshop.LedgerSpy.accepts(identity))
            #expect(double.lines() == 30)
            #expect(!double.holds(identity))
        }
    }

    @Test("A child's functions with a generic parameter of their own named ID are passed on")
    func ownGenericNamedIdentityReachesTheType() async throws {
        try await FancySpy.withFreshSpies {
            FancySpy.forwardStatics(to: WorkingFancy.self)
            let double = FancySpy(forwardingTo: WorkingFancy(), plain: PlainSpy())

            #expect(FancySpy.knows("gold"))
            #expect(double.holds("gold"))
            #expect(FancySpy.knowsSpy.callCount == 1)
        }
    }

    @Test("A child that names a type of the test's own called ID keeps those functions, and takes a script")
    func ownTypeNamedIdentityStaysWithTheSpy() async throws {
        try await Depot.CrateSpy.withFreshSpies {
            Depot.CrateSpy.forwardStatics(to: WorkingCrate.self)
            let double = Depot.CrateSpy(forwardingTo: WorkingCrate(), plain: PlainSpy())
            let label = Depot.ID(number: 4)

            #expect(Depot.CrateSpy.capacity() == 12)
            #expect(!Depot.CrateSpy.accepts(label))
            #expect(double.contents() == 5)
            #expect(!double.holds(label))

            Depot.CrateSpy.acceptsSpy.willReturn(true)
            double.holdsSpy.willReturn(true)
            #expect(Depot.CrateSpy.accepts(label))
            #expect(double.holds(label))
        }
    }

    @Test("The spy's fake for an instance and its type for the statics are apart")
    func instanceAndStaticForwardingAreSeparate() async throws {
        try await PlainSpy.withFreshSpies {
            let double = PlainSpy(forwardingTo: WorkingPlain())
            #expect(double.weight() == 3)
            #expect(PlainSpy.unit() == "")

            PlainSpy.forwardStatics(to: WorkingPlain.self)
            #expect(PlainSpy.unit() == "kilogram")
            #expect(PlainSpy().weight() == 0)
        }
    }
}

@globalActor
private actor Studio {
    static let shared = Studio()
}

@MainActor
private enum WorkingCanvas: Workshop.Canvas {
    static let scale = 2

    static func size(of name: String) -> Int {
        name.count
    }

    nonisolated static func name() -> String {
        "canvas"
    }

    @Studio
    static func pixels() -> Int {
        100
    }
}

@GenerateSpies
private protocol Vault: Actor {
    static var kind: String { get }

    static func capacity() -> Int
    static func audit() async -> String
    @MainActor static func label() -> String

    func count() -> Int
}

private actor WorkingVault: Vault {
    static let kind = "steel"

    static func capacity() -> Int {
        12
    }

    static func audit() async -> String {
        await Task.yield()
        return "audited"
    }

    @MainActor
    static func label() -> String {
        "vault"
    }

    func count() -> Int {
        1
    }
}

@GenerateSpies
private protocol Lantern {
    static var brand: String { get }

    static func fuel(for time: String) -> Int
}

@GenerateSpies
private protocol StormLantern: Lantern {
    static var windLimit: Int { get }
}

private enum WorkingLantern: StormLantern {
    static let brand = "Dietz"
    static let windLimit = 40

    static func fuel(for time: String) -> Int {
        time.count
    }
}

@GenerateSpies
private protocol Engine {
    init(name: String)

    static func cylinders(of name: String) -> Int

    func power() -> Int
}

private struct WorkingEngine: Engine {
    init(name _: String) { }

    static func cylinders(of _: String) -> Int {
        8
    }

    func power() -> Int {
        300
    }
}

// Protocols inside a type, whose spies these are.
private enum Workshop {
    // On the main actor, with one static requirement anyone can call and one on an actor whose name
    // doesn't say it is one.
    @MainActor
    @GenerateSpies
    protocol Canvas {
        static var scale: Int { get }

        static func size(of name: String) -> Int
        nonisolated static func name() -> String
        @Studio static func pixels() -> Int
    }

    // `reading`, which a spy passes on, and one of each shape it can't.
    @GenerateSpies
    protocol PressureGauge: Identifiable {
        static var level: Int { get async }
        static var size: Int { get throws }
        @available(macOS 13, *) static var recent: Int { get }

        static func reading() -> Int
        static func sum(_ numbers: Int...) -> Int
        static func log(_ message: @autoclosure @Sendable () -> String) -> Int
        static func matches(_ other: ID) -> Bool
    }

    // Identifiable through its parent, which the macro can't see.
    @GenerateSpies
    protocol Ledger: Numbered {
        static func pages() -> Int
        static func accepts(_ other: ID) -> Bool

        func lines() -> Int
        func holds(_ other: ID) -> Bool
    }

    // Hashable, with overloads, a keyword's name, an attribute and a function on an actor.
    @GenerateSpies
    protocol Palette: Hashable {
        static func mix(_ color: String, with other: String) -> String
        static func mix(_ color: String, over layers: Int) -> String
        static func `default`() -> String
        @MainActor static func shown() -> String
        @available(*, deprecated, message: "Look at the label")
        static func isPaint(_ name: String) -> Bool
    }
}

private struct WorkingPalette: Workshop.Palette {
    static func mix(_ color: String, with other: String) -> String {
        "\(color) and \(other)"
    }

    static func mix(_ color: String, over layers: Int) -> String {
        "\(color) over \(layers)"
    }

    static func `default`() -> String {
        "white"
    }

    @MainActor
    static func shown() -> String {
        "shown"
    }

    static func isPaint(_: String) -> Bool {
        true
    }
}

// The names the macro uses for its own property and in what it writes.
@GenerateSpies
private protocol Curator {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    static var __understudy_fakeType: Int { get }

    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    static func read(_ Understudy: Int, statics: Int, type: Int) -> Int
}

private enum WorkingCurator: Curator {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the macro's own name is what this tests
    static let __understudy_fakeType = 3

    static func read(_ first: Int, statics: Int, type: Int) -> Int {
        first + statics + type
    }
}

// A gauge that works, whose answers a test tells from the ones the spy keeps.
private final class WorkingPressureGauge: Workshop.PressureGauge {
    static let level = 100
    static let size = 100
    static let recent = 100

    static func reading() -> Int {
        100
    }

    static func sum(_: Int...) -> Int {
        100
    }

    static func log(_: @autoclosure @Sendable () -> String) -> Int {
        100
    }

    static func matches(_: ObjectIdentifier) -> Bool {
        true
    }
}

@GenerateSpies
private protocol Numbered: Identifiable {
    func number() -> Int
}

private final class WorkingLedger: Workshop.Ledger {
    static func pages() -> Int {
        90
    }

    static func accepts(_: ObjectIdentifier) -> Bool {
        true
    }

    func number() -> Int {
        1
    }

    func lines() -> Int {
        30
    }

    func holds(_: ObjectIdentifier) -> Bool {
        true
    }
}

@GenerateSpies
private protocol Plain {
    static func unit() -> String

    func weight() -> Int
}

private struct WorkingPlain: Plain {
    static func unit() -> String {
        "kilogram"
    }

    func weight() -> Int {
        3
    }
}

@GenerateSpies
private protocol Fancy: Plain {
    static func knows<ID: Sendable>(_ value: ID) -> Bool

    func holds<ID: Sendable>(_ value: ID) -> Bool
}

private struct WorkingFancy: Fancy {
    static func unit() -> String {
        "carat"
    }

    static func knows<ID: Sendable>(_: ID) -> Bool {
        true
    }

    func weight() -> Int {
        3
    }

    func holds<ID: Sendable>(_: ID) -> Bool {
        true
    }
}

// `ID` is a type of its own here, which a macro can't tell from the one a parent may have.
private enum Depot {
    // swiftlint:disable:next type_name - a type with this very name is what this tests
    struct ID {
        let number: Int
    }

    @GenerateSpies
    protocol Crate: Plain {
        static func capacity() -> Int
        static func accepts(_ label: ID) -> Bool

        func contents() -> Int
        func holds(_ label: ID) -> Bool
    }
}

private struct WorkingCrate: Depot.Crate {
    static func unit() -> String {
        "kilogram"
    }

    static func capacity() -> Int {
        12
    }

    static func accepts(_: Depot.ID) -> Bool {
        true
    }

    func weight() -> Int {
        3
    }

    func contents() -> Int {
        5
    }

    func holds(_: Depot.ID) -> Bool {
        true
    }
}
