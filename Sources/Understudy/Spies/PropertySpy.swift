//
//  PropertySpy.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// Stands in for one property of a test double: answers every get with its value, counts the gets,
/// and keeps every value set, in order. A set changes what later gets answer, as a real property
/// would.
///
/// ```swift
/// final class SpySession: Session {
///     let tokenSpy = PropertySpy<String?>(returning: nil)
///
///     var token: String? {
///         get { tokenSpy.get() }
///         set { tokenSpy.set(newValue) }
///     }
/// }
/// ```
///
/// `@GenerateSpies` writes this for every `@Spied var`.
///
/// Conformances:
/// - `@unchecked Sendable` when `Value` is `Sendable`: every stored value is read and written under
///   `lock`.
public final class PropertySpy<Value> {
    /// Guards every stored value below.
    private let lock: NSLock

    /// What gets answer, or `nil` while the double passes them on to a working fake. `var` because
    /// a set, ``willReturn(_:)`` or ``willForward()`` changes it.
    private var current: Value?

    /// How many gets so far. `var` because each get adds one.
    private var gets: Int

    /// Every value set, oldest first. `var` because each set adds one.
    private var setValues: [Value]

    /// What a get answers when the double didn't ask whether to pass it on: it stops the test.
    private let stop: () -> Value

    /// What gets answer now. Stops the test while the double passes its gets on to a working fake,
    /// which keeps the value: read the double's property instead.
    public var value: Value {
        let answer = synchronized {
            current
        }
        return answer ?? stop()
    }

    /// The number of gets so far.
    public var getCount: Int {
        synchronized {
            gets
        }
    }

    /// Every value set, oldest first.
    public var sets: [Value] {
        synchronized {
            setValues
        }
    }

    /// Creates a property spy whose gets answer `value` until a set or the test changes it.
    public convenience init(returning value: Value) {
        self.init(current: value)
    }

    /// Creates a property spy whose gets answer `current`, or are passed on when it is `nil`.
    private init(current: Value?) {
        lock = NSLock()
        gets = 0
        setValues = []
        self.current = current
        let message =
            "Understudy: a property spy of \(Value.self) that forwards has no value of its own; "
            + "ask it for 'scriptedValue()' and read the fake's property when that is nil"
        stop = { fatalError(message) }
    }

    /// Creates a property spy with no value of its own, for a double in front of a working fake.
    /// The double passes each get on when ``scriptedValue()`` is `nil`, and each set when
    /// ``shouldForwardSet(of:)`` is `true`:
    ///
    /// ```swift
    /// var title: String {
    ///     get { titleSpy.scriptedValue() ?? notebook.title }
    ///     set {
    ///         if titleSpy.shouldForwardSet(of: newValue) {
    ///             notebook.title = newValue
    ///         }
    ///     }
    /// }
    /// ```
    public static func forwarding() -> PropertySpy {
        PropertySpy(current: nil)
    }

    /// Answers later gets with `value`, without counting as a set.
    public func willReturn(_ value: Value) {
        synchronized {
            current = value
        }
    }

    /// Passes later gets and sets on to the working fake the double stands in front of, as one from
    /// ``forwarding()`` starts, until ``willReturn(_:)`` gives the spy a value of its own again.
    ///
    /// Only for a double that asks for ``scriptedValue()``: with any other, the next get stops the
    /// test.
    public func willForward() {
        synchronized {
            current = nil
        }
    }

    /// Forgets every get and every set, so the test can check what happens next on its own. Keeps
    /// the value later gets answer, or keeps passing them on.
    public func reset() {
        synchronized {
            gets = 0
            setValues.removeAll()
        }
    }

    /// Counts a get and answers it: what the property's getter calls.
    public func get() -> Value {
        // Not through `synchronized`, whose closure is most of what a get costs in a debug build.
        lock.lock()
        gets += 1
        let answer = current
        lock.unlock()
        return answer ?? stop()
    }

    /// Counts a get and answers it, or gives `nil` when the double passes it on to a working fake.
    public func scriptedValue() -> Value? {
        synchronized {
            gets += 1
            return current
        }
    }

    /// Keeps `value` and answers later gets with it: what the property's setter calls. A double in
    /// front of a working fake that can set the property asks ``shouldForwardSet(of:)`` instead.
    public func set(_ value: Value) {
        // Not through `synchronized`, as in `get()`.
        lock.lock()
        setValues.append(value)
        current = value
        lock.unlock()
    }

    /// Keeps `value`, and says whether the double passes the set on to a working fake. When it
    /// doesn't, later gets answer `value`.
    public func shouldForwardSet(of value: Value) -> Bool {
        synchronized {
            setValues.append(value)
            guard current != nil else {
                return true
            }
            current = value
            return false
        }
    }

    /// Runs `body` while holding the lock.
    private func synchronized<Result>(_ body: () -> Result) -> Result {
        lock.lock()
        defer {
            lock.unlock()
        }
        return body()
    }
}

extension PropertySpy: @unchecked Sendable where Value: Sendable { }
