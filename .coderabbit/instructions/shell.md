---
id: shell
paths:
  - "**/*.sh"
---

# Shell scripts

Bash scripts, run on Linux CI with no Mac. Report each broken rule as an inline should-fix finding (major severity), and post every ShellCheck finding of warning or error level inline. The file starts with #!/usr/bin/env bash, the file header (file name, Understudy, "Created by Yousef Mohamed" and the MIT copyright line), a comment that says what the script does and how to run it, and set -euo pipefail. Flag GNU-only or BSD-only flags where the script may also run on a Mac, unquoted expansions, eval or bash -c on an argument or other outside input, rm -rf on a variable not checked to be non-empty (use "${dir:?}"), cd without a check, a loop over ls output, backticks instead of $( ), a download that doesn't use HTTPS and a pinned checksum, a temporary file not made with mktemp, an error message not sent to stderr, and an exit status that hides a failure. Flag a variable or function name of one or two characters, or one that doesn't say what it holds. Flag a change that weakens the coverage gate (any line of Sources/ that no test runs must still fail it), the size limits in scripts/check-structure.py or the generated-code budget.
