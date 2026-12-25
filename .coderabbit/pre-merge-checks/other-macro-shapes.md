---
id: other-macro-shapes
name: "Other macro shapes"
mode: warning
report: platform
paths:
  - "Sources/*Macros/**/*.swift"
  - "Sources/UnderstudySpyWriting/**/*.swift"
---

# Other macro shapes

Pass if the pull request changes no Swift file under Sources/UnderstudyMacros/,
Sources/UnderstudySpyWriting/ or Sources/UnderstudySamplesMacros/, or is a pure refactor whose
description says scripts/compare-expansions.sh output is unchanged. Otherwise warn when the change
also alters what a macro accepts, refuses or generates for a shape the description doesn't name and
no test covers it. List at most five such shapes, the likeliest in a user's code first, each with
the line that changes it. The ones the description names belong to "Macro changes come with
behaviour tests", so leave them out.
