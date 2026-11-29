---
title: "Checks are never silenced"
description: "No test, lint rule or CI check is skipped, disabled or loosened to get a pass"
type: check
when: "PRs that change tests, lint settings, CI workflows or the scripts CI runs"
actions: "Mark the check unmet and name each silenced check and the line that silences it"
---

# Checks are never silenced

A failing check is fixed, not switched off. The check is met when the pull request does none of
these without a reason written beside the change and in the pull request description:

- Disables, skips or deletes a test (`.disabled`, `withKnownIssue` around a real failure, a test
  removed while the code it covered stays), or loosens an expectation so the old bug would pass.
- Adds a `swiftlint:disable`, `# noqa`, `# type: ignore` or rumdl ignore, adds a finding to
  `.swiftlint-baseline.json`, or turns a rule off in `.swiftlint.yml`, `ruff.toml` or
  `.rumdl.toml`.
- Lowers a threshold: coverage in `scripts/check-coverage.sh`, the generated-code budget in
  `Benchmarks/generated-code-budget.txt`, or a benchmark limit.
- Makes a required CI job pass without running its work: `continue-on-error`, `|| true`, an
  `if:` that skips the job on pull requests, or a path filter that leaves out files it checks.

A reason names why the check is wrong for this case, not that it failed.
