#!/usr/bin/env python3
#
#  check-reviewer-approvals.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Fails a pull request until both review bots approve its head commit (Yousef, 2026-11-28).

Gitar and CodeRabbit are the reviewers that approve a merge, and a pull request stays blocked
until both have. Main's ruleset can ask for a number of approvals but can't name the reviewers,
so this script, run as the required "Reviewer approvals" check when main's merge queue tests the
pull request, and as "Reviewer approvals so far" on the pull request itself, is the one home for
these rules:

- Each reviewer in REQUIRED_REVIEWERS must approve. A reviewer is matched by its bot login and
  by GitHub's own Bot account type, which no person's account can have.
- A reviewer's standing is its latest review that approves, requests changes or was dismissed,
  as on GitHub's own page. A later review that only comments changes nothing.
- The approval must be of the pull request's head commit, read from GitHub when the check runs,
  not from the event that started it. Main's ruleset also dismisses approvals on each push.
- A person's approval never stands in for a bot's.
- The run summary says, for each reviewer, whether it approved, and if not, what it did last.
- Main's check runs the copy of this script on the pull request's base branch, so a pull
  request can't change the rule that holds it.
- The Auto-merge after approvals workflow runs main's copy too, before it puts a pull request
  back on auto-merge once both bots approved.

It only reads the pull request and its reviews through the API, and runs no code from them.
Python 3.12 and the GitHub CLI, both on the runner.

Usage: check-reviewer-approvals.py               reads GH_TOKEN, GITHUB_REPOSITORY and
                                                 PULL_REQUEST_NUMBER
       check-reviewer-approvals.py --self-check  runs its own cases and exits
"""

import json
import os
import shutil
import subprocess
import sys
from typing import Any

# Each required reviewer's login, and the name the summary gives it.
REQUIRED_REVIEWERS = {
    "coderabbitai[bot]": "CodeRabbit",
    "gitar-bot[bot]": "Gitar",
}
# The review states that set a reviewer's standing. COMMENTED and PENDING don't.
DECIDING_STATES = {"APPROVED", "CHANGES_REQUESTED", "DISMISSED"}
GITHUB_CLI = shutil.which("gh") or "gh"


def standing(reviews: list[dict[str, Any]], login: str, head_commit: str) -> tuple[bool, str]:
    """(approved, reason) for one reviewer. reviews is GitHub's list, oldest first."""
    deciding = [
        review
        for review in reviews
        if (review.get("user") or {}).get("login") == login
        and (review.get("user") or {}).get("type") == "Bot"
        and review.get("state") in DECIDING_STATES
    ]
    if not deciding:
        return False, "hasn't approved or requested changes yet"
    latest = deciding[-1]
    state = latest["state"]
    reviewed_commit = latest.get("commit_id") or ""
    if state == "CHANGES_REQUESTED":
        return False, f"requested changes on {reviewed_commit[:7]}"
    if state == "DISMISSED":
        return False, f"its review of {reviewed_commit[:7]} was dismissed, so it must review again"
    if reviewed_commit != head_commit:
        return False, f"approved {reviewed_commit[:7]}, not the head commit {head_commit[:7]}"
    return True, f"approved the head commit {head_commit[:7]}"


def verdict(reviews: list[dict[str, Any]], head_commit: str) -> tuple[bool, list[str]]:
    """(passed, lines): whether every required reviewer approved, and one line for each."""
    lines = []
    passed = True
    for login, name in REQUIRED_REVIEWERS.items():
        approved, reason = standing(reviews, login, head_commit)
        passed = passed and approved
        mark = "approved" if approved else "missing"
        lines.append(f"- {name} ({login}): {mark}, {reason}.")
    return passed, lines


def github_output(path: str, *, paginate: bool) -> str:
    """GET one API path with the runner's GitHub CLI, which reads the token from GH_TOKEN.

    Returns the JSON text gh printed. With paginate, it is a list of the pages.
    """
    arguments = [GITHUB_CLI, "api", "--method", "GET", path]
    if paginate:
        arguments[2:2] = ["--paginate", "--slurp"]
    # The arguments are this script's own: a fixed API path and a checked number.
    return subprocess.run(arguments, check=True, capture_output=True, text=True).stdout


def github_object(path: str) -> dict[str, Any]:
    """The JSON object one API path answers."""
    return json.loads(github_output(path, paginate=False))


def github_list(path: str) -> list[dict[str, Any]]:
    """Every item of a paginated API list, the pages joined into one."""
    pages = json.loads(github_output(path, paginate=True))
    return [item for page in pages for item in page]


def head_commit(repository: str, number: str) -> str:
    """The SHA of the pull request's head commit."""
    return github_object(f"repos/{repository}/pulls/{number}")["head"]["sha"]


def pull_request_reviews(repository: str, number: str) -> list[dict[str, Any]]:
    """Every review of the pull request, oldest first."""
    return github_list(f"repos/{repository}/pulls/{number}/reviews?per_page=100")


def write_summary(text: str) -> None:
    """Adds a line to the run summary, when the run has one."""
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a", encoding="utf-8") as summary:
            summary.write(text + "\n")


def run() -> None:
    """Checks the reviews of the pull request the environment names, and exits with the verdict."""
    number = os.environ["PULL_REQUEST_NUMBER"]
    if not number.isdigit():
        sys.exit(f"PULL_REQUEST_NUMBER isn't a number: {number!r}")
    repository = os.environ["GITHUB_REPOSITORY"]
    reviews = pull_request_reviews(repository, number)
    passed, lines = verdict(reviews, head_commit(repository, number))
    heading = (
        "Both review bots approved the head commit."
        if passed
        else "Waiting for both review bots to approve the head commit."
    )
    report = "\n".join([f"### Reviewer approvals: #{number}", "", heading, "", *lines])
    print(report)
    write_summary(report)
    if not passed:
        print(
            "::error::Gitar and CodeRabbit must both approve the head commit. On the pull "
            "request this check runs again after each review; a pull request the merge queue "
            "dropped joins it again once both have, through the Auto-merge after approvals "
            "workflow.",
            file=sys.stderr,
        )
        sys.exit(1)


HEAD = "a" * 40
OLD = "b" * 40


def review(login: str, state: str, commit: str = HEAD, account_type: str = "Bot") -> dict[str, Any]:
    """A review as the API returns it, with only the fields the verdict reads."""
    return {"user": {"login": login, "type": account_type}, "state": state, "commit_id": commit}


RABBIT = "coderabbitai[bot]"
GITAR = "gitar-bot[bot]"

# (reviews oldest first, expected pass, promise)
CASES = [
    ([review(RABBIT, "APPROVED"), review(GITAR, "APPROVED")], True, "both bots approving the head commit passes"),
    ([review(RABBIT, "APPROVED")], False, "CodeRabbit's approval alone fails"),
    ([review(GITAR, "APPROVED")], False, "Gitar's approval alone fails"),
    ([], False, "no reviews fail"),
    ([review(RABBIT, "APPROVED"), review(GITAR, "APPROVED", OLD)], False, "an approval of an older commit fails"),
    (
        [review(RABBIT, "APPROVED"), review(GITAR, "APPROVED"), review(GITAR, "CHANGES_REQUESTED")],
        False,
        "changes requested after an approval fail",
    ),
    (
        [review(RABBIT, "CHANGES_REQUESTED"), review(RABBIT, "APPROVED"), review(GITAR, "APPROVED")],
        True,
        "an approval after changes were requested passes",
    ),
    (
        [
            review(RABBIT, "APPROVED"),
            review(RABBIT, "COMMENTED"),
            review(GITAR, "APPROVED"),
            review(GITAR, "COMMENTED"),
        ],
        True,
        "a later comment-only review keeps the approval",
    ),
    (
        [
            review(RABBIT, "APPROVED"),
            review(GITAR, "APPROVED", OLD),
            review(GITAR, "DISMISSED", OLD),
            review(GITAR, "COMMENTED"),
        ],
        False,
        "a dismissed approval followed by only a comment fails",
    ),
    ([review(RABBIT, "APPROVED"), review(GITAR, "DISMISSED")], False, "a dismissed review fails"),
    (
        [review(RABBIT, "APPROVED"), review("JoeOCT91", "APPROVED", account_type="User")],
        False,
        "a person's approval doesn't stand in for Gitar's",
    ),
    (
        [review(RABBIT, "APPROVED"), review(GITAR, "APPROVED", account_type="User")],
        False,
        "an account that isn't a bot can't pass as one",
    ),
    (
        [review(RABBIT, "APPROVED"), {"user": None, "state": "APPROVED", "commit_id": HEAD}, review(GITAR, "APPROVED")],
        True,
        "a review from a deleted account is skipped",
    ),
]


def self_check() -> None:
    """Runs the script's own cases, and exits with a failure when one fails."""
    failures = 0
    for reviews, expected, promise in CASES:
        found, lines = verdict(reviews, HEAD)
        if found != expected:
            failures += 1
            print(f"FAIL: {promise}: expected {expected}, got {found}", *lines, sep="\n  ", file=sys.stderr)
    lines = verdict([review(RABBIT, "APPROVED", OLD)], HEAD)[1]
    if "not the head commit" not in lines[0] or "hasn't approved" not in lines[1]:
        failures += 1
        print("FAIL: the summary says why each reviewer is missing", *lines, sep="\n  ", file=sys.stderr)
    if failures:
        sys.exit(1)
    print(f"All {len(CASES) + 1} cases pass.")


def main() -> None:
    """Checks the pull request, or runs the self-check."""
    if sys.argv[1:] == ["--self-check"]:
        self_check()
    else:
        run()


if __name__ == "__main__":
    main()
