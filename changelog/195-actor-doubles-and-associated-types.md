### Changed

- An actor with `@GenerateSpies(forwardingTo: (any Repository<Item>).self)` takes a `Sendable` fake, as every other actor double does, so the protocol itself no longer has to inherit `Actor` or `Sendable`.
