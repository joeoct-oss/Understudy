### Added

- The spy of an actor protocol can stand in front of a working actor: `NoteStoreSpy(forwardingTo: MemoryNoteStore())` has the `init(forwardingTo:)` other protocols' spies have, whether `@GenerateSpies` or `GenerateSpiesPlugin` writes it. Functions and subscripts, throwing, `async` and `nonisolated` ones included, and properties with a plain `get` go to the actor unless the test scripts an answer, and the spy's calls are still read without `await`. A spy that passes on a requirement that isn't `async` or `nonisolated` runs on its actor's executor, so it needs no `await` to reach it. A requirement no other actor can hand over, such as a `rethrows` function with a throwing closure or a function that isn't `async` with an `inout` parameter, stays with the spy, and the initializer takes its first answer when it needs one. The guide *Spy on a working fake* lists them all.

### Changed

- **Breaking**, only for the spy of an actor protocol that you extend with an `unownedExecutor` of your own: `@GenerateSpies` and `GenerateSpiesPlugin` now write one in the spy when the protocol has a requirement on the actor that isn't `async`, so remove yours. With no fake, such a spy runs on the executor of a plain actor it keeps to itself. Its calls still run one at a time, and a test reads its spies as before.
