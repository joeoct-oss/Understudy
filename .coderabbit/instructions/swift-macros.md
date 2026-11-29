---
id: swift-macros
paths:
  - "Sources/*Macros/**/*.swift"
---

# Macro implementation

swift-syntax macro implementation. Flag fatalError, preconditionFailure, try!, as! or force-unwraps on the user's syntax; emit a Diagnostic with a clear message that says what to do instead, plus a FixIt when the correction is mechanical. Flag generated code that names types without qualification where user code could shadow them (write Swift.Int and Understudy.Spy, not Int or Spy). Flag an attached macro whose names: list misses a member it generates. Flag generated code a person wouldn't write by hand: the code a macro writes reads like a double written by hand. Flag swift-syntax APIs newer than the lowest swift-syntax Package.swift allows that are not behind #if canImport(SwiftSyntaxNNN). Flag file, environment, process or network access: the plugin only reads the syntax it is given. A change in what a public macro generates is a public API change. Flag a change to what a macro accepts, refuses or generates that no test pins: a newly accepted spy shape goes in Tests/UnderstudyMacrosTests/Fixtures/ and is used in source by a test in Tests/UnderstudyTests/; a new @Sample shape is pinned in SampleExpansionTests and SampleTests.swift; a new or changed diagnostic is checked with its message, line, column and fix-it; unless the description says why, such as a refactor that keeps scripts/compare-expansions.sh output the same. Braces and spacing inside the code strings a macro emits follow what the expansion needs, not the source style.

Also flag, from the swift-syntax documentation and the macro proposals (SE-0382, SE-0389,
SE-0397):

- A helper name the expansion introduces that doesn't come from `context.makeUniqueName`, where
  it could clash with a name in the user's code.
- Code that decides from how a type is spelled (a type alias or a module-qualified name spells
  it differently) without a diagnostic for the shapes it can't tell apart: a macro sees syntax,
  never types.
- A generated member that drops the access level, `@available` attributes or generic `where`
  clauses the declaration it implements needs.
- An expansion that depends on dictionary or set order, or on anything but its input syntax: the
  same input always gives the same output.
