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
- With --wait, as "Reviewer approvals so far" runs it, the check stays pending until both bots
  have finished reviewing the head commit, and only then passes or fails (Yousef, 2026-12-01). A
  bot has finished when its own check run on the head commit, the newest of that name from its
  app, has completed, or when it has no such check run there but has reviewed that commit, so a
  check run that never appears can't hold back the run that a review starts, nor the requeue
  that follows it. A failure before that would say a bot hadn't approved while it was still
  reviewing, and Gitar's CI analysis would post a "CI failed" comment that is wrong by the time
  it is read. It reads the head commit again each time it looks, and stops with nothing to
  decide, passing, once a push has replaced the commit it waited for, since that push's own run
  decides. A run started for a commit that a push had already replaced (EVENT_HEAD_SHA, the
  commit of the event that started it) stops the same way before it waits, so it never polls
  the new head beside that head's own run.
  A head commit both bots already approved passes at once, without waiting, so the Auto-merge
  after approvals run that a passing run starts is never held back. A draft stops with nothing
  to decide, passing, since neither bot reviews one (Yousef, 2026-12-04), and so does a pull
  request turned into a draft while it waits: the run that marking it ready starts decides. The
  workflow skips the job on a draft, so this is for one that became a draft after the run began.
  A read from GitHub that fails while it waits, such as a brief outage or a rate limit, counts
  as one more minute of waiting rather than a failure, so the run never turns red early; the
  first read and the last, at the deadline, still fail on an error.
  After WAIT_LIMIT_SECONDS it fails, naming the bot still reviewing.
- Main's check runs the copy of this script on the pull request's base branch, so a pull
  request can't change the rule that holds it.
- The Auto-merge after approvals workflow runs main's copy too, without --wait, after a "so far"
  run passed, with REQUIRED_HEAD_SHA set to the commit that run was for. It passes only when that
  commit is the head this run reads and both bots approved it, so its verdict and that commit are
  the same read.

It only reads the pull request, its reviews and the check runs on its head commit through the API,
and runs no code from them.
Python 3.12 and the GitHub CLI, both on the runner.

Usage: check-reviewer-approvals.py               reads GH_TOKEN, GITHUB_REPOSITORY and
                                                 PULL_REQUEST_NUMBER, and REQUIRED_HEAD_SHA
                                                 when set
       check-reviewer-approvals.py --wait        the same, after both bots finished reviewing;
                                                 also reads EVENT_HEAD_SHA when set
       check-reviewer-approvals.py --self-check  runs its own cases and exits
"""

import json
import os
import shutil
import subprocess
import sys
import time
from typing import Any

# Each required reviewer's login, and the name the summary gives it.
REQUIRED_REVIEWERS = {
    "coderabbitai[bot]": "CodeRabbit",
    "gitar-bot[bot]": "Gitar",
}
# Each required reviewer's own check run: the app that posts it and its name. It completes once
# the bot has finished reviewing the commit it is on.
REVIEW_CHECKS = {
    "coderabbitai[bot]": ("coderabbitai", "CodeRabbit"),
    "gitar-bot[bot]": ("gitar-bot", "Gitar"),
}
# How long --wait waits for both bots, and how often it looks. Gitar has taken up to about 16
# minutes to finish a review.
WAIT_LIMIT_SECONDS = 30 * 60
POLL_SECONDS = 60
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


def still_reviewing(latest_checks: dict[str, dict[str, Any] | None], reviewed: frozenset[str]) -> list[str]:
    """The names of the required reviewers that haven't finished reviewing the head commit.

    latest_checks holds, for each reviewer's login, the newest check run of its REVIEW_CHECKS name
    on the head commit, or None when there is none. A run that another app posted under the same
    name doesn't count. reviewed holds the logins that posted a review of the head commit: a bot
    with a review there and no check run of its own on it has finished, so a check run that never
    appears can't hold the decision back. The names keep REQUIRED_REVIEWERS' order.
    """
    reviewing = []
    for login, name in REQUIRED_REVIEWERS.items():
        app, _ = REVIEW_CHECKS[login]
        check = latest_checks.get(login)
        if check is None or (check.get("app") or {}).get("slug") != app:
            finished = login in reviewed
        else:
            finished = check.get("status") == "completed"
        if not finished:
            reviewing.append(name)
    return reviewing


def latest_review_checks(repository: str, commit: str) -> dict[str, dict[str, Any] | None]:
    """For each required reviewer, its newest check run on the commit, from its own app, or None."""
    latest: dict[str, dict[str, Any] | None] = {}
    for login, (app, check_name) in REVIEW_CHECKS.items():
        path = f"repos/{repository}/commits/{commit}/check-runs?check_name={check_name}&filter=latest&per_page=100"
        runs = [
            check for check in github_object(path).get("check_runs", []) if (check.get("app") or {}).get("slug") == app
        ]
        latest[login] = max(runs, key=lambda check: check.get("id", 0), default=None)
    return latest


def wait_for_reviews(repository: str, number: str, checked_head: str) -> str:
    """Waits until both bots have finished reviewing checked_head, the head commit.

    Returns "reviewed" once both have, "replaced" when a push replaced checked_head, before or
    while it waited, and "draft" for a draft or a pull request turned into one while it waited,
    since neither bot reviews a draft. Exits with a failure when WAIT_LIMIT_SECONDS pass first. A
    read from GitHub that fails while it waits counts as one more minute of waiting; the first
    read and the last one, at the deadline, still fail the run.
    """
    state = head_state(github_object(f"repos/{repository}/pulls/{number}"), checked_head)
    deadline = time.monotonic() + WAIT_LIMIT_SECONDS
    while state == "reviewable":
        last_look = time.monotonic() >= deadline
        reviewing = look_at_reviews(repository, number, checked_head, last_look=last_look)
        if not reviewing:
            return "reviewed"
        names = " and ".join(reviewing)
        if last_look:
            if head_commit(repository, number) != checked_head:
                return "replaced"
            minutes = WAIT_LIMIT_SECONDS // 60
            sys.exit(f"{names} hadn't finished reviewing {checked_head[:7]} after {minutes} minutes.")
        print(f"Waiting for {names} to finish reviewing {checked_head[:7]}.", flush=True)
        time.sleep(POLL_SECONDS)
        state = read_head_state(repository, number, checked_head)
    return state


def head_state(pull_request: dict[str, Any], checked_head: str) -> str:
    """Says "replaced" when a push replaced checked_head, "draft" for a draft, else "reviewable"."""
    if pull_request["head"]["sha"] != checked_head:
        return "replaced"
    if pull_request.get("draft"):
        return "draft"
    return "reviewable"


def read_head_state(repository: str, number: str, checked_head: str) -> str:
    """head_state of the pull request as it is now. A failed read keeps the wait going."""
    try:
        pull_request = github_object(f"repos/{repository}/pulls/{number}")
    except subprocess.CalledProcessError as error:
        report_failed_read(error)
        return "reviewable"
    return head_state(pull_request, checked_head)


def look_at_reviews(repository: str, number: str, commit: str, *, last_look: bool) -> list[str]:
    """The names still reviewing the commit. A failed read during the wait counts as both.

    A failed read while the bots review is one more minute of waiting, not a verdict; only the
    last look, at the deadline, lets the error fail the run.
    """
    try:
        return reviewers_still_reviewing(repository, number, commit)
    except subprocess.CalledProcessError as error:
        if last_look:
            raise
        report_failed_read(error)
        return list(REQUIRED_REVIEWERS.values())


def reviewers_still_reviewing(repository: str, number: str, commit: str) -> list[str]:
    """The names of the required reviewers that haven't finished reviewing the commit, read now."""
    reviewed = frozenset(
        (submitted.get("user") or {}).get("login", "")
        for submitted in pull_request_reviews(repository, number)
        if submitted.get("commit_id") == commit
    )
    return still_reviewing(latest_review_checks(repository, commit), reviewed)


def report_failed_read(error: subprocess.CalledProcessError) -> None:
    """Notes a read from GitHub that failed during the wait, which looks again a minute later."""
    reason = (error.stderr or "").strip().splitlines()[-1:] or [f"exit code {error.returncode}"]
    print(f"::warning::A read from GitHub failed ({reason[0]}); looking again in a minute.", flush=True)


def pull_request_reviews(repository: str, number: str) -> list[dict[str, Any]]:
    """Every review of the pull request, oldest first."""
    return github_list(f"repos/{repository}/pulls/{number}/reviews?per_page=100")


def write_summary(text: str) -> None:
    """Adds a line to the run summary, when the run has one."""
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a", encoding="utf-8") as summary:
            summary.write(text + "\n")


def run(*, wait: bool) -> None:
    """Checks the reviews of the pull request the environment names, and exits with the verdict.

    With wait, a head commit both bots already approved passes at once, so the requeue that
    follows a passing run is never held back; otherwise it first waits until both bots have
    finished reviewing the head commit, then decides. A draft, or a head commit a push replaced,
    ends the run with nothing to decide.
    """
    number = os.environ["PULL_REQUEST_NUMBER"]
    if not number.isdigit():
        sys.exit(f"PULL_REQUEST_NUMBER isn't a number: {number!r}")
    repository = os.environ["GITHUB_REPOSITORY"]
    # The reviews are read before the head, so they are never older than the head they meet.
    reviews = pull_request_reviews(repository, number)
    current_head = head_commit(repository, number)
    required_head = os.environ.get("REQUIRED_HEAD_SHA", "")
    if not wait and required_head and required_head != current_head:
        sys.exit(f"The head of #{number} is {current_head[:7]}, not {required_head[:7]}, the commit this run checks.")
    event_head = os.environ.get("EVENT_HEAD_SHA", "")
    if wait and event_head and event_head != current_head:
        print(f"A push replaced {event_head[:7]}, the head commit this run was for; the run for the new head decides.")
        return
    passed, lines = verdict(reviews, current_head)
    if wait and not passed:
        waited_for = current_head
        outcome = wait_for_reviews(repository, number, waited_for)
        if outcome == "replaced":
            print(f"A push replaced the head commit of #{number}; the run for the new head decides.")
            return
        if outcome == "draft":
            print(f"#{number} is a draft, which neither bot reviews; the run that marking it ready starts decides.")
            return
        reviews = pull_request_reviews(repository, number)
        current_head = head_commit(repository, number)
        if waited_for != current_head:
            print(f"A push replaced the head commit of #{number}; the run for the new head decides.")
            return
        passed, lines = verdict(reviews, current_head)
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


def check_run(app: str, status: str = "completed") -> dict[str, Any]:
    """A check run as the API returns it, with only the fields the wait reads."""
    return {"app": {"slug": app}, "status": status}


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


# (each reviewer's newest check run on the head commit, logins with a review of the head commit,
#  the names still reviewing, promise)
WAIT_CASES = [
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot")},
        frozenset(),
        [],
        "both bots' check runs completed means both finished",
    ),
    (
        {RABBIT: check_run("coderabbitai", "waiting"), GITAR: check_run("gitar-bot")},
        frozenset(),
        ["CodeRabbit"],
        "a check run whose status isn't completed is still reviewing",
    ),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot", "in_progress")},
        frozenset(),
        ["Gitar"],
        "Gitar's check run in progress means Gitar is still reviewing",
    ),
    (
        {RABBIT: check_run("coderabbitai", "queued"), GITAR: None},
        frozenset(),
        ["CodeRabbit", "Gitar"],
        "a queued check run, or none yet, means still reviewing",
    ),
    ({}, frozenset(), ["CodeRabbit", "Gitar"], "no check runs at all means both are still reviewing"),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("github-actions")},
        frozenset(),
        ["Gitar"],
        "a check run of the same name from another app doesn't count",
    ),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: None},
        frozenset({GITAR}),
        [],
        "a review of the head commit with no check run of the bot's own means it finished",
    ),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot", "in_progress")},
        frozenset({GITAR}),
        ["Gitar"],
        "a check run still in progress keeps the bot reviewing, even after a review",
    ),
    (
        {RABBIT: None, GITAR: check_run("gitar-bot")},
        frozenset({GITAR}),
        ["CodeRabbit"],
        "another bot's review doesn't finish one with no check run",
    ),
]


# (the pull request as the API returns it, the head commit the run waits for, its state, promise)
HEAD_STATE_CASES = [
    ({"head": {"sha": HEAD}, "draft": False}, HEAD, "reviewable", "a ready pull request at that head is reviewable"),
    ({"head": {"sha": HEAD}, "draft": True}, HEAD, "draft", "a draft at that head has nothing to decide"),
    ({"head": {"sha": HEAD}, "draft": True}, OLD, "replaced", "a replaced head comes before a draft"),
]


def self_check() -> None:
    """Runs the script's own cases, and exits with a failure when one fails."""
    failures = 0
    for pull_request, checked_head, expected_state, promise in HEAD_STATE_CASES:
        found_state = head_state(pull_request, checked_head)
        if found_state != expected_state:
            failures += 1
            print(f"FAIL: {promise}: expected {expected_state}, got {found_state}", file=sys.stderr)
    for latest_checks, reviewed, expected_reviewing, promise in WAIT_CASES:
        found_reviewing = still_reviewing(latest_checks, reviewed)
        if found_reviewing != expected_reviewing:
            failures += 1
            print(f"FAIL: {promise}: expected {expected_reviewing}, got {found_reviewing}", file=sys.stderr)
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
    print(f"All {len(CASES) + len(WAIT_CASES) + len(HEAD_STATE_CASES) + 1} cases pass.")


def main() -> None:
    """Checks the pull request, or runs the self-check."""
    arguments = sys.argv[1:]
    if arguments == ["--self-check"]:
        self_check()
    elif arguments in ([], ["--wait"]):
        run(wait=arguments == ["--wait"])
    else:
        sys.exit("Usage: check-reviewer-approvals.py [--wait | --self-check]")


if __name__ == "__main__":
    main()
