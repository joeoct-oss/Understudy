#!/usr/bin/env python3
#
#  check-macro-work.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Fails when the macros take more work than another commit's, and the pull request doesn't say why.

The work is the count of instructions the macros take for each file of Benchmarks/Corpus/. Two
counts of one version repeat almost exactly, so a small growth shows that a time on a shared machine
hides.
scripts/compare-benchmarks.py counts both sides on this machine. No count is recorded, so a new
compiler or swift-syntax changes nothing here.

- A file whose count grew by more than ALLOWED percent needs a reason: a line in the pull request's
  body that starts with "Macro work:" and says why the growth is worth it.
- The body is read from GitHub, so a job that failed passes when it is run again after the line was
  added, with no new push.

It needs Linux with valgrind, and PULL_REQUEST, GITHUB_REPOSITORY and GITHUB_TOKEN set, as in CI.
Without PULL_REQUEST there is no body, so any such growth fails.

Usage: scripts/check-macro-work.py <git ref>
       scripts/check-macro-work.py --self-check   runs its own cases and exits
"""

import json
import os
import re
import subprocess
import sys
import urllib.request
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
# How far a count may grow with no reason given, in percent.
ALLOWED = 2
# The status scripts/compare-benchmarks.py ends with when a count grew by more than that.
TOO_MUCH_MORE = 3
# The line that gives the reason, with a word after it. One in an HTML comment doesn't show, so
# comments are taken out first.
REASON = re.compile(r"^Macro work:[ \t]*(\w.*)$", re.MULTILINE)
COMMENT = re.compile(r"<!--.*?-->", re.DOTALL)


def reason_in(body: str) -> str | None:
    """Returns the reason the pull request's `body` gives for more macro work, or None."""
    found = REASON.search(COMMENT.sub("", body.replace("\r\n", "\n")))
    return found[1].strip() if found else None


def pull_request_body() -> str:
    """Returns the body of the pull request CI runs for as it is now, or "" without one."""
    number = os.environ.get("PULL_REQUEST", "")
    if not number.isdecimal():
        return ""
    request = urllib.request.Request(
        f"https://api.github.com/repos/{os.environ['GITHUB_REPOSITORY']}/pulls/{number}",
        headers={"Authorization": f"Bearer {os.environ['GITHUB_TOKEN']}", "Accept": "application/vnd.github+json"},
    )
    with urllib.request.urlopen(request, timeout=30) as response:  # noqa: S310 - the address above is HTTPS
        return json.load(response)["body"] or ""


def self_check() -> None:
    """Runs the script's own cases, and exits with a failure when one doesn't hold."""
    cases = {
        "Part of #1\n\nMacro work: each spy now checks its fake\n": "each spy now checks its fake",
        "Macro work: a reason\r\nMore text": "a reason",
        "Macro work:\nNo reason on the line": None,
        "Macro work: \n": None,
        "The Macro work: line isn't at the start": None,
        "<!-- Macro work: why -->": None,
        "": None,
    }
    failed = [body for body, reason in cases.items() if reason_in(body) != reason]
    if failed:
        sys.exit(f"error: these cases failed: {failed}")
    print("Every case passed.")


def main() -> None:
    """Counts the macros' work beside the commit named, and asks for a reason when it grew."""
    if len(sys.argv) != 2:
        sys.exit("usage: scripts/check-macro-work.py <git ref> | --self-check")
    if sys.argv[1] == "--self-check":
        self_check()
        return
    comparison = ["scripts/benchmark.sh", "--compare", sys.argv[1], "--only", "instructions"]
    status = subprocess.run([*comparison, "--most-more", str(ALLOWED)], cwd=ROOT, check=False).returncode
    if status == TOO_MUCH_MORE:
        reason = reason_in(pull_request_body())
        if reason is None:
            sys.exit(
                f"error: the macros take over {ALLOWED}% more work for a file of the corpus: see the rows that say"
                ' "more". Cut the work, or add a line to the pull request\'s body that starts with "Macro work:" and'
                " says why it is worth it, then run this job again."
            )
        print(f"The macros take more work, and the pull request says why: {reason}")
    elif status != 0:
        sys.exit(status)
    else:
        print(f"No file of the corpus takes over {ALLOWED}% more work.")


if __name__ == "__main__":
    main()
