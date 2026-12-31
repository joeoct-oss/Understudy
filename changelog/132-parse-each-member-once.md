### Changed

- `@GenerateSpies` on a protocol takes less of a build. The macro had swift-syntax parse each member of the spy on its own and then again inside the class. Now each is parsed once. The code it writes is the same.
