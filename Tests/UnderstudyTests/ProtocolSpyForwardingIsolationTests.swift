//
//  ProtocolSpyForwardingIsolationTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The protocols on a global actor whose spies stand in front of a working fake: a requirement on
/// the protocol's own actor reaches the fake, and one that leaves that actor never does.
@Suite("Global actors and spies in front of a working fake")
struct ProtocolSpyForwardingIsolationTests {
    @MainActor
    @Test("A requirement on another global actor, whatever the actor's name, keeps its own answer")
    func otherActorIsKept() async {
        let double = House.HallSpy(forwardingTo: WorkingHall())

        #expect(double.guests() == 100)
        #expect(await double.plants() == 0)
        #expect(await double.tools() == 0)
        #expect(double.address() == "")
        #expect(double.toolsSpy.callCount == 1)

        double.plantsSpy.willReturn(3)
        double.toolsSpy.willReturn(4)
        #expect(await double.plants() == 3)
        #expect(await double.tools() == 4)
    }

    @Shed
    @Test("A protocol on an actor whose name doesn't end in Actor calls the fake on that actor")
    func protocolOnAnActorOfAnyNameForwards() {
        let double = House.ToolRackSpy(forwardingTo: WorkingToolRack())

        #expect(double.hammers() == 100)
        #expect(double.label() == "")
        #expect(double.hammersSpy.callCount == 1)
    }

    @MainActor
    @Test("The id of an Identifiable protocol on the main actor is the one the initializer took")
    func identityOnTheMainActorIsKept() {
        let double = House.DoorSpy(forwardingTo: WorkingDoor(), id: "front")

        #expect(double.id == "front")
        #expect(double.knocks() == 100)
    }
}

// An actor a macro can tell from its name.
@globalActor
private actor GardenActor {
    static let shared = GardenActor()
}

// An actor whose name doesn't say so.
@globalActor
private actor Shed {
    static let shared = Shed()
}

// Protocols declared inside another type: next to one at the top of a file, the macro also writes
// an extension that can't hold a requirement that leaves the protocol's actor.
private enum House {
    // What is in the hall, and one requirement for each way to leave the main actor.
    @MainActor
    @GenerateSpies
    protocol Hall {
        func guests() -> Int
        @GardenActor func plants() async -> Int
        @Shed func tools() async -> Int
        nonisolated func address() -> String
    }

    // The tools that hang in the shed.
    @Shed
    @GenerateSpies
    protocol ToolRack {
        func hammers() -> Int
        nonisolated func label() -> String
    }

    // A door. `Identifiable` reads its `id` from any actor.
    @MainActor
    @GenerateSpies
    protocol Door: Identifiable {
        nonisolated var id: String { get }

        func knocks() -> Int
    }
}

// A hall that works, whose answers a test tells from the ones the spy keeps.
@MainActor
private final class WorkingHall: House.Hall {
    func guests() -> Int {
        100
    }

    @GardenActor
    func plants() async -> Int {
        100
    }

    @Shed
    func tools() async -> Int {
        100
    }

    nonisolated func address() -> String {
        "Harbour Street"
    }
}

// A rack that works.
@Shed
private final class WorkingToolRack: House.ToolRack {
    func hammers() -> Int {
        100
    }

    nonisolated func label() -> String {
        "tools"
    }
}

// A door that works.
@MainActor
private final class WorkingDoor: House.Door {
    nonisolated var id: String {
        "back"
    }

    func knocks() -> Int {
        100
    }
}
