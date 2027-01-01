### Added

- `FixtureNameAmbiguous` has a public `init`, as the other fixture errors have.

### Changed

- **Breaking:** `PropertySpy.setIsForwarded(_:)` is now `shouldForwardSet(of:)`, which says what it answers: whether a double in front of a working fake should set the fake too. Only a double written by hand calls it, and Xcode offers the new name.
- `WorkingFake`, `WorkingActor`, `WorkingFakeType` and `FakeOnAnyActor` are left out of the docs. They are public only for the code `@GenerateSpies` writes.
