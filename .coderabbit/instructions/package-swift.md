---
id: package-swift
paths:
  - "Package.swift"
---

# Package.swift

Flag: swift-tools-version above 6.0; swiftLanguageVersions instead of swiftLanguageModes; a raised platform minimum (semver-major), unless the pull request is for the next major version and its CHANGELOG entry says it breaks; defaultIsolation or any other Swift 6.2-only setting, except an upcoming feature from a newer compiler behind `#if compiler(>=...)`, which is allowed while Swift 6.0 still builds; unsafeFlags; exact, branch or revision dependency requirements; a swift-syntax range narrower than before or narrower than the majors the supported toolchains ship; a new dependency.
