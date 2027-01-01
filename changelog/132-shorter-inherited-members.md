### Changed

- The spy of a protocol that inherits another takes less of a build. It answers each inherited requirement through the parent spy's own member, where the macro used to write that member's whole body a second time. It records and answers as before.

### Fixed

- A `@GenerateSpies(forwardingTo:)` class with a `@Spied` function that is `rethrows` for a throwing `@autoclosure` builds now. The function's written body lacked a `try`.
