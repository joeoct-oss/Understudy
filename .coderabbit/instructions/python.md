---
id: python
paths:
  - "**/*.py"
---

# Python scripts

The shared Python rules come from the organization's code guidelines. Report each broken rule as
an inline should-fix finding (major severity), never as a nitpick. Ruff runs in CI's fast checks
with `ruff.toml`.

Understudy's own rules:

- Scripts use only the standard library and run with `python3 -I` on the CI runner's Python.
- The file header names the file, Understudy, "Created by Yousef Mohamed" and the MIT copyright
  line.
- Comment and docstring lines end by column 100, code lines by 120.
- Flag a change that weakens the size limits in `scripts/check-structure.py`.
