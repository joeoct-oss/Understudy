# How to review an Understudy pull request

Gitar reviews beside CodeRabbit and gates the merge: its approval is one of the two that
[`scripts/check-reviewer-approvals.py`](../../scripts/check-reviewer-approvals.py) requires, any
finding of important severity or higher requests changes; the "Reviewer approvals" check, decided
in main's merge queue, holds a pull request until Gitar approves its head. That script's header
says when Bugbot's clean review counts in Gitar's place. Gitar never writes
commits and never edits the pull request description. So rate a finding important only
when it is a blocker or a should-fix item below. Every merge to `main` publishes a release, so a
change reaches package users at once.

The organization's review instructions and shared rules come from Gitar's configuration
repository, including which rules are Gitar's and which belong to a tool or to CodeRabbit. On top
of them, for Understudy:

- Look hardest at changes to the code the macros generate or to their diagnostics, and at locking
  and waiting code: every merge reaches package users at once.
- A failed check in a spy reports through `reportProblem`, which XCTest hears too, with the call
  and the source location, never a silent `return`.
- No existential or quadratic work in a path that runs per recorded call.
- The checks in `.gitar/rules/` are reported under Verification. Verification alone doesn't block
  a merge, so a diff line that breaks one of those rules is also a should-fix finding.
- Breaking-change records, macro behaviour tests and file headers are CodeRabbit's pre-merge
  checks, and Understudy's own style rules are in `.coderabbit/instructions/`. Don't repeat them.
