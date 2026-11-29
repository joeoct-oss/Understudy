---
id: python
paths:
  - "**/*.py"
---

# Python scripts

Python 3 scripts that use only the standard library and run with python3 -I on the CI runner's Python. Report each broken rule as an inline should-fix finding (major severity), never as a nitpick. Ruff runs in CI's fast checks with ruff.toml. The file starts with #!/usr/bin/env python3, the file header (file name, Understudy, "Created by Yousef Mohamed" and the MIT copyright line) and a module docstring that says what the script does, why and how to run it. Flag: a third-party import; eval, exec or pickle on any input; subprocess with shell=True, os.system or a command built by joining strings (pass a list); a subprocess call whose failure is ignored (use check=True or read the return code); a bare except or an except that swallows the error; a file opened without with, or read or written without encoding="utf-8"; a mutable default argument; == None or != None; unused imports and several imports on one line; a hard-coded password, token or key; os.path where pathlib reads better; a script that exits 0 after a failure or prints an error to stdout instead of stderr; code at module level instead of in a main() called under if __name__ == "__main__"; a function longer than about 40 lines (not a function that is one flat table of test cases or data: split it only when it holds logic) or a name that doesn't say what it holds, one or two characters included (loop and comprehension variables too). Comment and docstring lines end by column 100, code lines by 120.

Flag a change that weakens the size limits in `scripts/check-structure.py`.

Also, for added or changed functions (PEP 8, PEP 257, the Google Python Style Guide): type hints
on every parameter and return value; a docstring whose first line says what the function does,
with Args, Returns and Raises sections where they aren't obvious; constants in UPPER_CASE at module
level; an early return over a nested branch.
