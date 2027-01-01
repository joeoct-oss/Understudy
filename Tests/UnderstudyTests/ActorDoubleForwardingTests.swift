//
//  ActorDoubleForwardingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// An actor marked `@GenerateSpies(forwardingTo:)`: a call with no script goes to the working fake,
/// an actor or not, and every call is recorded.
@Suite("Actor doubles in front of a working fake")
struct ActorDoubleForwardingTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let vault: WorkingVault
    private let double: SpyVault

    init() {
        vault = WorkingVault()
        double = SpyVault(forwardingTo: vault, label: "Script", sum: 7)
    }

    @Test("Calls with no script reach the actor, are recorded, and never run at once with the actor's own")
    func actorDoubleForwardsToAnActor() async throws {
        await withTaskGroup(of: Void.self) { group in
            for _ in 0..<500 {
                group.addTask {
                    await double.deposit(1)
                }
                group.addTask {
                    await vault.deposit(1)
                }
            }
        }

        #expect(await vault.balance == 1000)
        #expect(double.depositSpy.callCount == 500)
        #expect(try await double.withdraw(400) == 600)
        #expect(await double.echo("key") == "key")
        #expect(double.motto(for: "Ana") == "Safe, Ana")
        #expect(try await double.audit() == 600)
    }

    @Test("A scripted answer or error comes before the actor, whose own typed error reaches the caller")
    func scriptsComeBeforeTheActor() async {
        await #expect(throws: VaultError.empty) {
            try await double.withdraw(1)
        }
        double.withdrawSpy.willThrow(VaultError.locked)
        await #expect(throws: VaultError.locked) {
            try await double.withdraw(1)
        }
        double.withdrawSpy.willForward()
        await #expect(throws: VaultError.empty) {
            try await double.withdraw(1)
        }
        #expect(double.withdrawSpy.callCount == 3)
    }

    @Test("A property stays with the double, and so does a function the actor can't get")
    func spiedPropertyOfAnActorStaysWithTheDouble() async {
        #expect(await double.label == "Script")
        #expect(await double.sum(1, 2) == 7)

        double.labelSpy.willReturn("Scripted")

        #expect(await double.label == "Scripted")
        #expect(vault.label == "Vault")
    }

    @Test("The actor keeps its usual initializer, with no fake")
    func usualInitializer() async {
        let plain = SpyVault(label: "Plain", withdraw: 1, echo: "", motto: "", audit: 2, sum: 3)

        await plain.deposit(5)

        #expect(await plain.label == "Plain")
        #expect(plain.depositSpy.callCount == 1)
    }

    @Test("In front of an ordinary protocol whose functions are async, the double awaits a Sendable class")
    func actorDoubleForwardsToASendableClass() async throws {
        let feed = WorkingFeed()
        let double = SpyFeed(forwardingTo: feed)

        #expect(try await double.headline(at: 2) == "Headline 2")
        await #expect(throws: VaultError.empty) {
            try await double.headline(at: -1)
        }
        double.headlineSpy.willReturn("Scripted")
        #expect(try await double.headline(at: 2) == "Scripted")
        #expect(double.headlineSpy.callCount == 3)
    }

    @Test("An ordinary protocol with associated types may be named with them, for a Sendable fake")
    func actorDoubleForwardsToASendableFakeWithAssociatedTypes() async throws {
        let double = SpyKiosk<String>(forwardingTo: WorkingKiosk())

        #expect(try await double.issue(of: 3) == "Issue 3")
        double.issueSpy.willReturn("Scripted")
        #expect(try await double.issue(of: 3) == "Scripted")
        #expect(double.issueSpy.callCount == 2)
    }

    @Test("A double generic over its protocol's associated type passes functions on, and keeps its properties")
    func actorDoubleWithAssociatedTypesForwards() async throws {
        let chest = WorkingChest(content: "coins")
        let double = SpyChest<String>(forwardingTo: chest, name: "Script")

        #expect(try await double.open() == "coins")
        await double.fill(with: "maps")
        #expect(await double.peek() == "maps")
        #expect(await chest.peek() == "maps")
        #expect(await double.name == "Script")
        #expect(double.openSpy.callCount == 1)
    }

    #if compiler(>=6.4)
        @Test("A subscript's get and set reach the actor, until the test scripts them")
        func subscriptsForward() async {
            let drawers = WorkingDrawers()
            let double = SpyDrawers(forwardingTo: drawers)

            await double.put("forks", in: 1)
            #expect(await double[1] == "forks")
            #expect(await drawers[1] == "forks")

            double.subscriptSpy.willReturn("Scripted")
            #expect(await double[1] == "Scripted")
        }
    #endif
}

private enum VaultError: Error, Equatable {
    case empty
    case locked
}

// Keeps money, on an actor.
private protocol Vault: Actor {
    var label: String { get }

    func deposit(_ amount: Int)
    func withdraw(_ amount: Int) throws(VaultError) -> Int
    func echo<Value: Sendable>(_ value: Value) -> Value
    nonisolated func motto(for name: String) -> String
    func audit() async throws -> Int
    func sum(_ numbers: Int...) -> Int
}

@GenerateSpies(forwardingTo: (any Vault).self)

private actor SpyVault: Vault {
    @SpiedProperty var label: String

    @Spied func deposit(_ amount: Int)
    @Spied func withdraw(_ amount: Int) throws(VaultError) -> Int
    @Spied func echo<Value: Sendable>(_ value: Value) -> Value
    @Spied nonisolated func motto(for name: String) -> String
    @Spied func audit() async throws -> Int
    @Spied func sum(_ numbers: Int...) -> Int
}

// A vault that works.
private actor WorkingVault: Vault {
    let label: String
    // `var` because `deposit` and `withdraw` change it.
    private(set) var balance: Int

    init() {
        label = "Vault"
        balance = 0
    }

    func deposit(_ amount: Int) {
        balance += amount
    }

    func withdraw(_ amount: Int) throws(VaultError) -> Int {
        guard amount <= balance else {
            throw .empty
        }
        balance -= amount
        return balance
    }

    func echo<Value: Sendable>(_ value: Value) -> Value {
        value
    }

    nonisolated func motto(for name: String) -> String {
        "Safe, \(name)"
    }

    func audit() async throws -> Int {
        balance
    }

    func sum(_ numbers: Int...) -> Int {
        numbers.reduce(0, +)
    }
}

// Gives headlines, from any type.
private protocol Feed {
    func headline(at index: Int) async throws -> String
}

@GenerateSpies(forwardingTo: (any Feed).self)

private actor SpyFeed: Feed {
    @Spied func headline(at index: Int) async throws -> String
}

// A feed that works, in a class that is safe to use from any actor.
private final class WorkingFeed: Feed, Sendable {
    func headline(at index: Int) async throws -> String {
        guard index >= 0 else {
            throw VaultError.empty
        }
        return "Headline \(index)"
    }
}

// Sells issues of any type, from any type.
private protocol Kiosk<Issue> {
    associatedtype Issue: Sendable

    func issue(of month: Int) async throws -> Issue
}

@GenerateSpies(forwardingTo: (any Kiosk<Issue>).self)

private actor SpyKiosk<Issue: Sendable>: Kiosk {
    @Spied func issue(of month: Int) async throws -> Issue
}

// A kiosk that works.
private struct WorkingKiosk: Kiosk {
    func issue(of month: Int) async throws -> String {
        "Issue \(month)"
    }
}

// Holds one thing of any type.
private protocol Chest<Content>: Actor {
    associatedtype Content: Sendable

    var name: String { get }

    func open() throws(VaultError) -> Content
    func fill(with content: Content)
    func peek() async -> Content
}

@GenerateSpies(forwardingTo: (any Chest<Content>).self)

private actor SpyChest<Content: Sendable>: Chest {
    @SpiedProperty var name: String

    @Spied func open() throws(VaultError) -> Content
    @Spied func fill(with content: Content)
    @Spied func peek() async -> Content
}

// A chest that works.
private actor WorkingChest: Chest {
    let name: String
    // `var` because `fill` replaces it.
    private var content: String

    init(content: String) {
        name = "Chest"
        self.content = content
    }

    func open() throws(VaultError) -> String {
        content
    }

    func fill(with content: String) {
        self.content = content
    }

    func peek() async -> String {
        content
    }
}

#if compiler(>=6.4)
    // Holds things by place, on an actor.
    private protocol Drawers: Actor {
        subscript(place: Int) -> String? { get set }
    }

    extension Drawers {
        // Sets a place on the actor, as the protocol allows.
        func put(_ thing: String, in place: Int) {
            self[place] = thing
        }
    }

    @GenerateSpies(forwardingTo: (any Drawers).self)

    private actor SpyDrawers: Drawers {
        subscript(place: Int) -> String? {
            @Spied get { }
            // The macro writes the set, so its empty body has no use for the new value yet.
            // swiftlint:disable:next unused_setter_value
            @Spied set { }
        }
    }

    // Drawers that work.
    private actor WorkingDrawers: Drawers {
        // `var` because the subscript's `set` fills it.
        private var things: [Int: String]

        init() {
            things = [:]
        }

        subscript(place: Int) -> String? {
            get { things[place] }
            set { things[place] = newValue }
        }
    }
#endif
