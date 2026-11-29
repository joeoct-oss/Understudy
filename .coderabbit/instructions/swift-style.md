---
id: swift-style
paths:
  - "**/*.swift"
---

# Swift code style

Shared code style. Report each broken rule here as an inline should-fix finding (major severity) that names the rule, never as a nitpick. CI's fast checks run swift-format and SwiftLint
(`scripts/lint.sh`), which catch most of these; review catches what they miss and what no tool can
judge. Apply a rule only to the lines the pull request adds or changes: existing code is not
restyled as a side effect.

## File and names

- An added or renamed file opens with the seven-line file header in
  `.gitar/rules/file-headers.md`: `//`, the file's own name, Understudy, `//`, "Created by Yousef
  Mohamed <youseef.elserwey@gmail.com>.", "Copyright © <year> Yousef Mohamed. MIT License." and
  `//`. Source fixtures in test string literals are not files.
- A new file declares one top-level type, named like the file; nested types are fine.
- Every name says what it holds or does, in 3 to 40 characters: no one- or two-character name for
  a variable, constant, parameter, property, closure parameter or loop variable, no `$0` or other
  shorthand closure argument, and no `Manager`, `Helper` or `Util` in a type name. A name a
  protocol or outside API dictates, such as Identifiable's `id`, is exempt.

## Layout

- Empty braces have one space inside, `{ }`, never `{}` (empty collection literals and braces
  inside string literals or test source fixtures are not braces).
- A type or extension with members opens its brace on the declaration line, puts each member on
  its own line and lists one enum case per line.
- Every body (function, initializer, accessor, if, guard, for, switch, do, catch, defer) goes on
  its own lines; only `{ }`, `{ get }`-style accessor listings and a closure argument whose body
  is one short expression may stay on one line.
- A blank line separates member groups (stored properties, initializers, functions, nested types)
  and every member with a body; members without a body may sit together.
- Members come in this order: enum cases, type aliases and associated types, nested types, static
  properties, stored properties, computed properties, initializers and deinit, static functions,
  functions and subscripts. Related properties sit together, and functions follow the order they
  call each other.
- Comment lines (`//` and `///`) end by column 100, code lines by 120; a URL may run long.
- A parameter list or call that doesn't fit puts each parameter or argument on its own line with
  `)` alone on the last line.
- A switch case's body goes on the line below its label, and a case body of more than one
  statement moves into a named function.

## Expressions

- No nested call and no `map`, `filter`, `compactMap`, `flatMap`, `reduce` or `sorted` inside a
  call's arguments: bind the result to a named constant first. Simple property access or one
  optional chain may stay inline.
- No array, dictionary or set literal, empty ones included, inside a call's arguments or a
  comparison in `#expect`: name it with `let` first. An empty literal (`[]`, `[:]`) may be a
  parameter's default value.
  `Package.swift` is the exception.
- A chained higher-order expression whose type isn't obvious gets an explicit type annotation.
- No nested ternaries.

## Comments, in `Sources/` only

These apply to `Sources/` (outside the DocC catalog) and not to tests or DocC tutorial and guide example files (`Sources/Understudy/Understudy.docc/Resources/` and `Tests/UnderstudyTests/Guides/`), where
they made findings with no fix that mattered:

- Within one type either every member has a `///` doc comment or none does; public API documents
  every member. A `///` summary adds to the function's name, with `- Parameter`, `- Returns` and
  `- Throws` where the signature leaves them unclear.
- Every protocol conformance and generic constraint is listed with its reason in the comment above
  the type (the doc comment for public API).

## Values

- `let` by default: value types have only `let` fields, no `mutating` functions, no `lazy var`, no
  `inout` for the package's own types, no stored static or global `var`, and every remaining stored
  or local `var` has a comment above it that says "`var` because" and names what changes it.
- Three or more related values passed together become a named type.

DocC tutorial and guide example files (`Sources/Understudy/Understudy.docc/Resources/` and `Tests/UnderstudyTests/Guides/`) follow the naming and layout rules above, since readers copy them.
