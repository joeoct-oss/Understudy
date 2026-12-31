### Fixed

- The spy of a `public` or `package` protocol now builds when a function or a subscript has something on the line above it: an attribute such as `@discardableResult`, `@MainActor` or `@available(...)`, an `#endif`, or `static`. The macro wrote the access level straight after it, which gave "unknown attribute 'discardableResultpublic'". `GenerateSpiesPlugin`, which writes its spies with the same code, is fixed too. Not a breaking change: these spies never built before.
