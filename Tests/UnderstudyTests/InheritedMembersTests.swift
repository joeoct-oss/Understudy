//
//  InheritedMembersTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How the spies of a child and a grandchild answer the requirements of the protocol they inherit:
/// as that protocol's own spy does, whatever each requirement takes, throws or awaits.
@Suite("Inherited requirements answer as the parent's own spy does")
struct InheritedMembersTests {
    // Swift Testing makes a new suite instance for each test, so no test shares these with another.
    private let child: BakerySpy
    private let grandchild: PatisserieSpy

    /// Each spy, as the parent protocol its requirements come from.
    private var doubles: [(double: any Cookhouse, spies: CookhouseSpy)] {
        [(child, child.cookhouseSpy), (grandchild, grandchild.cookhouseSpy)]
    }

    init() {
        child = BakerySpy(cookhouse: CookhouseSpy())
        grandchild = PatisserieSpy(bakery: BakerySpy(cookhouse: CookhouseSpy()))
    }

    @Test("A rethrows function is recorded once, and doesn't run its closure")
    func rethrowsFunctionIsRecordedOnce() {
        for (double, spies) in doubles {
            spies.eachSpy.willReturn(4)
            // `var` because the closure counts its calls.
            var visits = 0

            let count = double.each { _ in visits += 1 }

            #expect(count == 4)
            #expect(visits == 0)
            #expect(spies.eachSpy.callCount == 1)
        }
    }

    #if compiler(>=6.2)
        @Test("A generic typed throw reaches the caller as its own type")
        func genericTypedThrowKeepsItsType() {
            let double = NightInspectionSpy(inspection: InspectionSpy())
            double.auditSpy.willThrow(CookhouseError.burnt)

            #expect(throws: CookhouseError.burnt) {
                try double.audit(failingWith: CookhouseError.cold)
            }
            #expect(double.auditSpy.callCount == 1)
        }
    #endif

    @Test("A typed throw reaches the caller as its own type")
    func typedThrowKeepsItsType() {
        for (double, spies) in doubles {
            spies.bakeSpy.willThrow(CookhouseError.cold)

            do throws(CookhouseError) {
                try double.bake("bread")
                Issue.record("bake(_:) gave no error")
            } catch {
                #expect(error == .cold)
            }
            let expected = ["bread"]
            #expect(spies.bakeSpy.calls == expected)
        }
    }

    @Test("A variadic parameter is recorded with every value")
    func variadicParameterIsRecordedWhole() {
        for (double, spies) in doubles {
            double.order("flour", "eggs")

            let expected = [["flour", "eggs"]]
            #expect(spies.orderSpy.calls == expected)
        }
    }

    @Test("An autoclosure is evaluated once, and its value recorded")
    func autoclosureIsEvaluatedOnce() {
        for (double, spies) in doubles {
            // `var` because the autoclosure counts its evaluations.
            var evaluations = 0

            func dish() -> String {
                evaluations += 1
                return "soup"
            }

            double.log(dish())

            #expect(evaluations == 1)
            let expected = ["soup"]
            #expect(spies.logSpy.calls == expected)
        }
    }

    @Test("An autoclosure's error reaches the caller, and the call isn't recorded")
    func autoclosureErrorReachesTheCaller() {
        for (double, spies) in doubles {
            func measured() throws -> Int {
                throw CookhouseError.burnt
            }

            #expect(throws: CookhouseError.burnt) {
                try double.weigh(try measured())
            }
            #expect(spies.weighSpy.callCount == 0)
        }
    }

    @Test("A Sendable autoclosure is evaluated once, and its value recorded")
    func sendableAutoclosureIsEvaluatedOnce() {
        for (double, spies) in doubles {
            double.schedule("rest the dough")

            let expected = ["rest the dough"]
            #expect(spies.scheduleSpy.calls == expected)
        }
    }

    @Test("An inout argument gets what the spy leaves in it")
    func inoutArgumentIsWrittenBack() {
        for (double, spies) in doubles {
            spies.seasonSpy.willAnswerChanging { dish in dish += " with salt" }
            // `var` because the call changes it.
            var dish = "soup"

            double.season(&dish)

            #expect(dish == "soup with salt")
            #expect(spies.seasonSpy.callCount == 1)
        }
    }

    @Test("An async subscript answers and records as the parent's")
    func asyncSubscriptIsRecordedOnce() async throws {
        for (double, spies) in doubles {
            spies.subscriptSpy.willReturn("sugar")

            #expect(try await double[shelf: 2] == "sugar")
            let expected = [2]
            #expect(spies.subscriptSpy.calls == expected)
        }
    }

    @Test("A child's working fake gets the closure and the autoclosure of each unscripted call")
    func workingFakeGetsInheritedCalls() throws {
        let double = BakerySpy(cookhouse: CookhouseSpy(forwardingTo: WorkingCookhouse()))
        // `var` because the closure adds each dish it gets.
        var dishes: [String] = []

        #expect(double.each { dish in dishes.append(dish) } == 2)
        #expect(try double.weigh(3) == 6)
        #expect(double.eachSpy.callCount == 1)
        let weights = [3]
        #expect(double.weighSpy.calls == weights)
        #expect(throws: CookhouseError.burnt) {
            try double.each { _ in throw CookhouseError.burnt }
        }
        let expected = ["soup", "bread"]
        #expect(dishes == expected)
    }
}

private enum CookhouseError: Error {
    case cold
    case burnt
}

/// A parent with a requirement of each shape a child's spy has to pass on with care.
@GenerateSpies
private protocol Cookhouse {
    func each(_ visit: (String) throws -> Void) rethrows -> Int
    func bake(_ dish: String) throws(CookhouseError)
    func order(_ goods: String...)
    func log(_ message: @autoclosure () -> String)
    func weigh(_ grams: @autoclosure () throws -> Int) throws -> Int
    func schedule(_ task: @autoclosure @Sendable () -> String)
    func season(_ dish: inout String)

    subscript(shelf shelf: Int) -> String { get async throws }
}

/// Inherits `Cookhouse`.
@GenerateSpies
private protocol Bakery: Cookhouse {
    func open()
}

/// Inherits a protocol that inherits another.
@GenerateSpies
private protocol Patisserie: Bakery {
    func decorate()
}

// A cookhouse that works, with two dishes, which weighs everything with its plate.
private struct WorkingCookhouse: Cookhouse {
    func each(_ visit: (String) throws -> Void) rethrows -> Int {
        let dishes = ["soup", "bread"]
        try dishes.forEach(visit)
        return dishes.count
    }

    func bake(_: String) throws(CookhouseError) { }

    func order(_: String...) { }

    func log(_: @autoclosure () -> String) { }

    func weigh(_ grams: @autoclosure () throws -> Int) throws -> Int {
        try grams() * 2
    }

    func schedule(_: @autoclosure @Sendable () -> String) { }

    func season(_: inout String) { }

    subscript(shelf shelf: Int) -> String {
        get async throws {
            "shelf \(shelf)"
        }
    }
}

// Before Swift 6.2, a protocol can't have a function that throws its generic parameter.
#if compiler(>=6.2)
    /// Throws what its caller gives it.
    @GenerateSpies
    private protocol Inspection {
        func audit<Failure: Error>(failingWith failure: Failure) throws(Failure)
    }

    /// Inherits `Inspection`.
    @GenerateSpies
    private protocol NightInspection: Inspection {
        func lockUp()
    }
#endif
