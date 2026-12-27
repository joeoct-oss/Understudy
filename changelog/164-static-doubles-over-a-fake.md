### Added

- The static functions of a class or an actor of your own can stand in front of a working type, in one test: with `@GenerateSpies(forwardingTo: (any FeatureFlags).self)`, `SpyFeatureFlags.forwardStatics(to: LiveFeatureFlags.self)` passes each `@Spied static` or `class` function the test scripts no answer for on to that type. A double with only static functions takes the argument too. Each `@Spied` static function of such a double must be one of the protocol's, written as it writes it: put any other in a double of its own. A static `@SpiedProperty` stays with the double.
