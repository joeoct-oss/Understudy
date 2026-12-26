//
//  WorkingFake.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Reaches the working fake a generated spy stands in front of. The spies `@GenerateSpies` writes
/// call it; a test has no use for it.
public enum WorkingFake {
    /// `fake`, or a stop when there is none: the test asked a double with no fake to forward.
    public static func required<Fake>(_ fake: Fake?) -> Fake {
        let message =
            "Understudy: a spy was told to forward with 'willForward()', but its double has no working "
            + "fake; create the double with 'init(forwardingTo:)'"
        return fake ?? Ledger<Void, Fake>.stopping(with: message)(())
    }

    /// Runs `change`, a set of a property or a subscript, on `fake`, an object. Stops the test when
    /// there is no fake, like ``required(_:)``.
    public static func update<Fake>(_ fake: Fake?, _ change: (inout Fake) -> Void) {
        // `var` because a set through a protocol that isn't limited to classes changes its value.
        var changed = required(fake)
        change(&changed)
    }
}
