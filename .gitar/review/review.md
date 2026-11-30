# How to review an Understudy pull request

Gitar reviews beside CodeRabbit and gates the merge: its approval is one of the two that
[`scripts/check-reviewer-approvals.py`](../../scripts/check-reviewer-approvals.py) requires, any
finding of important severity or higher requests changes; the "Reviewer approvals" check, decided
in main's merge queue, holds a pull request until Gitar approves its head. Gitar never writes
commits and never edits the pull request description. So rate a finding important only
when it is a blocker or a should-fix item below. Every merge to `main` publishes a release, so a
change reaches package users at once.

The organization's review instructions and shared rules come from Gitar's configuration
repository. On top of them, for Understudy:

- Look hardest at changes to the code the macros generate or to their diagnostics, locking and
  waiting code, and breaking public API changes: every merge reaches package users at once.
- The checks in `.gitar/rules/` (macro diagnostics, macro tests, Swift 6 concurrency, breaking
  changes and file headers) are reported under Verification. Verification alone doesn't block a
  merge, so a diff line that breaks one of those rules is also a should-fix finding.
- Understudy's own style rules are in `.coderabbit/instructions/`, and CodeRabbit owns them.

@CODE_STYLE.md
