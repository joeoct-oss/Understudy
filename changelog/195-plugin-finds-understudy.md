### Changed

- `GenerateSpiesPlugin` asks for `Understudy` itself on every supported Swift version. A test target that depends only on another of the package's products, such as `UnderstudySamples`, gets the plugin's message on what to add. On Swift 6.0 it passed, and its spy files failed with "no such module 'Understudy'".
