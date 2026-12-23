//
//  GenericInoutParameterTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// Doubles of functions that take a generic parameter `inout`: the spy records it as `any` of its
/// constraint, so an answer changes it as that, and the body writes it back as the caller's type.
@Suite("Doubles of functions with generic inout parameters")
struct GenericInoutParameterTests {
    // Exit tests exist from Swift 6.2, on the platforms that can start a process. The Swift 5
    // language mode, which `swift(>=)` reads as 5, can't pass the key path below as `Sendable`.
    #if swift(>=6.2) && (os(macOS) || os(Linux))
        /// What the exit test reads of the process it starts.
        private static let standardError: [any PartialKeyPath<ExitTest.Result> & Sendable] = [\.standardErrorContent]
    #endif

    @Test("A generic argument is recorded erased and written back as the caller's type")
    func inoutGenericIsRecordedErased() {
        let shelf = ShelfSpy(label: Book(title: "answer"))
        let spyShelf = SpyShelf(label: Book(title: "answer"))
        for (swapSpy, labelSpy, double) in [
            (shelf.swapSpy, shelf.labelSpy, shelf as any Shelf), (spyShelf.swapSpy, spyShelf.labelSpy, spyShelf),
        ] {
            swapSpy.willAnswerChanging { value in value = 2 }
            labelSpy.willAnswerChanging { input in
                input.item = Book(title: input.item.title + " \(input.count)")
                return input.item
            }
            // `var` because the call takes it `inout`.
            var (number, book) = (1, Book(title: "Volume"))

            double.swap(&number)
            let labelled = double.label(&book, count: 3)

            #expect(number == 2)
            #expect(swapSpy.lastCall as? Int == 1)
            #expect(book.title == "Volume 3")
            #expect(labelled.title == "Volume 3")
            #expect(labelSpy.lastCall?.item.title == "Volume")
        }
    }

    @Test("Arguments named like the generated body's own variables are written back too")
    func generatedNamesAreFreeToUse() {
        let trader = TraderSpy()
        let spyTrader = SpyTrader()
        for (tradeSpy, double) in [(trader.tradeSpy, trader as any Trader), (spyTrader.tradeSpy, spyTrader)] {
            tradeSpy.willAnswerChanging { input in
                input.__understudy_input = 3
                input.__understudy_written = "changed"
            }
            // `var` because the call takes it `inout`.
            var (number, text) = (1, "passed")

            double.trade(&number, for: &text)

            #expect(number == 3)
            #expect(text == "changed")
        }
    }

    @Test("Every container of a generic parameter is written back, and stays as passed with a plain answer")
    func containersOfGenericsAreWrittenBack() {
        let first = Book(title: "first")
        let second = Book(title: "second")
        let shelf = ShelfSpy(label: first)
        let spyShelf = SpyShelf(label: first)
        for (refillSpy, double) in [(shelf.refillSpy, shelf as any Shelf), (spyShelf.refillSpy, spyShelf)] {
            // `var` because the call takes it `inout`.
            var (list, spare, named, unique, kind) = ([first], Book?.none, ["one": first], Set([first]), Book.self)

            double.refill(&list, &spare, &named, &unique, as: &kind)

            let unchangedList = [first]
            #expect(list == unchangedList)
            #expect(spare == nil)

            refillSpy.willAnswerChanging { input in
                input.list.append(second)
                input.spare = second
                input.named["two"] = second
                input.unique.insert(second)
                input.kind = Book.self
            }
            double.refill(&list, &spare, &named, &unique, as: &kind)

            let expectedList = [first, second]
            let expectedNames = ["one": first, "two": second]
            let expectedBooks: Set = [first, second]
            #expect(list == expectedList)
            #expect(spare == second)
            #expect(named == expectedNames)
            #expect(unique == expectedBooks)
            #expect(kind == Book.self)
        }
    }

    @Test("A protocol's spy writes back a set whose element's constraint names another generic parameter")
    func constrainedSetIsWrittenBack() {
        let crate = CrateSpy()
        crate.packSpy.willAnswerChanging { input in input.items.insert(Parcel(content: 2)) }
        // `var` because the call takes it `inout`.
        var parcels: Set = [Parcel(content: 1)]

        crate.pack(&parcels, with: 2)

        let expectedParcels: Set = [Parcel(content: 1), Parcel(content: 2)]
        #expect(parcels == expectedParcels)
    }

    #if swift(>=6.2) && (os(macOS) || os(Linux))
        @Test("A changed value of another type stops the test, naming the spy, the argument and both types")
        func wrongTypeStopsTheTest() async throws {
            let result = await #expect(processExitsWith: .failure, observing: Self.standardError) {
                let shelf = ShelfSpy(label: Book(title: "answer"))
                shelf.swapSpy.willAnswerChanging { value in value = "two" }
                // `var` because the call takes it `inout`.
                var number = 1
                shelf.swap(&number)
            }

            let output = String(bytes: try #require(result).standardErrorContent, encoding: .utf8) ?? ""
            #expect(output.contains("@GenerateSpies: swapSpy changed 'value' to String, not Int"))
        }
    #endif
}

private protocol Tag {
    var title: String { get }
}

private struct Book: Tag, Hashable {
    let title: String
}

@GenerateSpies
private protocol Shelf {
    func swap<Value>(_ value: inout Value)
    func label<Item: Tag>(_ item: inout Item, count: Int) -> Item
    func refill<Item: Tag & Hashable>(
        _ list: inout [Item],
        _ spare: inout Item?,
        _ named: inout [String: Item],
        _ unique: inout Set<Item>,
        as kind: inout Item.Type
    )
}

@GenerateSpies
private final class SpyShelf: Shelf {
    @Spied func swap<Value>(_ value: inout Value)
    @Spied func label<Item: Tag>(_ item: inout Item, count: Int) -> Item
    @Spied func refill<Item: Tag & Hashable>(
        _ list: inout [Item],
        _ spare: inout Item?,
        _ named: inout [String: Item],
        _ unique: inout Set<Item>,
        as kind: inout Item.Type
    )
}

@GenerateSpies
private protocol Trader {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the names of the generated body are under test
    func trade<Value>(_ __understudy_input: inout Int, for __understudy_written: inout Value)
}

@GenerateSpies
private final class SpyTrader: Trader {
    // swift-format-ignore: AlwaysUseLowerCamelCase
    // swiftlint:disable:next identifier_name - the names of the generated body are under test
    @Spied func trade<Value>(_ __understudy_input: inout Int, for __understudy_written: inout Value)
}

private protocol Wrapped<Content>: Hashable {
    associatedtype Content
    var content: Content { get }
}

private struct Parcel: Wrapped {
    let content: Int
}

@GenerateSpies
private protocol Crate {
    func pack<Value, Item: Wrapped<Value>>(_ items: inout Set<Item>, with value: Value)
}
