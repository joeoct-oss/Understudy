---
title: "Errors are handled"
description: "Every error is handled, thrown or shown, never dropped"
type: check
when: "PRs that change Swift files under Sources/, or Python and shell scripts under scripts/"
actions: "Mark the check unmet and name each place an error is dropped"
---

# Errors are handled

An error that is dropped turns a failure into wrong behaviour later. The check is met when the
changed code keeps all of these:

- Swift: no `catch` block that ignores the error; `try?` only where `nil` is handled on purpose
  and a comment says why; no `try!` on an error that can happen; new errors are typed enums
  whose cases say what went wrong.
- Swift: a failed check in a spy reports through `Issue.record` with the call and
  the source location, never a silent `return`.
- Python: no bare `except:` or `except Exception: pass`; a script that fails exits non-zero
  with a message that says what failed.
- Shell: scripts start with `set -euo pipefail`, and a command whose failure is expected is
  handled on its own line, not hidden with `|| true` on work that matters.
