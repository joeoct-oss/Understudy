---
id: macro-changes-tested
name: "Macro changes come with behaviour tests"
mode: error
report: coderabbit
paths:
  - "Sources/*Macros/**/*.swift"
  - "Sources/UnderstudySpyWriting/**/*.swift"
---

# Macro changes come with behaviour tests

Pass if the pull request changes no Swift file under Sources/UnderstudyMacros/,
Sources/UnderstudySpyWriting/ or Sources/UnderstudySamplesMacros/. Otherwise fail when it changes
what a macro accepts, refuses or generates and no test pins the change: a newly accepted spy shape
must be added to Tests/UnderstudyMacrosTests/Fixtures/ and used in source by a test in
Tests/UnderstudyTests/; a new @Sample shape must be pinned in SampleExpansionTests and
SampleTests.swift; a new or changed diagnostic must be checked with its message, line, column and
fix-it. Pass a pure refactor when the description says scripts/compare-expansions.sh output is
unchanged. Never ask for assertMacroExpansion with expandedSource or any whole-expansion comparison:
the package tests macros by behaviour on purpose. Name each shape or diagnostic that has no test.
