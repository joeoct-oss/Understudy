### Fixed

- In an Xcode project, `GenerateSpiesPlugin` no longer guesses which files a local package's module has when its `Package.swift` declares the target twice in two ways, such as under an `#if` and its `#else`. It took the first one, so the spies could come from files the build doesn't compile. It now gives the warning that asks for the module's folder in `understudy-spies.txt`, as it does for a product declared twice with different targets.
