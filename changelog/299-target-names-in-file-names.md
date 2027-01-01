### Fixed

- `GenerateSpiesPlugin` now names the files it writes after the target's name as an identifier, so a target called `App/Tests` or `App Tests` in Xcode gets its spies in the plugin's own folder. A `/` in the name used to put them in a folder the build didn't make.
