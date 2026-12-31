### Changed

- `Fixture` finds a file sooner in a large bundle: it asks the disk only about the files that have the name, not about every JSON file the bundle holds. Decoding a fixture from a bundle of 500 takes 3.3 ms instead of 5.1 ms.
