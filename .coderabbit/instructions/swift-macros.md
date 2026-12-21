---
id: swift-macros
paths:
  - "Sources/*Macros/**/*.swift"
  - "Sources/UnderstudySpyWriting/**/*.swift"
---

# Macro implementation

The shared Swift macro rules and Understudy's macro diagnostics check (no crash on the user's
syntax, module-qualified type names, the `names:` list and the swift-syntax version guard) are
Gitar's, so don't repeat them. Behaviour tests and breaking changes are the "Macro changes come
with behaviour tests" and "Breaking change recorded" pre-merge checks. Report each broken rule
below as an inline should-fix finding (major severity), never as a nitpick.

Understudy's own rules:

- Flag generated code a person wouldn't write by hand: the code a macro writes reads like a double
  written by hand.
- Braces and spacing inside the code strings a macro emits follow what the expansion needs, not
  the source style.
