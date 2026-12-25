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
Sources/UnderstudySpyWriting/ or Sources/UnderstudySamplesMacros/. Otherwise judge only the shapes
and diagnostics the pull request's description names as newly accepted, refused, generated or
changed. Fail when one of those has no test: a newly accepted spy shape must be added to
Tests/UnderstudyMacrosTests/Fixtures/ and used in source by a test in Tests/UnderstudyTests/; a new
@Sample shape must be pinned in SampleExpansionTests and SampleTests.swift; a new or changed
diagnostic must be checked with its message, line, column and fix-it. Fail too when such a change
is in the diff and the description names none of its shapes or diagnostics. Never fail for a shape
or a combination of shapes the description doesn't name, such as one more container inside
another: the "Other macro shapes" check lists those without blocking. Pass a pure refactor when the
description says scripts/compare-expansions.sh output is unchanged. Never ask for
assertMacroExpansion with expandedSource or any whole-expansion comparison: the package tests macros
by behaviour on purpose. On a failure, name every shape and diagnostic that has no test at once, so
one more commit can answer the whole check.
