### Fixed

- A class double's `rethrows` function that passes unscripted calls on to a working fake now builds when a line break or a comment stands between `nonisolated` and `func`. The macro wrote the two words as one, `nonisolatedfunc`.
