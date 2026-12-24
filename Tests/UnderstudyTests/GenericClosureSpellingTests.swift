//
//  GenericClosureSpellingTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// Doubles of functions that take a closure over their generic parameter, for the ways such a
/// closure can be written: in parentheses, in an array, under a name the spy uses, or left out.
@Suite("Ways to write a closure over a generic parameter")
struct GenericClosureSpellingTests {
    private let board: SwitchboardSpy
    private let spyBoard: SpySwitchboard

    init() {
        self.board = SwitchboardSpy()
        self.spyBoard = SpySwitchboard()
    }

    @Test("A closure in parentheses is recorded as the closure and can be called")
    func closureInParenthesesIsRecorded() throws {
        for (tapSpy, double) in [(board.tapSpy, board as any Switchboard), (spyBoard.tapSpy, spyBoard)] {
            let received = Received<String>()
            double.tap({ (value: Int) in received.add("show \(value)") }, { value in received.add("done \(value)") })

            let handlers = try #require(tapSpy.lastCall)
            handlers.show(1)
            handlers.done(2)

            let expected = ["show 1", "done 2"]
            #expect(received.values == expected)
        }
    }

    @Test("A recorded handler calls the caller's even when it has the name the spy gives an argument")
    func handlerNamedLikeTheSpysArgument() throws {
        for (offerSpy, handSpy, double) in [
            (board.offerSpy, board.handSpy, board as any Switchboard),
            (spyBoard.offerSpy, spyBoard.handSpy, spyBoard),
        ] {
            let received = Received<Int>()
            double.offer { (value: Int) in received.add(value) }
            double.hand { (value: Int) in received.add(value) }

            let offered = try #require(offerSpy.lastCall)
            offered(1)
            let handed = try #require(handSpy.lastCall)
            handed(2)

            let expected = [1, 2]
            #expect(received.values == expected)
        }
    }

    @Test("Every closure in an array is recorded and reaches the caller's")
    func closuresInAnArrayAreRecorded() throws {
        for (collectSpy, double) in [
            (board.collectSpy, board as any Switchboard), (spyBoard.collectSpy, spyBoard),
        ] {
            let received = Received<String>()
            let first = { (value: Int) in received.add("first \(value)") }
            let second = { (value: Int) in received.add("second \(value)") }
            let steps = [first, second]
            double.collect(steps)

            for step in try #require(collectSpy.lastCall) {
                step(1)
            }

            let expected = ["first 1", "second 1"]
            #expect(received.values == expected)
        }
    }

    @Test("A container a recorded closure gives reaches the test")
    func closureGivesContainers() throws {
        for (packSpy, double) in [(board.packSpy, board as any Switchboard), (spyBoard.packSpy, spyBoard)] {
            double.pack({ [1, 2] }, { ["three": 3] }, { [4] }, { .success(5) })

            let call = try #require(packSpy.lastCall)
            let list = [1, 2]
            let named = ["three": 3]
            let unique: Set<AnyHashable> = [4]
            #expect(call.list() as? [Int] == list)
            #expect(call.named() as? [String: Int] == named)
            #expect(call.unique() == unique)
            #expect(try call.result().get() as? Int == 5)
        }
    }

    @Test("A rethrows function's throwing closure over the generic parameter is left out, and isn't called")
    func rethrownClosureIsLeftOut() {
        for (visitSpy, double) in [(board.visitSpy, board as any Switchboard), (spyBoard.visitSpy, spyBoard)] {
            let received = Received<Int>()
            let values = [1, 2]
            double.visit(values) { value in received.add(value) }

            #expect(visitSpy.lastCall as? [Int] == values)
            #expect(received.values.isEmpty)
        }
    }
}

@GenerateSpies
private protocol Switchboard {
    func tap<Value>(_ show: @escaping ((Value) -> Void), _ done: @escaping (_: (Value) -> Void))
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the name of the generated argument is under test
    func offer<Value>(_ __understudy_argument0: @escaping (Value) -> Void)
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the name of the generated argument is under test
    func hand<Value>(_ `__understudy_argument0`: @escaping (Value) -> Void)
    func collect<Value>(_ steps: [(Value) -> Void])
    func pack<Value: Hashable>(
        _ list: @escaping () -> [Value],
        _ named: @escaping () -> [String: Value],
        _ unique: @escaping () -> Set<Value>,
        _ result: @escaping () -> Result<Value, any Error>
    )
    func visit<Value>(_ values: [Value], _ body: (Value) throws -> Void) rethrows
}

@GenerateSpies
private final class SpySwitchboard: Switchboard {
    @Spied func tap<Value>(_ show: @escaping ((Value) -> Void), _ done: @escaping (_: (Value) -> Void))
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the name of the generated argument is under test
    @Spied func offer<Value>(_ __understudy_argument0: @escaping (Value) -> Void)
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the name of the generated argument is under test
    @Spied func hand<Value>(_ `__understudy_argument0`: @escaping (Value) -> Void)
    @Spied func collect<Value>(_ steps: [(Value) -> Void])
    @Spied func pack<Value: Hashable>(
        _ list: @escaping () -> [Value],
        _ named: @escaping () -> [String: Value],
        _ unique: @escaping () -> Set<Value>,
        _ result: @escaping () -> Result<Value, any Error>
    )
    @Spied func visit<Value>(_ values: [Value], _ body: (Value) throws -> Void) rethrows
}
