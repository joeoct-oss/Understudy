### Fixed

- Test targets with many `@GenerateSpies` doubles no longer build slower than on 1.6.0. 1.7.0 made the macro write more code, and swift-syntax then laid all of it out a second time. The macro now lays its code out itself and turns that step off. The code it writes is the same but for white space, so this isn't a breaking change. The files `GenerateSpiesPlugin` writes are indented now too.
