//
//  ServerSlots.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// A server's slot, carried by a type, so each live server gets a protocol class of its own:
/// `StubProtocol<Slot>` for its slot's type. A session that lists only that class sends every
/// request to that server, with no global registration, so tests run in parallel.
///
/// A slot's type is built at run time from its number's binary digits, one nested generic type
/// per digit after a leading one, so every number has a type and no two numbers share one.
protocol ServerSlot {
    /// The slot's number plus one: its binary digits name the type, leading one included.
    static var key: Int { get }
}

/// The leading binary digit, 1, that every slot's type starts from.
///
/// Conformances:
/// - `ServerSlot`, so it is a slot's type on its own: slot 0's.
enum SlotLead: ServerSlot {
    /// One: a key's leading digit.
    static var key: Int {
        1
    }
}

/// A 0 after `Parent`'s digits.
///
/// Conformances and constraints:
/// - `ServerSlot`, so the digits so far name a slot's type.
/// - `Parent: ServerSlot`, so the digits before this one have a key to build on.
enum ZeroDigit<Parent: ServerSlot>: ServerSlot {
    /// `Parent`'s key with a 0 after it.
    static var key: Int {
        Parent.key * 2
    }
}

/// A 1 after `Parent`'s digits.
///
/// Conformances and constraints:
/// - `ServerSlot`, so the digits so far name a slot's type.
/// - `Parent: ServerSlot`, so the digits before this one have a key to build on.
enum OneDigit<Parent: ServerSlot>: ServerSlot {
    /// `Parent`'s key with a 1 after it.
    static var key: Int {
        Parent.key * 2 + 1
    }
}

/// The protocol class that sends requests to the server in `slot`.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
func protocolClass(forSlot slot: Int) -> URLProtocol.Type {
    func protocolClass<Slot: ServerSlot>(_: Slot.Type) -> URLProtocol.Type {
        StubProtocol<Slot>.self
    }
    return protocolClass(slotType(forSlot: slot))
}

/// The type whose ``ServerSlot/key`` is `slot + 1`.
func slotType(forSlot slot: Int) -> any ServerSlot.Type {
    let key = slot + 1
    // `var` because each digit after the leading one nests the type once more.
    var built: any ServerSlot.Type = SlotLead.self
    // `var` because the digits are read from the highest down.
    var digit = key.bitWidth - key.leadingZeroBitCount - 2
    while digit >= 0 {
        built = appending((key >> digit) & 1, to: built)
        digit -= 1
    }
    return built
}

/// The type for `parent`'s digits followed by `digit`.
private func appending(_ digit: Int, to parent: any ServerSlot.Type) -> any ServerSlot.Type {
    func appending<Parent: ServerSlot>(to _: Parent.Type) -> any ServerSlot.Type {
        digit == 0 ? ZeroDigit<Parent>.self : OneDigit<Parent>.self
    }
    return appending(to: parent)
}

/// Every live server, by slot, so a protocol class finds its server. It holds them weakly, and a
/// server gives its slot back when it goes away, so slots are reused and stay few.
///
/// Conformances:
/// - `@unchecked Sendable`, so every protocol instance, on any thread, can read the one
///   registry: every stored value is read and written under `lock`.
@available(macOS 13, iOS 16, tvOS 16, watchOS 9, *)
final class ServerRegistry: @unchecked Sendable {
    /// A server the registry doesn't keep alive.
    private final class WeakServer {
        /// The server, until it goes away. `var` because a weak reference turns `nil` when its
        /// server is freed.
        weak var server: StubServer?

        /// Holds `server` weakly.
        init(server: StubServer) {
            self.server = server
        }
    }

    /// The one registry every server and protocol class shares.
    static let shared = ServerRegistry()

    /// How many slots wait, freed, before the oldest is taken again. A session kept after its
    /// server goes away then fails as a host that can't be reached, instead of reaching a newer
    /// server in the same slot, unless that many servers came and went since.
    private static let quarantinedSlots = 64

    /// Guards every stored value below.
    private let lock = NSLock()

    /// The live servers, by slot. `var` because servers come and go; only ``place(_:inSlot:)``
    /// and ``releaseSlot(_:)`` change it.
    private var servers: [Int: WeakServer] = [:]

    /// The slots servers gave back, oldest first, for later servers to take. `var` because
    /// ``releaseSlot(_:)`` adds a slot and ``claimSlot()`` takes the oldest.
    private var freeSlots: [Int] = []

    /// The lowest slot no server has taken yet. `var` because each new slot moves it on.
    private var nextSlot = 0

    /// A free slot for a new server: the oldest one given back, once more than
    /// ``quarantinedSlots`` wait, or else a new one.
    func claimSlot() -> Int {
        lock.lock()
        defer {
            lock.unlock()
        }
        guard freeSlots.count > Self.quarantinedSlots else {
            nextSlot += 1
            return nextSlot - 1
        }
        return freeSlots.removeFirst()
    }

    /// Lists `server` in `slot`, which it claimed, so requests for that slot reach it.
    func place(_ server: StubServer, inSlot slot: Int) {
        lock.lock()
        defer {
            lock.unlock()
        }
        servers[slot] = WeakServer(server: server)
    }

    /// Frees `slot` for another server.
    func releaseSlot(_ slot: Int) {
        lock.lock()
        defer {
            lock.unlock()
        }
        servers[slot] = nil
        freeSlots.append(slot)
    }

    /// The server in `slot`, while it is alive.
    func server(inSlot slot: Int) -> StubServer? {
        lock.lock()
        defer {
            lock.unlock()
        }
        return servers[slot]?.server
    }

    /// What the server in `slot` answers `request`. The server is held only while it answers, so
    /// the test, not the task that answers, lets it go. A request for a server that is gone fails
    /// as a host that can't be reached.
    func answer(_ request: RecordedRequest, inSlot slot: Int) async -> Result<StubResponse, any Error> {
        guard let server = server(inSlot: slot) else {
            return .failure(URLError(.cannotConnectToHost))
        }
        return await server.answer(request)
    }
}
