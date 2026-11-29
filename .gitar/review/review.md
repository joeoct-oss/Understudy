# How to review an Understudy pull request

Gitar reviews beside CodeRabbit and gates the merge: its approval is one of the two that
[`scripts/check-reviewer-approvals.py`](../../scripts/check-reviewer-approvals.py) requires, any
finding of important severity or higher requests changes; the "Reviewer approvals" check, decided
in main's merge queue, holds a pull request until Gitar approves its head. Gitar never writes
commits and never edits the pull request description. So rate a finding important only
when it is a blocker or a should-fix item below. Every merge to `main` publishes a release, so a
change reaches package users at once.

- Report only blockers and should-fix items, each as one inline comment that names the rule it
  breaks and why. No praise, no recaps and no nitpicks.
- Look hardest at what the linters and SonarQube Cloud can't see: logic and behaviour bugs,
  races, security, changes to the code the macros generate or to their diagnostics, locking and
  waiting code, breaking public API changes, and tests that would pass with the bug.
- The checks in `.gitar/rules/` (macro diagnostics, macro tests, Swift 6 concurrency, breaking
  changes, file headers, silenced checks and error handling) are reported under Verification.
  Verification alone doesn't block a merge, so a diff line that breaks one of those rules is also
  a should-fix finding.
- Written code style rules (layout, naming, comments, member order) belong to CodeRabbit, which
  reads them from `.coderabbit/instructions/`. Don't repeat its style findings; raise style only
  where it hides a bug, such as a name that says the opposite of what the code does.

@CODE_STYLE.md
