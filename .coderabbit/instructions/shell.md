---
id: shell
paths:
  - "**/*.sh"
---

# Shell scripts

The shared shell rules come from the organization's code guidelines. Report each broken rule as an
inline should-fix finding (major severity), and post every ShellCheck finding of warning or error
level inline.

Understudy's own rules:

- Scripts run on Linux CI, and the ones a contributor runs also run on a Mac, so they use no
  GNU-only or BSD-only flags.
- The file header names the file, Understudy, "Created by Yousef Mohamed" and the MIT copyright
  line.
- Flag a change that weakens the coverage gate in `scripts/check-coverage.sh` (any line of
  `Sources/` that no test runs must still fail it) or the generated-code budget in
  `Benchmarks/generated-code-budget.txt`.
