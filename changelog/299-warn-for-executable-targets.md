### Added

- `GenerateSpiesPlugin` warns when a test target in a package depends on an executable target that holds a protocol marked `// understudy:spy`. The plugin reads only library targets, so the protocol got no spy and nothing said why.
