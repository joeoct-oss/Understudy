### Changed

- CI now fails a change that renames or removes a public macro or one of its argument labels, such as `forwardingTo:` of `@GenerateSpies(forwardingTo:)`. The comparison of the public API with the latest release sees no macro, so a test target now uses each one, and a new macro without a use there fails its test.
