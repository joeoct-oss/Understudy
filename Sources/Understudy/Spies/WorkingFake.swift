//
//  WorkingFake.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Holds the working fake a generated spy stands in front of, or none. The spies `@GenerateSpies`
/// writes use it; a test has no use for it.
public struct WorkingFake<Fake> {
    private let fake: Fake?

    /// The fake, which an unscripted call goes to. Stops when there is none: the test asked a
    /// double with no fake to forward. A spy that sets through it holds an object, which the set
    /// has changed by the time it is written back here, so writing it back does nothing.
    public var called: Fake {
        get {
            let message =
                "Understudy: a spy was told to forward with 'willForward()', but its double has no working "
                + "fake; create the double with 'init(forwardingTo:)'"
            return fake ?? Ledger<Void, Fake>.stopping(with: message)(())
        }
        nonmutating set {
            _ = newValue
        }
    }

    /// Holds `fake`; `nil` for a double with none.
    public init(_ fake: Fake?) {
        self.fake = fake
    }

    /// Sets the property at `path` of the fake, an object. Stops when there is none, like
    /// ``called``.
    public func set<Value>(_ value: Value, at path: WritableKeyPath<Fake, Value>, spy _: PropertySpy<Value>) {
        // `var` because a set through a protocol that isn't limited to classes changes its value.
        var changed = called
        changed[keyPath: path] = value
    }

    /// Answers later gets with `value`: the fake's property can't be set, so only the test sets the
    /// double's.
    @_disfavoredOverload
    public func set<Value>(_ value: Value, at _: KeyPath<Fake, Value>, spy: PropertySpy<Value>) {
        spy.willReturn(value)
    }
}

/// Checked by the compiler: it holds only the fake, and never changes it.
extension WorkingFake: Sendable where Fake: Sendable { }
