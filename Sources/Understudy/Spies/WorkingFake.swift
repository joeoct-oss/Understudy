//
//  WorkingFake.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Holds the working fake a generated spy stands in front of, or none. The spies `@GenerateSpies`
/// writes use it; a test has no use for it, so it is left out of the docs.
@_documentation(visibility: internal)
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

    /// Records the set, and sets the property at `path` of the fake, an object, unless the test
    /// scripted a value. Stops when there is no fake to set, like ``called``.
    ///
    /// The fake is set after the spy lets go of its lock, since the fake may call the spy back. So
    /// two sets made at the same time can reach the fake in the other order than recorded.
    public func set<Value>(_ value: Value, at path: WritableKeyPath<Fake, Value>, spy: PropertySpy<Value>) {
        guard spy.shouldForwardSet(of: value) else {
            return
        }
        // `var` because a set through a protocol that isn't limited to classes changes its value.
        var changed = called
        changed[keyPath: path] = value
    }

    /// Records the set and answers later gets with `value`: the fake's property can't be set, so
    /// only the test sets the double's.
    @_disfavoredOverload
    public func set<Value>(_ value: Value, at _: KeyPath<Fake, Value>, spy: PropertySpy<Value>) {
        spy.set(value)
    }
}

/// Checked by the compiler: it holds only the fake, and never changes it.
extension WorkingFake: Sendable where Fake: Sendable { }
