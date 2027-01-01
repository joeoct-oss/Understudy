---
id: package-swift
paths:
  - "Package.swift"
---

# Package.swift

Flag: swift-tools-version above 6.2; swiftLanguageVersions instead of swiftLanguageModes; a raised platform minimum (semver-major); defaultIsolation; a setting only a Swift newer than 6.2 has, except an upcoming feature from a newer compiler behind `#if compiler(>=...)`, which is allowed while Swift 6.2 still builds; unsafeFlags; exact, branch or revision dependency requirements; a swift-syntax range narrower than before or narrower than the majors the supported toolchains ship; a new dependency.
