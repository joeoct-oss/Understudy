### Fixed

- `GenerateSpiesPlugin` no longer breaks the build of an Xcode test target that links a module for some platforms only, such as a framework with a macOS filter. The spies of such a module were written for every platform, and their `import` failed on the ones the module is not built for. They are now written under the matching `#if`. Tests of another platform that used those spies, where the import happened to work, need the filter removed.
