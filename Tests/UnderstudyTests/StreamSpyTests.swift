//
//  StreamSpyTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import Understudy

/// How a generated double's streams behave once the compiler builds it: each call gets a stream
/// the test feeds, on every kind of double.
@Suite("Generated doubles that return streams", .timeLimit(.minutes(2)))
struct StreamSpyTests {
    // The error the tests end a stream with.
    private enum TickerError: Error, Equatable {
        case offline
    }

    // A stream of one value, built up front, as a test without a feed scripts it.
    private static func stream(of value: Int) -> AsyncStream<Int> {
        AsyncStream { continuation in
            continuation.yield(value)
            continuation.finish()
        }
    }

    // Every value of `stream`, once it ends.
    private static func values<Element>(of stream: AsyncStream<Element>) async -> [Element] {
        // `var` because the loop adds each value.
        var values: [Element] = []
        for await value in stream {
            values.append(value)
        }
        return values
    }

    // Every value of `stream`, once it ends, or the error it ends with.
    private static func values(of stream: AsyncThrowingStream<Int, any Error>) async throws -> [Int] {
        // `var` because the loop adds each value.
        var values: [Int] = []
        for try await value in stream {
            values.append(value)
        }
        return values
    }

    @Test("Each call on a protocol's spy gets a stream the test feeds")
    func protocolSpyFeedsEachCall() async throws {
        let service = TickerSpy()

        let first = service.prices(for: "ACME")
        let second = service.prices(for: "INIT")
        try #require(service.pricesFeeds.all.count == 2)
        service.pricesFeeds.all[0].yield(10)
        service.pricesFeeds.all[1].yield(20)
        service.pricesSpy.reset()

        let firstExpected = [10]
        let secondExpected = [20]
        #expect(await Self.values(of: first) == firstExpected)
        #expect(await Self.values(of: second) == secondExpected)
        #expect(service.pricesFeeds.all.isEmpty)
    }

    @Test("A throwing stream's feed can end it with an error, in an async throwing function")
    func throwingStreamEndsWithItsError() async throws {
        let service = TickerSpy()

        let stream = try await service.trades()
        let feed = try #require(service.tradesFeeds.last)
        feed.finish(throwing: TickerError.offline)
        let secondStream = try await service.trades()
        service.tradesFeeds.last?.yield(3)
        service.tradesFeeds.last?.finish()

        await #expect(throws: TickerError.offline) {
            _ = try await Self.values(of: stream)
        }
        let expected = [3]
        #expect(try await Self.values(of: secondStream) == expected)
    }

    @Test("A first answer passed to the double's init is what its calls get, and no feed is made")
    func firstAnswerIsReturned() async {
        let service = TickerSpy(prices: Self.stream(of: 5))

        let values = await Self.values(of: service.prices(for: "ACME"))

        let expected = [5]
        #expect(values == expected)
        #expect(service.pricesFeeds.all.isEmpty)
    }

    @Test("A stream scripted with willReturn is what later calls get")
    func scriptedStreamIsReturned() async {
        let service = TickerSpy()
        service.pricesSpy.willReturn(Self.stream(of: 6))

        let values = await Self.values(of: service.prices(for: "ACME"))

        let expected = [6]
        #expect(values == expected)
        #expect(service.pricesFeeds.all.isEmpty)
    }

    @Test("An optional stream still starts as nil, and a feed's stream can be scripted for it")
    func optionalStreamStartsAsNil() async throws {
        let service = TickerSpy()
        #expect(service.news() == nil)
        let feed = StreamFeed<String>()
        service.newsSpy.willReturn(feed.stream)

        let stream = try #require(service.news())
        feed.yield("Up")
        feed.finish()

        let expected = ["Up"]
        #expect(await Self.values(of: stream) == expected)
    }

    @Test("A subscript's stream is fed too")
    func subscriptIsFed() async {
        let service = TickerSpy()

        let stream = service["ACME"]
        service.subscriptFeeds.last?.yield(1)
        service.subscriptFeeds.last?.finish()

        let expected = [1]
        #expect(await Self.values(of: stream) == expected)
    }

    @Test("A class's marked functions and subscripts are fed")
    func classDoubleIsFed() async throws {
        let service = SpyLevels()

        let levels = service.levels()
        service.levelsFeeds.last?.yield(7)
        service.levelsFeeds.last?.finish()
        let depths = try service.depths(of: "ACME")
        service.depthsFeeds.last?.yield(8)
        service.depthsFeeds.last?.finish()

        let expectedLevels = [7]
        let expectedDepths = [8]
        #expect(await Self.values(of: levels) == expectedLevels)
        #expect(try await Self.values(of: depths) == expectedDepths)
    }

    @Test("An actor's stream is fed without await")
    func actorSpyIsFed() async {
        let service = MeterSpy()

        let stream = await service.readings()
        service.readingsFeeds.last?.yield(2)
        service.readingsFeeds.last?.finish()

        let expected = [2]
        #expect(await Self.values(of: stream) == expected)
    }

    @Test("An actor's throwing stream can end with an error")
    func actorSpysThrowingStreamEndsWithItsError() async {
        let service = MeterSpy()

        let stream = await service.alarms()
        service.alarmsFeeds.last?.finish(throwing: TickerError.offline)

        await #expect(throws: TickerError.offline) {
            _ = try await Self.values(of: stream)
        }
    }

    @Test("An actor's marked function is fed without await")
    func actorDoubleIsFed() async throws {
        let voltmeter = SpyVoltmeter()

        let levels = await voltmeter.levels()
        voltmeter.levelsFeeds.last?.yield(6)
        voltmeter.levelsFeeds.last?.finish()

        let expected = [6]
        #expect(try await Self.values(of: levels) == expected)
    }

    @Test("A main-actor protocol's stream is fed on the main actor")
    @MainActor
    func mainActorSpyIsFed() async {
        let service = DialSpy()

        let stream = service.turns()
        service.turnsFeeds.last?.yield(4)
        service.turnsFeeds.last?.finish()

        let expected = [4]
        #expect(await Self.values(of: stream) == expected)
    }

    @Test("A static function's stream is fed, and each test has feeds of its own")
    func staticSpyIsFed() async throws {
        try await LighthouseSpy.withFreshSpies {
            let stream = LighthouseSpy.pulses()
            LighthouseSpy.pulsesFeeds.last?.yield(9)
            LighthouseSpy.pulsesFeeds.last?.finish()

            let expected = [9]
            #expect(await Self.values(of: stream) == expected)
            #expect(LighthouseSpy.count() == 0)
            try await LighthouseSpy.withFreshSpies {
                #expect(LighthouseSpy.pulsesFeeds.all.isEmpty)
            }
        }
    }

    @Test("A static function's throwing stream can end with an error")
    func staticThrowingStreamEndsWithItsError() async throws {
        try await LighthouseSpy.withFreshSpies {
            let stream = LighthouseSpy.beats()
            LighthouseSpy.beatsFeeds.last?.finish(throwing: TickerError.offline)

            await #expect(throws: TickerError.offline) {
                _ = try await Self.values(of: stream)
            }
        }
    }

    @Test("A class's static function is fed")
    func classStaticFunctionIsFed() async throws {
        try await SpySiren.withFreshSpies {
            let wails = SpySiren.wails()
            SpySiren.wailsFeeds.last?.yield(1)
            SpySiren.wailsFeeds.last?.finish()

            let expected = [1]
            #expect(await Self.values(of: wails) == expected)
        }
    }

    // Older compilers reject a marked `get` with an empty body, and a stream named as Swift's.
    #if compiler(>=6.4)
        @Test("A class's marked subscript is fed")
        func classSubscriptIsFed() async {
            let lamps = SpyLampRow()

            let colors = lamps["north"]
            lamps.subscriptFeeds.last?.yield(2)
            lamps.subscriptFeeds.last?.finish()

            let expected = [2]
            #expect(await Self.values(of: colors) == expected)
        }

        @Test("A stream written as Swift's own is fed")
        func swiftsOwnStreamIsFed() async throws {
            let auction = AuctionSpy()

            let bids = auction.bids()
            auction.bidsFeeds.last?.yield(2)
            auction.bidsFeeds.last?.finish()

            let expected = [2]
            #expect(try await Self.values(of: bids) == expected)
        }
    #endif

    @Test("A settable subscript's stream is fed, and its set is recorded")
    func settableSubscriptIsFed() async {
        // `var` because the test sets the subscript, which the protocol lets change its double.
        var board: any PriceBoard = PriceBoardSpy(tides: Harbor.AsyncStream(name: "spring"))

        let stream = board["ACME"]
        board["ACME"] = Self.stream(of: 4)

        let spy = board as? PriceBoardSpy
        spy?.subscriptFeeds.last?.yield(3)
        spy?.subscriptFeeds.last?.finish()
        let expected = [3]
        #expect(await Self.values(of: stream) == expected)
        #expect(spy?.subscriptSetSpy.callCount == 1)
        #expect(spy?.subscriptFeeds.all.count == 1)
    }

    @Test("Streams written with their module or in backticks are fed")
    func streamsWithAModuleAreFed() async throws {
        let board = PriceBoardSpy(tides: Harbor.AsyncStream(name: "spring"))

        let depths = board.depths()
        let depth = ["ACME": 1]
        board.depthsFeeds.last?.yield(depth)
        board.depthsFeeds.last?.finish()
        let offers = board.offers()
        board.offersFeeds.last?.yield(2)
        board.offersFeeds.last?.finish()

        let expectedDepths = [depth]
        let expectedOffers = [2]
        #expect(await Self.values(of: depths) == expectedDepths)
        #expect(try await Self.values(of: offers) == expectedOffers)
    }

    @Test("A type of the user's own named AsyncStream, written with its module, is returned as passed")
    func ownStreamTypeIsReturnedAsPassed() {
        let board = PriceBoardSpy(tides: Harbor.AsyncStream(name: "spring"))

        #expect(board.tides().name == "spring")
    }

    @Test("A static function's stream that carries no value is fed its ticks")
    func staticVoidStreamIsFed() async throws {
        try await LighthouseSpy.withFreshSpies {
            let horns = LighthouseSpy.horns()
            LighthouseSpy.hornsFeeds.last?.yield(())
            LighthouseSpy.hornsFeeds.last?.finish()

            #expect(await Self.values(of: horns).count == 1)
        }
    }

    @Test("A stream that carries no value is fed its ticks")
    func voidStreamIsFed() async {
        let board = PriceBoardSpy(tides: Harbor.AsyncStream(name: "spring"))

        let bells = board.bells()
        board.bellsFeeds.last?.yield(())
        board.bellsFeeds.last?.yield(())
        board.bellsFeeds.last?.finish()

        #expect(await Self.values(of: bells).count == 2)
    }

    @Test("A stream of values that aren't Sendable is fed, and one of the test's own is returned as passed")
    func nonSendableValuesAreFed() async {
        let warehouse = WarehouseSpy()
        let fed = warehouse.crates()
        warehouse.cratesFeeds.last?.yield(Crate(label: "tea"))
        warehouse.cratesFeeds.last?.finish()

        let feed = StreamFeed<Crate>()
        feed.yield(Crate(label: "salt"))
        feed.finish()
        let otherWarehouse = WarehouseSpy(crates: feed.stream)

        let expected = ["tea"]
        let expectedOwn = ["salt"]
        #expect(await Self.values(of: fed).map(\.label) == expected)
        #expect(await Self.values(of: otherWarehouse.crates()).map(\.label) == expectedOwn)
        #expect(otherWarehouse.cratesFeeds.all.isEmpty)
    }

    @Test("A child protocol's spy reaches the feeds of its parent's stream")
    func childSpyReachesTheParentsFeeds() async {
        let service = MarketSpy(ticker: TickerSpy())

        let stream = service.prices(for: "ACME")
        service.pricesFeeds.last?.yield(1)
        service.pricesFeeds.last?.finish()

        let expected = [1]
        #expect(await Self.values(of: stream) == expected)
        #expect(service.tickerSpy.pricesFeeds.all.count == 1)
    }

    @Test("A stream of an associated type is fed with that type")
    func associatedTypeStreamIsFed() async {
        let source = SourceSpy<String>()

        let stream = source.changes()
        source.changesFeeds.last?.yield("new")
        source.changesFeeds.last?.finish()

        let expected = ["new"]
        #expect(await Self.values(of: stream) == expected)
    }

    @Test("A protocol's own init builds a double whose streams are fed")
    func protocolInitBuildsAFedDouble() async {
        let service = ThermometerSpy(name: "main")

        let stream = service.values()
        service.valuesFeeds.last?.yield(5)
        service.valuesFeeds.last?.finish()

        let expected = [5]
        #expect(await Self.values(of: stream) == expected)
    }
}

/// Prices as they change, in every way a function can return a stream.
///
/// Requirements:
/// - `Sendable`, so a test can call it from a task of its own.
@GenerateSpies
private protocol Ticker: Sendable {
    subscript(symbol: String) -> AsyncStream<Int> { get }

    func prices(for symbol: String) -> AsyncStream<Int>
    func trades() async throws -> AsyncThrowingStream<Int, any Error>
    func news() -> AsyncStream<String>?
}

/// A ticker with a requirement of its own.
@GenerateSpies
private protocol Market: Ticker {
    func open()
}

/// The levels of an order book.
private protocol Levels {
    func levels() -> AsyncStream<Int>
    func depths(of symbol: String) throws -> AsyncThrowingStream<Int, any Error>
}

/// Levels whose streams the test feeds, with the streams' names written with their modules.
///
/// Conformances:
/// - `Levels`, so a test can pass it where levels are expected.
@GenerateSpies
private final class SpyLevels: Levels {
    @Spied func levels() -> _Concurrency.AsyncStream<Int>
    @Spied func depths(of symbol: String) throws -> _Concurrency.AsyncThrowingStream<Int, any Swift.Error>
}

/// A meter read on its own actor.
@GenerateSpies
private protocol Meter: Actor {
    func readings() -> AsyncStream<Int>
    func alarms() -> AsyncThrowingStream<Int, any Error>
}

/// A voltmeter read on its own actor.
private protocol Voltmeter: Actor {
    func levels() -> AsyncThrowingStream<Int, any Error>
}

/// A voltmeter whose stream the test feeds.
///
/// Conformances:
/// - `Voltmeter`, so a test can pass it where a voltmeter is expected.
@GenerateSpies
private actor SpyVoltmeter: Voltmeter {
    @Spied func levels() -> AsyncThrowingStream<Int, any Error>
}

/// A dial turned on the main actor.
@MainActor
@GenerateSpies
private protocol Dial {
    func turns() -> AsyncStream<Int>
}

/// A lighthouse the whole app shares.
@GenerateSpies
private protocol Lighthouse {
    static func pulses() -> AsyncStream<Int>
    static func beats() -> AsyncThrowingStream<Int, any Error>
    static func horns() -> AsyncStream<Void>
    static func count() -> Int
}

/// A siren every ship hears.
private protocol Siren {
    static func wails() -> AsyncStream<Int>
}

/// A siren whose stream the test feeds.
///
/// Conformances:
/// - `Siren`, so a test can pass it where a siren is expected.
@GenerateSpies
private final class SpySiren: Siren {
    @Spied static func wails() -> AsyncStream<Int>
}

#if compiler(>=6.4)
    /// A row of lamps, one for each direction.
    private protocol LampRow {
        subscript(direction: String) -> AsyncStream<Int> { get }
    }

    /// Lamps whose streams the test feeds.
    ///
    /// Conformances:
    /// - `LampRow`, so a test can pass it where lamps are expected.
    @GenerateSpies
    private final class SpyLampRow: LampRow {
        subscript(direction: String) -> AsyncStream<Int> {
            @Spied get { }
        }
    }

    /// An auction, with its stream's name written as Swift's own.
    @GenerateSpies
    private protocol Auction {
        func bids() -> Swift.AsyncThrowingStream<Int, any Swift.Error>
    }
#endif

/// A namespace with a stream type of its own, named like Swift's.
private enum Harbor {
    /// A named stream of tide levels, which no feed can make.
    struct AsyncStream<Element> {
        let name: String
    }
}

/// A board of prices, with the streams' names written with their module or in backticks.
@GenerateSpies
private protocol PriceBoard {
    subscript(symbol: String) -> AsyncStream<Int> { get set }

    func depths() -> `_Concurrency`.`AsyncStream`<[String: Int]>
    func offers() -> _Concurrency.AsyncThrowingStream<Int, any Swift.Error>
    func bells() -> AsyncStream<Void>
    func tides() -> Harbor.AsyncStream<Int>
}

/// Changes to values of one type.
@GenerateSpies
private protocol Source {
    associatedtype Item

    func changes() -> AsyncStream<Item>
}

/// A thermometer made by its name.
@GenerateSpies
private protocol Thermometer {
    init(name: String)

    func values() -> AsyncStream<Int>
}

/// A warehouse whose stream carries a class that isn't `Sendable`, which neither feed asks for.
@GenerateSpies
private protocol Warehouse {
    func crates() -> AsyncStream<Crate>
}

/// One crate of the warehouse.
private final class Crate {
    let label: String

    init(label: String) {
        self.label = label
    }
}
