---
id: public-symbols-documented
name: "Public symbols documented"
mode: error
report: coderabbit
paths:
  - "Sources/**/*.swift"
---

# Public symbols documented

Fail if the PR adds or changes a public or open declaration (type, function, initializer, property, subscript, case, macro or associated type) that has no /// doc comment saying what it does for the caller. Internal and private declarations, tests and Package.swift are out of scope.
