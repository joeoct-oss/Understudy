### Added

- An actor double can stand in front of a working fake: `@GenerateSpies(forwardingTo: (any NoteStore).self)` on an actor gives it the `init(forwardingTo:)` a class gets. `@Spied` functions and subscripts go to the fake unless the test scripts an answer. In front of an actor protocol, the double runs on its fake's executor; in front of an ordinary protocol with `async` requirements, it awaits a fake that is `Sendable`. A `@SpiedProperty` stays with the double, and an actor that writes its own `unownedExecutor` is refused when the macro has to write it.
