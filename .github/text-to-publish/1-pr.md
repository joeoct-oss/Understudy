kind: pull-request
title: [Fix] [Spies] Keep nonisolated on the property of an actor protocol's spy
head: fix/326-nonisolated-property-of-an-actor-spy
base: main
---
Closes joeoct-oss/Understudy-planning#326
Part of joeoct-oss/Understudy-planning#325

## What changed and why

**Step 3 of 6** of the plan [Spies that don't build](https://github.com/joeoct-oss/Understudy-planning/blob/main/plans/325-spies-that-do-not-build.md).

The spy of `protocol Printer: Actor` with `nonisolated var name: String { get }` didn't build: the macro wrote the property without `nonisolated`, so it "crosses into actor-isolated code". Functions and subscripts kept the word.

**The property now goes through the one place that already adds the word** for the `id` of `Identifiable`, so it is never written twice.

A property of a protocol on a global actor, such as `@MainActor protocol Store`, keeps today's form, which already builds. Such a protocol can't be an actor, so the two never meet. No public API change.

The shape is also in the macros' accepted fixtures: the `Ledger` actor protocol in `Tests/UnderstudyMacrosTests/Fixtures/AcceptedDoubles.swift` ("actors") gained a `nonisolated` property.

**Nothing that built before is written differently**, so this is not a breaking change, and the changelog entry says so. Two `nonisolated` shapes in an actor protocol did build and keep today's form: a `static` property, which is off the actor anyway, and one with `get async`, whose callers wait. A property with `get throws` never built and gets the word like a plain one.

The counts in `Benchmarks/generated-code-budget.txt` went up only because the fixtures and tests gained these properties, measured with `scripts/check-generated-code.sh`.

## Tests

- *An actor protocol's nonisolated properties are read and set on its spy without await* (`IsolationDoubleTests.swift`): failed to build before the change.
- *An actor protocol's nonisolated async and static properties answer and count their reads* (`IsolationDoubleTests.swift`): keeps the two shapes that built before working. It passed before the change too.
- *A nonisolated function, property, subscript and id answer from the actor without await* (`ActorSpyForwardingTests.swift`): now has a property, which goes to the working actor after `init(forwardingTo:)`.

- [x] Each new or changed test names the promise it pins and reaches the code only the way its user does: no `@testable`, private state, internal counts or sleeps
- [x] The tests were written first and failed before the change, except the async and static one named above, or no test is needed (say why above)
- [ ] Every required check passed on the head commit

## Docs and CHANGELOG

- [x] Changelog entry added as `changelog/<issue>-<words>.md` (a release PR joins those files into `CHANGELOG.md`), or no entry because ... (only when `CHANGELOG.md`, `Sources/` and `Package.swift` are all unchanged)
- [x] Every doc that states what this changes is updated in this pull request, or none does: no page states it
- [x] Every new public symbol has a doc comment

## Checklist

- [x] Code follows the organization's shared rules and Understudy's own in `.coderabbit/instructions/`, including a reason for every protocol conformance
- [x] No tool or AI attribution in this body, the commits or the files
