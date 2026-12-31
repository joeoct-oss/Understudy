### Fixed

- The spy of an actor protocol with a `nonisolated` property, such as `nonisolated var name: String { get }`, now builds. The macro left out the property's `nonisolated`, which gave "conformance of 'PrinterSpy' to protocol 'Printer' crosses into actor-isolated code". A test reads the property without `await`, and after `init(forwardingTo:)` it gives the working actor's value. Functions, subscripts and the `id` of `Identifiable` already worked.
