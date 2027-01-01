//
//  WorkingActor.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Holds the working actor a generated actor spy stands in front of, or none, and the actor whose
/// executor the spy runs on. The spies `@GenerateSpies` writes use it; a test has no use for it, so
/// it is left out of the docs.
///
/// A spy that runs where its fake runs can call it without `await`, and its calls and those made
/// straight to the fake never run at once.
@_documentation(visibility: internal)
public struct WorkingActor<Fake> {
    /// The actor a spy with no fake runs on, one for each spy.
    private actor Spare { }

    private let fake: WorkingFake<Fake>
    /// The fake, or a spare actor: a spy's executor is this one's, so the spy keeps it alive.
    private let host: any Actor

    /// The fake, which an unscripted call goes to. Stops when there is none, like
    /// ``WorkingFake/called``.
    public var called: Fake {
        fake.called
    }

    /// The executor the spy runs on.
    public var unownedExecutor: UnownedSerialExecutor {
        host.unownedExecutor
    }

    /// Holds no fake, for a spy that runs on an executor of its own.
    public init() {
        fake = WorkingFake(nil)
        host = Spare()
    }

    /// Holds `fake`. `actor` is the same actor, whose executor the spy then runs on.
    public init(_ fake: Fake, on actor: any Actor) {
        self.fake = WorkingFake(fake)
        host = actor
    }
}

/// Checked by the compiler: it holds only the fake and an actor, and never changes them.
extension WorkingActor: Sendable where Fake: Sendable { }
