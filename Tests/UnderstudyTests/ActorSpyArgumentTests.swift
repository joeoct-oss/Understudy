//
//  ActorSpyArgumentTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The closures and the types a caller gives an actor spy, which go on to the working actor behind
/// it when Swift lets one actor hand them to another.
@Suite("Closures and types an actor spy hands to its working actor")
struct ActorSpyArgumentTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let double: WorkshopSpy<String>

    init() {
        double = WorkshopSpy<String>(forwardingTo: WorkingWorkshop())
    }

    @Test("The type a generic parameter declared Sendable or Error stands for reaches the actor")
    func genericTypesReachTheActor() async {
        #expect(await double.build(Int.self) == "Built Int")
        #expect(await double.fail(with: WorkshopError.self) == "Failed with WorkshopError")
        #expect(double.buildSpy.callCount == 1)
        #expect(double.failSpy.callCount == 1)
    }

    @Test("A type held as any of a Sendable protocol reaches the actor")
    func existentialTypesReachTheActor() async {
        #expect(await double.name(of: Int.self) == "Named Int")
        #expect(await double.decode(String.self) == "Decoded String")
        #expect(double.nameSpy.callCount == 1)
        #expect(double.decodeSpy.callCount == 1)
    }

    @Test("A Sendable closure that escapes reaches the actor, which calls it")
    func closureReachesTheActor() async {
        #expect(await double.repeated { count in count * 10 } == 30)
        #expect(double.repeatedSpy.callCount == 1)
    }

    @Test("An implicitly unwrapped answer of an associated type comes back from the actor, nil included")
    func unwrappedOptionalComesBack() async {
        let found: String? = await double.find(at: 0)
        let missing: String? = await double.find(at: 9)

        #expect(found == "Saw")
        #expect(missing == nil)
    }
}

private enum WorkshopError: Error {
    case closed
}

// One function for each kind of argument that may cross to another actor.
@GenerateSpies
private protocol Workshop<Tool>: Actor {
    associatedtype Tool: Sendable

    func build<Kind: Decodable & Sendable>(_ kind: Kind.Type) -> String
    func fail<Failure: Error>(with failure: Failure.Type) -> String
    func name(of kind: any Sendable.Type) -> String
    func decode(_ kind: any (Decodable & Sendable).Type) -> String
    func repeated(_ body: @escaping @Sendable (Int) -> Int) -> Int
    func find(at index: Int) -> Tool!
}

// A workshop that works.
private actor WorkingWorkshop: Workshop {
    func build<Kind: Decodable & Sendable>(_ kind: Kind.Type) -> String {
        "Built \(kind)"
    }

    func fail<Failure: Error>(with failure: Failure.Type) -> String {
        "Failed with \(failure)"
    }

    func name(of kind: any Sendable.Type) -> String {
        "Named \(kind)"
    }

    func decode(_ kind: any (Decodable & Sendable).Type) -> String {
        "Decoded \(kind)"
    }

    func repeated(_ body: @escaping @Sendable (Int) -> Int) -> Int {
        body(1) + body(2)
    }

    func find(at index: Int) -> String! {
        index == 0 ? "Saw" : nil
    }
}
