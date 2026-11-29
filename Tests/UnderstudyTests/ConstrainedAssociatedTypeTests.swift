//
//  ConstrainedAssociatedTypeTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// The spy `@GenerateSpies` writes next to a protocol whose associated types have `where` clauses:
/// the spy keeps each clause, so it builds, answers and records like any generic spy, and a
/// generic function that takes the protocol takes the spy.
@Suite("Protocol spies for associated types with where clauses")
struct ConstrainedAssociatedTypeTests {
    @Test("A spy keeps an associated type's where clause and the protocol's, and answers and records")
    func spyKeepsEveryWhereClause() async throws {
        let emptyPage: [Post] = []
        let page = [Post(title: "Hello"), Post(title: "Again")]
        let feed = FeedSpy<[Post], String>(page: emptyPage)
        feed.pageSpy.willReturn(page)

        let title = try await firstTitle(in: feed, after: "start")

        let expectedCursors = ["start"]
        #expect(title == "Hello")
        #expect(feed.pageSpy.calls == expectedCursors)
    }

    @Test("A constraint or a clause written with Self.Item reaches the spy as Item")
    func selfMemberInAClauseReachesTheSpy() {
        let scriptedTags: Set = ["lamp"]
        let scriptedGroups = ["kitchen"]
        let catalog = CatalogSpy<String, Set<String>, [String]>(tags: scriptedTags, groups: scriptedGroups)

        let tags = catalog.tags(for: "desk")

        let expectedItems = ["desk"]
        #expect(tags == scriptedTags)
        #expect(catalog.groups() == scriptedGroups)
        #expect(catalog.tagsSpy.calls == expectedItems)
    }

    @Test("An associated type fixed to one type is that type in the spy, which takes no parameter for it")
    func fixedAssociatedTypeIsATypealias() {
        let register = RegisterSpy<Entry>()
        register.entrySpy.willReturn(Entry(id: 3, note: "paid"))

        let entry = register.entry(id: 3)
        register.record(Entry(id: 4, note: "sent"))

        let identifier: RegisterSpy<Entry>.EntryID = 3
        let expectedIDs = [identifier]
        #expect(entry?.note == "paid")
        #expect(register.entrySpy.calls == expectedIDs)
        #expect(register.recordSpy.lastCall?.id == 4)
    }

    @Test("A spy builds and answers for each way a clause fixes an associated type, or keeps it generic")
    func everyFixedShapeBuildsAndAnswers() {
        let box = [[1, 2]]
        let table: [Int?] = [7, nil]
        let bases = ["desk"]
        let pair = PairSpy<String>(pair: "right", count: 2)
        let shelf = ShelfSpy<[[Int]]>(box: box)
        let lookup = LookupSpy<[Int?]>(table: table)
        let nest = NestSpy<[String], String>()
        nest.firstSpy.willReturn("lamp")

        let right: PairSpy<String>.Right = pair.pair("left")
        let item: ShelfSpy<[[Int]]>.Item? = shelf.first()

        #expect(right == "right")
        #expect(pair.count() == 2)
        #expect(shelf.box() == box)
        #expect(item == nil)
        #expect(lookup.table() == table)
        #expect(nest.first(of: bases) == "lamp")
    }

    // The first post's title of the page after `cursor`, through any feed of posts, so the test
    // shows the spy meets the protocol's clauses where a generic function asks for them.
    private func firstTitle<SomeFeed: Feed>(in feed: SomeFeed, after cursor: SomeFeed.Cursor) async throws -> String? {
        try await feed.page(after: cursor).first { post in !post.title.isEmpty }?.title
    }
}

/// A post a feed pages through.
private struct Post {
    let title: String
}

/// An entry a register records.
///
/// Conformances:
/// - `Identifiable`, which the register asks its entries for, with an `Int` id.
/// - `Sendable`, since the register is.
private struct Entry: Identifiable, Sendable {
    let id: Int
    let note: String
}

/// Pages through posts: a clause on the protocol, an associated type's own clause with a
/// same-type requirement on its element, and another with a conformance.
///
/// Constraints:
/// - `Cursor: Hashable`, a clause on the protocol, which the spy must keep as its own.
/// - `Page: Sequence`, an inherited constraint, so a page can be read as posts.
/// - `Page.Element == Post`, a same-type requirement on a member, which the spy must keep.
/// - `Cursor: Sendable`, a conformance in an associated type's own clause, which the spy must
///   keep next to the protocol's.
@GenerateSpies
private protocol Feed where Cursor: Hashable {
    associatedtype Page: Sequence where Page.Element == Post
    associatedtype Cursor where Cursor: Sendable

    func page(after cursor: Cursor?) async throws -> Page
}

/// Tags items: a clause on the protocol, and a constraint and a clause that name associated types
/// as `Self.Item` and `Self.Tags.Element`.
///
/// Constraints:
/// - `Self.Item: Hashable`, a clause on the protocol, which the spy must keep as its own.
/// - `Tags: Collection<Self.Item>`, a constraint written with `Self.`, which the spy must keep as
///   `Collection<Item>`.
/// - `Groups.Element == Self.Tags.Element`, a clause written with `Self.` on a member of another
///   associated type, which the spy must keep as `Tags.Element`.
@GenerateSpies
private protocol Catalog where Self.Item: Hashable {
    associatedtype Item
    associatedtype Tags: Collection<Self.Item>
    associatedtype Groups: Collection where Groups.Element == Self.Tags.Element

    func tags(for item: Item) -> Tags
    func groups() -> Groups
}

/// Records entries by id: `EntryID` is fixed to `Int`, and other clauses name it, one of them
/// with nothing generic left once it is `Int`.
///
/// Constraints:
/// - `Sendable`, so the spy's generic parameters must be `Sendable` too.
/// - `EntryID: Hashable` and `EntryID == Int`, which fix `EntryID` to a type that meets its
///   constraint, so the spy declares a `typealias` for it.
/// - `Entry: Identifiable` and `Entry.ID == EntryID`, which the spy must keep with `EntryID`
///   written as `Int`.
/// - `EntryID: Equatable`, which names nothing generic once `EntryID` is `Int`, so the spy leaves
///   it out.
@GenerateSpies
private protocol Register: Sendable {
    associatedtype EntryID: Hashable where EntryID == Int
    associatedtype Entry: Identifiable where Entry.ID == EntryID, EntryID: Equatable

    func entry(id: EntryID) -> Entry?
    func record(_ entry: Entry)
}

/// Pairs values: `Right` is fixed to `Left`, so its `Equatable` constraint reaches `Left`, and
/// `Count` to `Int`, written on the right.
///
/// Constraints:
/// - `Right: Equatable` and `Right == Left`, which fix `Right` to `Left`, so the spy must ask
///   `Left` to be `Equatable`.
/// - `Int == Count`, which fixes `Count` with the type written first.
@GenerateSpies
private protocol Pair {
    associatedtype Left
    associatedtype Right: Equatable where Right == Left
    associatedtype Count where Int == Count

    func pair(_ left: Left) -> Right
    func count() -> Count
}

/// Keeps a box of labels: `Base` and `Label` are fixed after a clause names them, which fixes
/// `Item` too.
///
/// Constraints:
/// - `Item == Base.Element`, which fixes `Item` only once `Base` is fixed.
/// - `Base: Sequence`, `Base == Label` and `Label == [Int]`, which fix `Base` and `Label` to
///   `[Int]` in a clause read after the one that names them.
/// - `Box: Collection`, `Box.Element == Label` and `Box.Index == Int`, which the spy must keep
///   with `Label` written as `[Int]`.
@GenerateSpies
private protocol Shelf {
    associatedtype Item where Item == Base.Element
    associatedtype Base: Sequence where Base == Label, Label == [Int]
    associatedtype Label
    associatedtype Box: Collection where Box.Element == Label, Box.Index == Int

    func box() -> Box
    func first() -> Item?
}

/// Looks keys up: `Key` is fixed to an optional, which the spy's clause writes in parentheses.
///
/// Constraints:
/// - `Key == Int?`, which fixes `Key` to an optional.
/// - `Table: Collection` and `Table.Element == Key`, which the spy must keep as
///   `Table.Element == (Int?)`.
@GenerateSpies
private protocol Lookup {
    associatedtype Key where Key == Int?
    associatedtype Table: Collection where Table.Element == Key

    func table() -> Table
}

/// Reads the first element: `Item` is the same type as `Base.Element`, so both stay generic.
///
/// Constraints:
/// - `Base: Sequence`, with no generic arguments, so nothing fixes its element.
/// - `Item == Base.Element`, which the spy must keep, since a generic parameter can be the same
///   type as a member of another.
@GenerateSpies
private protocol Nest {
    associatedtype Base: Sequence
    associatedtype Item where Item == Base.Element

    func first(of base: Base) -> Item?
}
