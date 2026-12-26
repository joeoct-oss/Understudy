### Added

- A class double can stand in front of a working fake: `@GenerateSpies(forwardingTo: (any Store).self)` names the protocol the fake conforms to, and gives the class the `init(forwardingTo:)` a protocol's spy has. `@Spied` functions and subscripts and `@SpiedProperty` properties go to the fake unless the test scripts an answer; a set of a property the protocol doesn't let anyone set stays on the double. The argument is refused on an actor and on a protocol, whose spy has the initializer without it.
