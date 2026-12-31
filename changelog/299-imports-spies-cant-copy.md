### Fixed

- `GenerateSpiesPlugin` no longer copies `@_implementationOnly`, `@_exported` and `@_spiOnly` from the imports of a marked protocol's file into the test target. The first made the compiler warn that the module was imported in two ways, the second passed the module on to whoever imports the target, and the third needs a compiler flag.
