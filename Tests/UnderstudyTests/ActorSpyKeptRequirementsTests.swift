//
//  ActorSpyKeptRequirementsTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The requirements an actor protocol's spy can't pass on to the working actor behind it, each of
/// which answers as it does with none.
@Suite("Requirements a working actor never gets")
struct ActorSpyKeptRequirementsTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let double: ClinicSpy

    init() {
        double = ClinicSpy(
            forwardingTo: WorkingClinic(),
            waiting: 1,
            id: 2,
            visit: 3,
            read: 4,
            readLater: 5,
            open: 6,
            beds: 7,
            nurses: 8,
            sum: 9
        )
    }

    @Test("Each requirement the actor can't get answers what the initializer took, next to one it gets")
    func keptRequirementsStayWithTheSpy() async {
        // `var` because the call takes it inout.
        var name = "Ana"

        #expect(await double.patients() == 100)
        #expect(double.id == 2)
        #expect(await double.visit(then: { }) == 3)
        #expect(await double.read(as: Int.self) == 4)
        #expect(await double.readLater(as: Int.self) == 5)
        #expect(await double.open(Int.self) == 6)
        #expect(await double.beds() == 7)
        #expect(await double.nurses() == 8)
        #expect(await double.sum(1, 2) == 9)
        await double.correct(&name)
        #expect(name == "Ana")
        #expect(double.waitingSpy.value == 1)
        #expect(double.correctSpy.callCount == 1)
    }

    @Test("A requirement the actor can't get answers what the test scripts")
    func keptRequirementsTakeAScript() async {
        double.idSpy.willReturn(20)
        double.bedsSpy.willReturn(70)
        double.readSpy.willReturn(40)

        #expect(double.id == 20)
        #expect(await double.beds() == 70)
        #expect(await double.read(as: Int.self) == 40)
    }

    @Test("A static function of an actor protocol answers as usual")
    func staticFunctionIsKept() async throws {
        try await ClinicSpy.withFreshSpies {
            ClinicSpy.townSpy.willReturn("Cairo")
            #expect(ClinicSpy.town() == "Cairo")
        }
    }
}

// An actor whose name doesn't say it is one.
@globalActor
private actor Ward {
    static let shared = Ward()
}

// One requirement the actor gets, and one for each kind it can't.
@GenerateSpies
private protocol Clinic: Actor, Identifiable {
    var waiting: Int { get async }
    var id: Int { get }

    static func town() -> String

    func patients() -> Int
    func visit(then body: @Sendable () throws -> Void) rethrows -> Int
    func read<Kind: Decodable>(as kind: Kind.Type) -> Int
    func readLater<Kind: Decodable>(as kind: Kind.Type) async -> Int
    func open(_ kind: Any.Type) -> Int
    func correct(_ name: inout String)
    @MainActor func beds() -> Int
    @Ward func nurses() -> Int
    func sum(_ numbers: Int...) -> Int
}

// A clinic that works, whose answers a test tells from the ones the spy keeps.
private actor WorkingClinic: Clinic {
    let waiting: Int
    nonisolated let id: Int

    init() {
        waiting = 100
        id = 100
    }

    static func town() -> String {
        "Giza"
    }

    func patients() -> Int {
        100
    }

    func visit(then body: @Sendable () throws -> Void) rethrows -> Int {
        try body()
        return 100
    }

    func read<Kind: Decodable>(as _: Kind.Type) -> Int {
        100
    }

    func readLater<Kind: Decodable>(as _: Kind.Type) async -> Int {
        100
    }

    func open(_: Any.Type) -> Int {
        100
    }

    func correct(_ name: inout String) {
        name = "changed by the actor"
    }

    @MainActor
    func beds() -> Int {
        100
    }

    @Ward
    func nurses() -> Int {
        100
    }

    func sum(_: Int...) -> Int {
        100
    }
}
