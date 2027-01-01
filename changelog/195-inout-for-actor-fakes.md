### Changed

- **Breaking:** An actor's spy passes a function that has an `inout` parameter and isn't `async` on to its working fake, as it already did with an `async` one. `init(forwardingTo:)` no longer takes a first answer for such a function: remove that argument. Where a test gave none, because the function returns nothing or its answer had a default, the calls reach the fake with no word from the compiler.
