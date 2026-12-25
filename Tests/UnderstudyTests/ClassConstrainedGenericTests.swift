//
//  ClassConstrainedGenericTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// Doubles of functions whose generic parameter is constrained to a class: Swift refuses `any` of
/// a class alone, so the spy records it in a type that Swift takes for a class and a protocol.
@Suite("Doubles of functions generic over a class")
struct ClassConstrainedGenericTests {
    private let ada: Singer
    private let alan: Singer

    init() {
        ada = Singer(name: "Ada")
        alan = Singer(name: "Alan")
    }

    @Test("An object is recorded, plain or optional, and is the one the caller passed")
    func objectsAreRecorded() {
        let choir = makeChoirSpy()
        let spyChoir = makeSpyChoir()
        for (admitSpy, double) in [(choir.admitSpy, choir as any Choir), (spyChoir.admitSpy, spyChoir)] {
            double.admit(ada, guest: alan, host: nil)
            double.admit(ada, guest: nil, host: alan)

            #expect(admitSpy.calls.first?.record === ada)
            #expect(admitSpy.calls.first?.guest === alan)
            #expect(admitSpy.calls.first?.host == nil)
            #expect(admitSpy.lastCall?.guest == nil)
            #expect(admitSpy.lastCall?.host === alan)
            #expect(admitSpy.lastCall?.record.name == "Ada")
        }
    }

    @Test("A scripted object comes back as the caller's type, and an optional answer starts at nil")
    func objectsAreAnswered() {
        let choir = makeChoirSpy()
        let spyChoir = makeSpyChoir()
        for (findSpy, lastSpy, double) in [
            (choir.findSpy, choir.lastSpy, choir as any Choir), (spyChoir.findSpy, spyChoir.lastSpy, spyChoir),
        ] {
            let chair: Singer = double.chair()
            let missing: Singer? = double.find("Ada")
            let noLast: Singer? = double.last()
            findSpy.willReturn(ada)
            lastSpy.willReturn(alan)
            let found: Singer? = double.find("Ada")
            let last: Singer? = double.last()

            #expect(chair.name == "Chair")
            #expect(missing == nil)
            #expect(noLast == nil)
            #expect(found === ada)
            #expect(last === alan)
        }
    }

    @Test("Objects in containers are recorded, and answered as the caller's type")
    func objectsInContainersAreRecordedAndAnswered() throws {
        let choir = makeChoirSpy()
        let spyChoir = makeSpyChoir()
        for (sortSpy, double) in [(choir.sortSpy, choir as any Choir), (spyChoir.sortSpy, spyChoir)] {
            let everyone = [ada, alan]
            let byName = ["Ada": ada]
            let backwards = [alan, ada]
            sortSpy.willReturn(backwards)

            let sorted = double.sort(everyone, byName: byName, first: (ada, 1), last: .success(alan))

            let sortedNames = ["Alan", "Ada"]
            #expect(sorted.map(\.name) == sortedNames)
            let call = try #require(sortSpy.lastCall)
            let recordedNames = ["Ada", "Alan"]
            #expect(call.records.map(\.name) == recordedNames)
            #expect(call.byName["Ada"] === ada)
            #expect(call.first.0 === ada)
            #expect(try call.last.get() === alan)
        }
    }

    @Test("A recorded closure over a class gives the caller its own type")
    func closureOverAClassIsCalled() throws {
        let choir = makeChoirSpy()
        let spyChoir = makeSpyChoir()
        for (awaitSpy, double) in [(choir.awaitNextSpy, choir as any Choir), (spyChoir.awaitNextSpy, spyChoir)] {
            // `var` because the closure below keeps what it is called with.
            var arrived: Singer?
            double.awaitNext { (singer: Singer) in arrived = singer }

            let arrival = try #require(awaitSpy.lastCall)
            arrival(ada)

            #expect(arrived === ada)
        }
    }

    @Test("An object taken inout is changed to the one the test scripts")
    func inoutObjectIsWrittenBack() {
        let choir = makeChoirSpy()
        let spyChoir = makeSpyChoir()
        for (replaceSpy, double) in [(choir.replaceSpy, choir as any Choir), (spyChoir.replaceSpy, spyChoir)] {
            replaceSpy.willAnswerChanging { record in record = Singer(name: "Alan") }
            // `var` because the double changes it.
            var singer = ada

            double.replace(&singer)

            #expect(singer.name == "Alan")
            #expect(replaceSpy.lastCall === ada)
        }
    }

    @Test("A some parameter of a class, and a class written with AnyObject or in parentheses, are recorded")
    func otherSpellingsOfAClassAreRecorded() {
        let choir = makeChoirSpy()
        let spyChoir = makeSpyChoir()
        for (greetSpy, seatSpy, dismissSpy, double) in [
            (choir.greetSpy, choir.seatSpy, choir.dismissSpy, choir as any Choir),
            (spyChoir.greetSpy, spyChoir.seatSpy, spyChoir.dismissSpy, spyChoir),
        ] {
            double.greet(ada)
            double.seat(alan)
            double.dismiss(ada)

            #expect(greetSpy.lastCall === ada)
            #expect(seatSpy.lastCall === alan)
            #expect(dismissSpy.lastCall === ada)
        }
    }

    // Before Swift 6.2, a protocol with its associated types named can't be in a composition, so a
    // generic class can't be recorded there.
    #if compiler(>=6.2)
        @Test("An object of a generic class is recorded, and answered as the caller's type")
        func genericClassIsRecorded() {
            let cellar = CellarSpy()
            let spyCellar = SpyCellar()
            for (swapSpy, double) in [(cellar.swapSpy, cellar as any Cellar), (spyCellar.swapSpy, spyCellar)] {
                let old = LabelledCask(content: 1)
                let new = LabelledCask(content: 2)
                swapSpy.willReturn(new)

                let given = double.swap(old)

                #expect(given === new)
                #expect(swapSpy.lastCall === old)
            }
        }
    #endif

    @Test("An object of a class that has the name of one of Swift's protocols is recorded")
    func classesNamedLikeSwiftProtocolsAreRecorded() {
        let stage = StageSpy()
        let spyStage = SpyStage()
        let lead = Actor()
        let program = Iterable()
        for (castSpy, printSpy, double) in [
            (stage.castSpy, stage.printSpy, stage as any Stage), (spyStage.castSpy, spyStage.printSpy, spyStage),
        ] {
            double.cast(lead)
            double.print(program)

            #expect(castSpy.lastCall === lead)
            #expect(printSpy.lastCall === program)
        }
    }

    @Test("A value constrained to a protocol is recorded as any of it, as before")
    func protocolsKeepTheirType() {
        let desk = FilingDeskSpy()

        desk.file(Brooch(title: "blue"))
        desk.compare(3)
        desk.duplicate(4)
        desk.stack(Brooch(title: "red"))
        desk.explain(FilingError.full)
        let paper = NSObject()
        desk.shred(paper)

        // The types written out are the test: the spies don't build here if they record others.
        let fileSpy: Spy<any Headed, Void> = desk.fileSpy
        let compareSpy: Spy<any Equatable, Void> = desk.compareSpy
        let duplicateSpy: Spy<any Copyable, Void> = desk.duplicateSpy
        let stackSpy: Spy<any Headed, Void> = desk.stackSpy
        let explainSpy: Spy<any LocalizedError, Void> = desk.explainSpy
        let shredSpy: Spy<any NSObjectProtocol, Void> = desk.shredSpy
        #expect(fileSpy.lastCall?.title == "blue")
        #expect(compareSpy.lastCall as? Int == 3)
        #expect(duplicateSpy.lastCall as? Int == 4)
        #expect(stackSpy.lastCall?.title == "red")
        #expect(explainSpy.lastCall as? FilingError == .full)
        #expect(shredSpy.lastCall === paper)
    }

    @Test("A value constrained to a protocol under another name is recorded, with Copyable when it's Swift's")
    func protocolsUnderAnotherNameAreRecorded() {
        let desk = AliasDeskSpy()

        desk.file(Brooch(title: "blue"))
        desk.compare(3)

        // The types written out are the test, as above. From Swift 6.4 on, `Spy<any Matched, Void>`
        // is another type: the macros can't see that `Matched` is `Equatable`.
        let fileSpy: Spy<any Headed, Void> = desk.fileSpy
        let compareSpy: Spy<any Matched & Copyable, Void> = desk.compareSpy
        #expect(fileSpy.lastCall?.title == "blue")
        #expect(compareSpy.lastCall as? Int == 3)
    }

    @Test("A value constrained to a ~Copyable protocol is recorded, in a type with Copyable in it")
    func noncopyableProtocolIsRecordedWithCopyable() {
        let dock = LoadingDockSpy()
        let spyDock = SpyLoadingDock()

        // The type written out is the test, as above: Swift tells it from `Spy<any Freight, Void>`.
        let loadSpies: [Spy<any Freight & Copyable, Void>] = [dock.loadSpy, spyDock.loadSpy]
        let docks = [dock as any LoadingDock, spyDock]
        for (loadSpy, double) in zip(loadSpies, docks) {
            double.load(Letter(weight: 20))

            let parcel: (any Freight)? = loadSpy.lastCall
            #expect(parcel?.weight == 20)
        }
    }

    // Before Swift 6.2, a protocol with its associated types named can't be in a composition.
    #if compiler(>=6.2)
        @Test("A value constrained to a protocol with its associated type named is recorded as any of it")
        func protocolWithItsAssociatedTypeNamedKeepsItsType() {
            let desk = TrayDeskSpy()

            desk.empty(PaperTray(top: 3))

            let emptySpy: Spy<any Tray<Int>, Void> = desk.emptySpy
            #expect(emptySpy.lastCall?.top == 3)
        }
    #endif

    private func makeChoirSpy() -> ChoirSpy {
        ChoirSpy(chair: Singer(name: "Chair"))
    }

    private func makeSpyChoir() -> SpyChoir {
        SpyChoir(chair: Singer(name: "Chair"))
    }
}

/// A record of a person, which the requirements below constrain their generic parameters to.
private class PersonRecord {
    let name: String

    init(name: String) {
        self.name = name
    }
}

/// A person who sings in a choir.
///
/// Inherits `PersonRecord`, so it can stand for the generic parameters constrained to it.
private final class Singer: PersonRecord { }

/// Keeps the records of its singers.
@GenerateSpies
private protocol Choir {
    func admit<Record: PersonRecord>(_ record: Record, guest: Record?, host: Record!)
    func chair<Record: PersonRecord>() -> Record
    func find<Record: PersonRecord>(_ name: String) -> Record?
    func last<Record: PersonRecord>() -> Record!
    func sort<Record: PersonRecord>(
        _ records: [Record],
        byName: [String: Record],
        first: (Record, Int),
        last: Result<Record, any Error>
    ) -> [Record]
    func awaitNext<Record: PersonRecord>(_ arrival: @escaping (Record) -> Void)
    func replace<Record: PersonRecord>(_ record: inout Record)
    func greet(_ record: some PersonRecord)
    func seat<Record: PersonRecord & AnyObject>(_ record: Record)
    func dismiss(_ record: some (PersonRecord))
}

/// A choir whose answers the test scripts.
///
/// Conformances:
/// - `Choir`, so a test can pass it where a choir is expected.
@GenerateSpies
private final class SpyChoir: Choir {
    @Spied func admit<Record: PersonRecord>(_ record: Record, guest: Record?, host: Record!)
    @Spied func chair<Record: PersonRecord>() -> Record
    @Spied func find<Record: PersonRecord>(_ name: String) -> Record?
    @Spied func last<Record: PersonRecord>() -> Record!
    @Spied func sort<Record: PersonRecord>(
        _ records: [Record],
        byName: [String: Record],
        first: (Record, Int),
        last: Result<Record, any Error>
    ) -> [Record]
    @Spied func awaitNext<Record: PersonRecord>(_ arrival: @escaping (Record) -> Void)
    @Spied func replace<Record: PersonRecord>(_ record: inout Record)
    @Spied func greet(_ record: some PersonRecord)
    @Spied func seat<Record: PersonRecord & AnyObject>(_ record: Record)
    @Spied func dismiss(_ record: some (PersonRecord))
}

/// A person on a stage, with the name of Swift's `Actor`, so its constraint names its module.
private final class Actor { }

/// A program that is read act by act, with the name of the `Iterable` that Swift 6.4 brought.
private final class Iterable { }

/// Puts on plays.
@GenerateSpies
private protocol Stage {
    func cast<Lead: UnderstudyTests.Actor>(_ lead: Lead)
    func print<Program: Iterable>(_ program: Program)
}

/// A stage that records its calls.
///
/// Conformances:
/// - `Stage`, so a test can pass it where a stage is expected.
@GenerateSpies
private final class SpyStage: Stage {
    @Spied func cast<Lead: UnderstudyTests.Actor>(_ lead: Lead)
    @Spied func print<Program: Iterable>(_ program: Program)
}

#if compiler(>=6.2)
    /// A cask of one thing.
    private class Cask<Content> {
        let content: Content

        init(content: Content) {
            self.content = content
        }
    }

    /// A cask of a number, with a label.
    ///
    /// Inherits `Cask<Int>`, so it can stand for a generic parameter constrained to it.
    private final class LabelledCask: Cask<Int> { }

    /// Keeps casks of numbers.
    @GenerateSpies
    private protocol Cellar {
        func swap<Box: Cask<Int>>(_ box: Box) -> Box?
    }

    /// A cellar whose answers the test scripts.
    ///
    /// Conformances:
    /// - `Cellar`, so a test can pass it where a cellar is expected.
    @GenerateSpies
    private final class SpyCellar: Cellar {
        @Spied func swap<Box: Cask<Int>>(_ box: Box) -> Box?
    }
#endif

/// Something with a title.
private protocol Headed {
    var title: String { get }
}

/// A brooch with a title.
///
/// Conformances:
/// - `Headed`, so a desk can file it.
private struct Brooch: Headed {
    let title: String
}

/// Why a desk takes no more papers.
///
/// Conformances:
/// - `LocalizedError`, so a desk can explain it.
private enum FilingError: LocalizedError {
    case full
}

/// Files and compares things by the protocols they conform to.
@GenerateSpies
private protocol FilingDesk {
    func file<Item: Headed>(_ item: Item)
    func compare<Item: Equatable>(_ item: Item)
    func duplicate<Item: Copyable>(_ item: Item)
    func stack(_ item: some (Headed))
    func explain<Problem: LocalizedError>(_ problem: Problem)
    func shred<Item: NSObjectProtocol>(_ item: Item)
}

/// `Headed` under another name.
private typealias Titled = Headed

/// Swift's `Equatable` under another name.
private typealias Matched = Equatable

/// Files and compares things by other names of the protocols they conform to.
@GenerateSpies
private protocol AliasDesk {
    func file<Item: Titled>(_ item: Item)
    func compare<Item: Matched>(_ item: Item)
}

/// Something with a weight, which a type that can't be copied may be too.
private protocol Freight: ~Copyable {
    var weight: Int { get }
}

/// A letter with a weight.
///
/// Conformances:
/// - `Freight`, so a dock can load it.
private struct Letter: Freight {
    let weight: Int
}

/// Loads freight.
@GenerateSpies
private protocol LoadingDock {
    func load<Item: Freight>(_ item: Item)
}

/// A dock whose calls the test reads.
///
/// Conformances:
/// - `LoadingDock`, so a test can pass it where a dock is expected.
@GenerateSpies
private final class SpyLoadingDock: LoadingDock {
    @Spied func load<Item: Freight>(_ item: Item)
}

#if compiler(>=6.2)
    /// Holds things in a pile.
    private protocol Tray<Content> {
        associatedtype Content

        var top: Content { get }
    }

    /// A tray of numbered papers.
    ///
    /// Conformances:
    /// - `Tray`, so a desk can empty it.
    private struct PaperTray: Tray {
        let top: Int
    }

    /// Empties trays of numbered papers.
    @GenerateSpies
    private protocol TrayDesk {
        func empty<Pile: Tray<Int>>(_ pile: Pile)
    }
#endif
