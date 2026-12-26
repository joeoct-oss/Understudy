<!--
Title: "[Purpose] [Area] What changes", such as "[Fix] [Clock] Stop the hop". The area names the
epic or feature the pull request belongs to, spelled as earlier pull requests spell it. The
purposes, and the type label each one sets, are in scripts/check-pr-rules.py.
Fill in every section. The required "Pull request rules" check holds the merge while a section
is missing, or while "What changed and why" or "Tests" still holds only this template's text.
Write "not needed, because ..." instead of deleting a section or a line. The comments can stay;
they don't show on the page. Main's merge queue squashes every pull request into one commit.
Open the pull request as a draft and ask for review with the review-when-green label, not the
Ready for review button: the Review gate marks it ready once the head is formatted, linted and
builds, and turns it back into a draft on each push until that push does (scripts/review-gate.sh).
Gitar reviews a push that lands while the pull request is ready, so before pushing a fix, turn it
into a draft yourself and check it carries review-when-green, which the gate needs to mark it ready.
-->

Closes <owner/repo>#<issue>
<!-- One issue per pull request: one "Closes" line, plus a "Part of <owner/repo>#<n>" line for
each larger issue this is a step of. A step of a larger issue may have only "Part of" lines. -->

## What changed and why

<!-- Each change and the reason for it, so the diff needs no guessing. Flag any public API
change, and say whether it is breaking. -->

## Tests

<!-- The promise each new or changed test pins, by its display name, or why no test is
needed. -->

- [ ] Each new or changed test names the promise it pins and reaches the code only the way its user does: no `@testable`, private state, internal counts or sleeps
- [ ] The tests were written first and failed before the change, or no test is needed (say why above)
- [ ] Every required check passed on the head commit

## Docs and CHANGELOG

- [ ] Changelog entry added as `changelog/<issue>-<words>.md` (a release PR joins those files into `CHANGELOG.md`), or no entry because ... (only when `CHANGELOG.md`, `Sources/` and `Package.swift` are all unchanged)
- [ ] Every doc that states what this changes is updated in this pull request, or none does
- [ ] Every new public symbol has a doc comment

## Checklist

- [ ] Code follows the organization's shared rules and Understudy's own in `.coderabbit/instructions/`, including a reason for every protocol conformance
- [ ] No tool or AI attribution in this body, the commits or the files
