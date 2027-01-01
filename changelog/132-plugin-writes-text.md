### Changed

- The spy plugin writes a module's spies in about a quarter of the time. Its tool parsed each spy it had just written, only to turn it back into the same text. The spies are the same.
- `@GenerateSpies` and `@Sample` take a little less of a build: they indent the code they write with less work.
