### Changed

- **Breaking:** An actor's spy passes a function that has an `inout` parameter and isn't `async` on to its working fake, as it already did with an `async` one. `init(forwardingTo:)` no longer takes a first answer for such a function: remove that argument.
