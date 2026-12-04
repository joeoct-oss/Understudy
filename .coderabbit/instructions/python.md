---
id: python
paths:
  - "**/*.py"
---

# Python scripts

The shared Python rules come from the organization's code guidelines. Report each broken rule as
an inline should-fix finding (major severity), never as a nitpick. Ruff and pyright run in CI's
fast checks, with the shared settings `ruff.toml` and `pyrightconfig.json` extend, so skip every shared rule tagged `tool:`
that this repository runs: the tool reports it, and a passing tool wins over a finding. Check the
rules tagged `review` and the untagged ones.

Understudy's own rules:

- Scripts use only the standard library and run with `python3 -I` on the CI runner's Python.
- The file header names the file, Understudy, "Created by Yousef Mohamed" and the MIT copyright
  line. The exception is a shared file, whose header or docstring says "This is a shared file":
  an unchanged copy of one of the organization's shared scripts, such as
  scripts/fix-swift-style.py, whose header names its shared home (see the file-header pre-merge
  check).
