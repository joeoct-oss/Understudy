### Fixed

- In an Xcode project, `GenerateSpiesPlugin` reads a local package's target that its `Package.swift` keeps in a variable typed `Target` or `[Target]`, whichever way the value is chosen: with `?:`, `if` or `switch`. A dependency on a target, written in a statement after that variable, isn't taken for a second declaration.
