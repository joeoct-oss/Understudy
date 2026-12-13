---
id: shell
paths:
  - "**/*.sh"
---

# Shell scripts

The shared shell rules come from the organization's code guidelines. Report each broken rule as an
inline should-fix finding (major severity). ShellCheck runs in CI's fast checks and owns its rules,
so don't repeat its findings.

Layout is shfmt's, set in `.editorconfig`; don't raise it. Skip the rules that `shell.md` tags
`tool:`.

Understudy's own rules:

- Scripts run on Linux CI, and the ones a contributor runs also run on a Mac, so they use no
  GNU-only or BSD-only flags.
- The file header is the "New source files carry the author header" pre-merge check's, so don't
  repeat it inline.
- Flag a change that weakens the coverage gate in `scripts/check-coverage.sh` (any line of
  `Sources/` that no test runs must still fail it) or the generated-code budget in
  `Benchmarks/generated-code-budget.txt`.
