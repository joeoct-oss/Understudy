//
//  WorkingFakeType.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if compiler(>=6.2)
    /// What a generated `forwardStatics(to:)` asks of a working type besides its protocol: that the
    /// double can call it from any actor. From Swift 6.2, a type can conform to a protocol on one
    /// actor only, such as `extension LiveFlags: @MainActor FeatureFlags`, and Swift refuses such a
    /// type here.
    public typealias FakeOnAnyActor = SendableMetatype
#else
    /// What a generated `forwardStatics(to:)` asks of a working type besides its protocol: nothing.
    /// From Swift 6.2, it asks that the double can call the type from any actor.
    public typealias FakeOnAnyActor = Any
#endif

/// Holds the working type a double's static spies stand in front of, or none, in the double's box
/// of static spies. The doubles `@GenerateSpies` writes use it, for the type of a fake and nothing
/// else; a test has no use for it.
///
/// Conformances:
/// - `@unchecked Sendable`, because every task of a test reads its box; the type is read and
///   written under `lock`. The type itself is safe to share: a generated `forwardStatics(to:)`
///   takes only one that is ``FakeOnAnyActor``, or one the double calls on its own global actor.
public final class WorkingFakeType<FakeType>: @unchecked Sendable {
    /// Guards the type.
    private let lock: NSLock

    /// The type, `nil` until the test gives one. `var` because the test may give another.
    private var type: FakeType?

    /// The type, which an unscripted static call goes to. Stops when there is none: the test told a
    /// static spy to forward, and gave its double no type.
    public var called: FakeType {
        lock.lock()
        defer {
            lock.unlock()
        }
        let message =
            "Understudy: a static spy was told to forward with 'willForward()', but its double has no working "
            + "type; give it one with 'forwardStatics(to:)'"
        return type ?? Ledger<Void, FakeType>.stopping(with: message)(())
    }

    /// Holds no type.
    public init() {
        lock = NSLock()
        type = nil
    }

    /// Sends unscripted static calls to `type` from now on.
    public func forward(to type: FakeType) {
        lock.lock()
        defer {
            lock.unlock()
        }
        self.type = type
    }
}
