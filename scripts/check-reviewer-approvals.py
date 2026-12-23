#!/usr/bin/env python3
#
#  check-reviewer-approvals.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Fails a pull request until both review bots approve its head commit (Yousef, 2026-11-28).

Gitar and CodeRabbit are the reviewers that approve a merge, and a pull request stays blocked
until both have. Main's ruleset can ask for a number of approvals but can't name the reviewers,
so this script, run as the required "Reviewer approvals" check when main's merge queue tests the
pull request, and to set the "Reviewer approvals so far" status on the pull request's head commit,
is the one home for these rules:

- Each reviewer in REQUIRED_REVIEWERS must approve. A reviewer is matched by its bot login and
  by GitHub's own Bot account type, which no person's account can have.
- A reviewer's standing is its latest review that approves, requests changes or was dismissed,
  as on GitHub's own page. A later review that only comments changes nothing.
- The approval must be of the pull request's head commit, read from GitHub when the check runs,
  not from the event that started it. Main's ruleset also dismisses approvals on each push.
- A person's approval never stands in for a bot's.
- A pull request by Dependabot needs only Gitar's approval (Yousef, 2026-12-18). CodeRabbit
  skips pull requests by a bot that has no CodeRabbit review seat, and its free plan can't assign
  one, so it would hold every Dependabot update forever. The author is matched by login and by
  GitHub's Bot account type, as a reviewer is, and scripts/auto-merge.sh still merges only its
  patch and minor updates. Every commit on the pull request must be Dependabot's own, committed
  and signed by GitHub: once anyone else pushes to its branch or rewrites a commit there,
  CodeRabbit's approval is needed again, since auto-merge reads the kind of update from the first
  commit only. The commits must end at the head commit the run checks. A skipped reviewer that
  has approved, requested changes or been dismissed on the pull request is reviewing it after
  all, so its standing counts like Gitar's and its refusal holds the pull request.
  The commits are read only when they can change the verdict: after the reviewers needed in any
  case approved and before every reviewer did. So a refusal is given without waiting on that read,
  and each GitHub call stops after CALL_TIMEOUT_SECONDS. When the commits can't be read, both
  bots are needed, and since the others approved, the run ends undecided (exit 1) rather than
  with NOT_APPROVED, so the Auto-merge workflow leaves auto-merge as it is and "Leave the merge
  queue" tries again instead of taking the pull request out. As the merge queue's required
  check, that run still fails, so the queue drops the entry until a later Auto-merge run, after
  the next push or review, queues it again.
- The run summary says, for each reviewer, whether it approved, and if not, what it did last.
- With --status it sets one commit status, "Reviewer approvals so far", on the head commit, and
  the run itself passes (Yousef, 2026-12-04). Each push, each review and each completed bot
  check run runs it again, and the status changes in place, so the pull request shows one line
  for it. The status is pending
  while either bot is still reviewing the head commit, success once both approved it, and
  failure only when both finished and one didn't approve. A bot has finished when its own check
  run on the head commit, the newest of that name from its app, has completed, or when it has no
  such check run there but has reviewed that commit. It replaces a job that waited up to 30
  minutes and was cancelled by each review, which the pull request then listed as a failing
  check.
  It reads the reviews again after each write, so a review that landed meanwhile is never lost
  behind an older status. The workflow also runs it when a bot's own check run completes, since
  a bot can finish after its last review or without a new one. A bot's review can also arrive a
  moment before its check run completes, so while a bot that has reviewed the head commit still
  has its check run going, it looks again every POLL_SECONDS for up to SETTLE_LIMIT_SECONDS.
  A draft gets no status, since neither bot reviews one, and a run started for a commit a push
  has replaced (EVENT_HEAD_SHA, the commit of the event that started it) writes nothing, since
  the new head's own run decides.
  A repository's ruleset may require the status, so a write GitHub refuses is never taken as
  written: it is tried again after POLL_SECONDS, and once WRITE_ATTEMPTS writes in a row were
  refused the run fails, so a stale status never stands behind a passing run.
- Main's check runs the copy of this script on the pull request's base branch, so a pull
  request can't change the rule that holds it.
- A repository's auto-merge script, which its Auto-merge workflow runs from main, can run
  main's copy too, with no argument and REQUIRED_HEAD_SHA set to the head commit it read. It
  passes only when that commit is the head this run reads and both bots approved it, so its
  verdict and that commit are the same read. It exits with 3 when an approval is missing or the
  head moved, and with any other status when it couldn't decide, as after a failed call or an
  answer from GitHub it can't read, so auto-merge is turned off only on a verdict.

It reads the pull request, its reviews and the check runs on its head commit through the API, and
runs no code from them. With --status it also writes the one commit status.
Python 3.12 and the GitHub CLI, both on the runner.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/check-reviewer-approvals.py, so change it only in
engineering-standards.

Usage: check-reviewer-approvals.py               reads GH_TOKEN, GITHUB_REPOSITORY and
                                                 PULL_REQUEST_NUMBER, and REQUIRED_HEAD_SHA
                                                 when set
       check-reviewer-approvals.py --status      sets the commit status instead of deciding;
                                                 also reads EVENT_HEAD_SHA, GITHUB_SERVER_URL
                                                 and GITHUB_RUN_ID when set
       check-reviewer-approvals.py --self-check  runs its own cases and exits
"""

import contextlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
from typing import Any, NamedTuple

# Each required reviewer's login, and the name the summary gives it.
REQUIRED_REVIEWERS = {
    "coderabbitai[bot]": "CodeRabbit",
    "gitar-bot[bot]": "Gitar",
}
# The authors whose pull requests some reviewers skip, and the reviewers that skip them. CodeRabbit
# reviews no pull request by a bot without a CodeRabbit review seat, and its free plan has none.
SKIPPED_REVIEWERS = {
    "dependabot[bot]": frozenset({"coderabbitai[bot]"}),
}
# The most commits GitHub lists for a pull request. A list this long may be cut short, so it never
# proves every commit is the exempt bot's.
COMMIT_LIST_LIMIT = 250
# The longest one GitHub CLI call may take, so a stalled read ends the run instead of holding it.
CALL_TIMEOUT_SECONDS = 60
# The account GitHub commits as when it signs a commit itself, as it does each of Dependabot's. A
# commit someone rewrote on their own machine, by an amend, a rebase or a cherry-pick, keeps its
# author but names them as committer, so it is never taken for the bot's own.
GITHUB_COMMITTER = "web-flow"
# Each required reviewer's own check run: the app that posts it and its name. It completes once
# the bot has finished reviewing the commit it is on.
REVIEW_CHECKS = {
    "coderabbitai[bot]": ("coderabbitai", "CodeRabbit"),
    "gitar-bot[bot]": ("gitar-bot", "Gitar"),
}
# The commit status --status sets, and the longest description GitHub takes for one.
STATUS_CONTEXT = "Reviewer approvals so far"
DESCRIPTION_LIMIT = 140
# How long --status keeps looking while a bot that has reviewed the head commit still has its own
# check run going, and how often it looks.
SETTLE_LIMIT_SECONDS = 2 * 60
POLL_SECONDS = 15
WRITE_ATTEMPTS = 4
# The review states that set a reviewer's standing. COMMENTED and PENDING don't.
DECIDING_STATES = {"APPROVED", "CHANGES_REQUESTED", "DISMISSED"}
GITHUB_CLI = shutil.which("gh") or "gh"
# The exit status of a verdict that the head commit isn't approved by both bots, or isn't the
# commit REQUIRED_HEAD_SHA names. Only this status is a verdict: any other failure, such as a
# failed call or an answer from GitHub this script can't read, ends with another status, so a
# caller never takes it for a missing approval.
NOT_APPROVED = 3


def exempt_author(author: dict[str, Any] | None) -> str:
    """The author's login when it is a Bot account in SKIPPED_REVIEWERS, else an empty string.

    Only a Bot account's login is looked up, so no person's account can take a bot's exemption.
    """
    login = (author or {}).get("login", "")
    if (author or {}).get("type") == "Bot" and login in SKIPPED_REVIEWERS:
        return login
    return ""


def all_commits_by(commits: list[dict[str, Any]], login: str, head: str) -> bool:
    """Whether the commits end at head and every one is login's own, committed by GitHub.

    commits is GitHub's list of the pull request's commits, read after head was. The list must
    end at head, so a push between the two reads never lends the new commits' exemption to the
    head this run decides on. A commit counts only when its author is login, its committer is
    GITHUB_COMMITTER and it is Verified, so a commit someone else rewrote doesn't. Each account
    is the one GitHub matched to the commit, and one it couldn't match counts as someone else's.
    A list at COMMIT_LIST_LIMIT may be cut short, so it never counts as every commit.
    """
    if not commits or len(commits) >= COMMIT_LIST_LIMIT or commits[-1].get("sha") != head:
        return False
    return all(
        (commit.get("author") or {}).get("login") == login
        and (commit.get("committer") or {}).get("login") == GITHUB_COMMITTER
        and ((commit.get("commit") or {}).get("verification") or {}).get("verified") is True
        for commit in commits
    )


def required_reviewers(author: dict[str, Any] | None, commits: list[dict[str, Any]], head: str) -> dict[str, str]:
    """The reviewers that must approve a pull request by this author with these commits.

    author is the pull request's user and commits its commits up to head, as GitHub returns
    them. A bot in SKIPPED_REVIEWERS is excused from the reviewers that skip it only while every
    commit is its own and Verified, so a commit anyone else pushed brings every reviewer back.
    """
    login = exempt_author(author)
    skipped = SKIPPED_REVIEWERS[login] if login and all_commits_by(commits, login, head) else frozenset()
    return {reviewer: name for reviewer, name in REQUIRED_REVIEWERS.items() if reviewer not in skipped}


def reviewers_for(
    repository: str, number: str, author: dict[str, Any] | None, head: str, reviews: list[dict[str, Any]]
) -> tuple[dict[str, str], bool]:
    """(reviewers, read): the reviewers this head needs, and whether that is known.

    The commits are read only when they can change who is needed: when some reviewers are needed
    in any case, the others haven't all approved, and not every reviewer has approved. run() gives
    a refusal by a reviewer needed in any case as the verdict without calling this; the status
    calls it even then, since it stays pending while any reviewer the head needs is reviewing.

    A failed read of the commits brings every reviewer back instead of stopping the run, and
    returns False, since the verdict then turns on what the read would have shown.
    """
    least = exempt_reviewers(author, reviews)
    if least == REQUIRED_REVIEWERS or verdict(reviews, head)[0]:
        return REQUIRED_REVIEWERS, True
    try:
        commits = pull_request_commits(repository, number)
    except (subprocess.CalledProcessError, subprocess.TimeoutExpired, TypeError, ValueError) as failure:
        print(f"::warning::The commits of #{number} could not be read, so every reviewer is needed: {failure}")
        return REQUIRED_REVIEWERS, False
    return required_reviewers(author, commits, head), True


def exempt_reviewers(author: dict[str, Any] | None, reviews: list[dict[str, Any]]) -> dict[str, str]:
    """The reviewers a pull request by this author needs even when every commit is its own.

    A skipped reviewer with a deciding review on the pull request is reviewing it, so it stays.
    """
    deciding = {
        (submitted.get("user") or {}).get("login")
        for submitted in reviews
        if (submitted.get("user") or {}).get("type") == "Bot" and submitted.get("state") in DECIDING_STATES
    }
    skipped = SKIPPED_REVIEWERS.get(exempt_author(author), frozenset()) - deciding
    return {reviewer: name for reviewer, name in REQUIRED_REVIEWERS.items() if reviewer not in skipped}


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


def verdict(
    reviews: list[dict[str, Any]], head_commit: str, reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> tuple[bool, list[str]]:
    """(passed, lines): whether every reviewer in reviewers approved, and one line for each."""
    lines = []
    passed = True
    for login, name in reviewers.items():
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
    return subprocess.run(arguments, check=True, capture_output=True, text=True, timeout=CALL_TIMEOUT_SECONDS).stdout


def github_object(path: str) -> dict[str, Any]:
    """The JSON object one API path answers."""
    return json.loads(github_output(path, paginate=False))


def github_list(path: str) -> list[dict[str, Any]]:
    """Every item of a paginated API list, the pages joined into one."""
    pages = json.loads(github_output(path, paginate=True))
    # Anything but lists of objects isn't the list GitHub documents. It must stop the run, not
    # pass for an empty list, which would read as "no review yet".
    if not isinstance(pages, list) or not all(isinstance(page, list) for page in pages):
        raise TypeError(f"GitHub answered {path} with something other than a list.")
    items = [item for page in pages for item in page]
    if not all(isinstance(item, dict) for item in items):
        raise TypeError(f"GitHub answered {path} with a list that holds something other than objects.")
    return items


def head_and_author(repository: str, number: str) -> tuple[str, dict[str, Any] | None]:
    """The SHA of the pull request's head commit, and its author as GitHub returns it."""
    pull_request = github_object(f"repos/{repository}/pulls/{number}")
    commit = pull_request["head"]["sha"]
    if not isinstance(commit, str) or not commit:
        raise TypeError(f"GitHub named no head commit for #{number}.")
    return commit, pull_request.get("user")


def still_reviewing(
    latest_checks: dict[str, dict[str, Any] | None],
    reviewed: frozenset[str],
    reviewers: dict[str, str] = REQUIRED_REVIEWERS,
) -> list[str]:
    """The names of the required reviewers that haven't finished reviewing the head commit.

    latest_checks holds, for each reviewer's login, the newest check run of its REVIEW_CHECKS name
    on the head commit, or None when there is none. A run that another app posted under the same
    name doesn't count. reviewed holds the logins that posted a review of the head commit: a bot
    with a review there and no check run of its own on it has finished, so a check run that never
    appears can't hold the decision back. Only the reviewers in reviewers count, in their order.
    """
    reviewing = []
    for login, name in reviewers.items():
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


class Decision(NamedTuple):
    """What one read of the pull request says its status should be."""

    head: str
    draft: bool
    state: str
    description: str
    lines: list[str]
    settling: bool


def missing_approvals(
    reviews: list[dict[str, Any]], head: str, reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> list[str]:
    """The names of the reviewers in reviewers that haven't approved the head commit."""
    return [name for login, name in reviewers.items() if not standing(reviews, login, head)[0]]


def commit_status(
    missing: list[str], reviewing: list[str], head: str, reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> tuple[str, str]:
    """(state, description) of the status for the head commit.

    missing names the reviewers that haven't approved it, reviewing those still reviewing it, and
    reviewers every reviewer the pull request needs.
    """
    if not missing:
        return "success", f"{' and '.join(reviewers.values())} approved {head[:7]}."
    if reviewing:
        return "pending", f"Waiting for {' and '.join(reviewing)} to finish reviewing {head[:7]}."
    return "failure", f"{' and '.join(missing)} finished reviewing {head[:7]} without approving it."


def reviewed_logins(reviews: list[dict[str, Any]], commit: str) -> frozenset[str]:
    """The logins that posted a review of the commit."""
    return frozenset(
        (submitted.get("user") or {}).get("login", "") for submitted in reviews if submitted.get("commit_id") == commit
    )


def still_settling(
    reviewing: list[str], reviewed: frozenset[str], reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> bool:
    """Whether a bot that has reviewed the head commit still has its own check run going.

    Its review has already started this run, so this run looks again shortly rather than leave
    the status pending until the check run's own run sets it.
    """
    return any(name in reviewing for login, name in reviewers.items() if login in reviewed)


def read_decision(repository: str, number: str) -> Decision:
    """Reads the pull request, its reviews and the bots' check runs once, and decides the status."""
    # The reviews are read before the head, so they are never older than the head they meet.
    reviews = pull_request_reviews(repository, number)
    pull_request = github_object(f"repos/{repository}/pulls/{number}")
    head = pull_request["head"]["sha"]
    reviewers = reviewers_for(repository, number, pull_request.get("user"), head, reviews)[0]
    lines = verdict(reviews, head, reviewers)[1]
    missing = missing_approvals(reviews, head, reviewers)
    reviewed = reviewed_logins(reviews, head)
    reviewing = still_reviewing(latest_review_checks(repository, head), reviewed, reviewers) if missing else []
    state, description = commit_status(missing, reviewing, head, reviewers)
    settling = still_settling(reviewing, reviewed, reviewers)
    return Decision(head, bool(pull_request.get("draft")), state, description, lines, settling)


def write_status(repository: str, decision: Decision) -> None:
    """Sets the commit status on the head commit the decision was read for."""
    arguments = [
        GITHUB_CLI,
        "api",
        "--method",
        "POST",
        f"repos/{repository}/statuses/{decision.head}",
        "--silent",
        "-f",
        f"state={decision.state}",
        "-f",
        f"context={STATUS_CONTEXT}",
        "-f",
        f"description={decision.description[:DESCRIPTION_LIMIT]}",
    ]
    server = os.environ.get("GITHUB_SERVER_URL", "")
    run_id = os.environ.get("GITHUB_RUN_ID", "")
    if server and run_id.isdigit():
        arguments += ["-f", f"target_url={server}/{repository}/actions/runs/{run_id}"]
    # The arguments are this script's own: a fixed API path, a SHA GitHub gave and its own words.
    subprocess.run(arguments, check=True, capture_output=True, text=True, timeout=CALL_TIMEOUT_SECONDS)


def pull_request_commits(repository: str, number: str) -> list[dict[str, Any]]:
    """Every commit of the pull request, oldest first."""
    return github_list(f"repos/{repository}/pulls/{number}/commits?per_page=100")


def pull_request_reviews(repository: str, number: str) -> list[dict[str, Any]]:
    """Every review of the pull request, oldest first."""
    return github_list(f"repos/{repository}/pulls/{number}/reviews?per_page=100")


def write_summary(text: str) -> None:
    """Adds a line to the run summary, when the run has one."""
    path = os.environ.get("GITHUB_STEP_SUMMARY")
    if path:
        with open(path, "a", encoding="utf-8") as summary:
            summary.write(text + "\n")


def pull_request_number() -> str:
    """The pull request the environment names, checked to be a number."""
    number = os.environ["PULL_REQUEST_NUMBER"]
    if not number.isdigit():
        sys.exit(f"PULL_REQUEST_NUMBER isn't a number: {number!r}")
    return number


def wrong_head(required_head: str, current_head: str) -> bool:
    """Whether the pull request moved on from the commit REQUIRED_HEAD_SHA names; unset never is."""
    return bool(required_head) and required_head != current_head


def run() -> None:
    """Checks the reviews of the pull request the environment names, and exits with the verdict."""
    number = pull_request_number()
    repository = os.environ["GITHUB_REPOSITORY"]
    # The reviews are read before the head, so they are never older than the head they meet.
    reviews = pull_request_reviews(repository, number)
    current_head, author = head_and_author(repository, number)
    required_head = os.environ.get("REQUIRED_HEAD_SHA", "")
    if wrong_head(required_head, current_head):
        print(
            f"The head of #{number} is {current_head[:7]}, not {required_head[:7]}, the commit this run checks.",
            file=sys.stderr,
        )
        sys.exit(NOT_APPROVED)
    # A refusal by a reviewer needed in any case is the verdict already, so it never waits on
    # reading the commits.
    least = exempt_reviewers(author, reviews)
    if verdict(reviews, current_head, least)[0]:
        reviewers, known = reviewers_for(repository, number, author, current_head, reviews)
    else:
        reviewers, known = least, True
    passed, lines = verdict(reviews, current_head, reviewers)
    names = " and ".join(reviewers.values())
    heading = f"{names} approved the head commit." if passed else f"Waiting for {names} to approve the head commit."
    report = "\n".join([f"### Reviewer approvals: #{number}", "", heading, "", *lines])
    print(report)
    write_summary(report)
    if not passed and not known:
        print(
            f"::error::The commits of #{number} could not be read, so whether its author's own approvals "
            "are enough isn't known, so this run decides nothing and fails; a later run reads them again.",
            file=sys.stderr,
        )
        sys.exit(1)
    if not passed:
        print(
            f"::error::{names} must approve the head commit. The Auto-merge workflow turns "
            "auto-merge on once they have, and the pull request joins the merge queue then.",
            file=sys.stderr,
        )
        sys.exit(NOT_APPROVED)


def pause(seconds: float) -> None:
    """Waits between reads; the self-check stands in for it so its cases don't wait."""
    time.sleep(seconds)


def run_status() -> None:
    """Sets the "Reviewer approvals so far" status of the pull request the environment names.

    It writes the status, then reads again, and stops once a read matches what it last wrote and
    no bot that has reviewed the head commit still has its check run going.
    """
    number = pull_request_number()
    repository = os.environ["GITHUB_REPOSITORY"]
    event_head = os.environ.get("EVENT_HEAD_SHA", "")
    deadline = time.monotonic() + SETTLE_LIMIT_SECONDS
    written: tuple[str, str, str] | None = None
    refused = 0
    while True:
        decision = read_decision(repository, number)
        if decision.draft:
            print(f"#{number} is a draft, which neither bot reviews, so it gets no status.")
            return
        if event_head and decision.head != event_head:
            print(
                f"A push replaced {event_head[:7]}, the head commit this run was for; the run for the new head decides."
            )
            return
        if (decision.head, decision.state, decision.description) != written:
            try:
                write_status(repository, decision)
            except (subprocess.CalledProcessError, subprocess.TimeoutExpired) as failure:
                # A ruleset may require the status, so a refused or timed-out write is never
                # recorded as written: it is tried again, and the run fails once WRITE_ATTEMPTS
                # writes in a row failed. GitHub may still have stored a write that timed out, so
                # after a timeout no write counts as confirmed and the next read is written again.
                refused += 1
                if isinstance(failure, subprocess.TimeoutExpired):
                    written = None
                # A timed-out call holds what it captured as bytes, even with text=True.
                detail = failure.stderr
                if isinstance(detail, bytes):
                    detail = detail.decode(errors="replace")
                print(f"::warning::The status could not be set: {(detail or str(failure)).strip()}")
                if refused >= WRITE_ATTEMPTS:
                    print(
                        f"::error::GitHub refused the status {WRITE_ATTEMPTS} times, so it may still "
                        "show an older decision.",
                        file=sys.stderr,
                    )
                    sys.exit(1)
                pause(POLL_SECONDS)
                continue
            written = (decision.head, decision.state, decision.description)
            refused = 0
            report = "\n".join(
                [
                    f"### Reviewer approvals so far: #{number}",
                    "",
                    f"{decision.state}: {decision.description}",
                    "",
                    *decision.lines,
                ]
            )
            print(report, flush=True)
            write_summary(report)
            continue
        if not decision.settling or time.monotonic() >= deadline:
            return
        pause(POLL_SECONDS)


HEAD = "a" * 40
OLD = "b" * 40


def check_run(app: str, status: str = "completed") -> dict[str, Any]:
    """A check run as the API returns it, with only the fields the status reads."""
    return {"app": {"slug": app}, "status": status}


def review(login: str, state: str, commit: str = HEAD, account_type: str = "Bot") -> dict[str, Any]:
    """A review as the API returns it, with only the fields the verdict reads."""
    return {"user": {"login": login, "type": account_type}, "state": state, "commit_id": commit}


RABBIT = "coderabbitai[bot]"
GITAR = "gitar-bot[bot]"
DEPENDABOT = {"login": "dependabot[bot]", "type": "Bot"}
ONLY_GITAR = {GITAR: "Gitar"}


def commit(
    login: str | None, verified: bool = True, committer: str = GITHUB_COMMITTER, sha: str = HEAD
) -> dict[str, Any]:
    """A pull request commit as the API returns it, with only the fields the exemption reads."""
    return {
        "sha": sha,
        "author": {"login": login} if login else None,
        "committer": {"login": committer},
        "commit": {"verification": {"verified": verified}},
    }


BY_DEPENDABOT = [commit("dependabot[bot]")]

# (author, its pull request's commits, the reviewers it needs, promise)
AUTHOR_CASES = [
    (
        {"login": "JoeOCT91", "type": "User"},
        [commit("JoeOCT91")],
        REQUIRED_REVIEWERS,
        "a person's pull request needs both bots",
    ),
    (DEPENDABOT, BY_DEPENDABOT, ONLY_GITAR, "Dependabot's pull request needs only Gitar"),
    (
        DEPENDABOT,
        [commit("dependabot[bot]"), commit("dependabot[bot]")],
        ONLY_GITAR,
        "Dependabot's own rebase keeps the exemption",
    ),
    (
        DEPENDABOT,
        [commit("dependabot[bot]"), commit("JoeOCT91")],
        REQUIRED_REVIEWERS,
        "a commit someone else pushed brings CodeRabbit back",
    ),
    (
        DEPENDABOT,
        [commit("dependabot[bot]"), commit(None)],
        REQUIRED_REVIEWERS,
        "a commit GitHub matched to no account brings CodeRabbit back",
    ),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", verified=False)],
        REQUIRED_REVIEWERS,
        "an unverified commit brings CodeRabbit back",
    ),
    (DEPENDABOT, [], REQUIRED_REVIEWERS, "no commits read means no exemption"),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", committer="JoeOCT91")],
        REQUIRED_REVIEWERS,
        "a commit someone rewrote keeps Dependabot as author but not as GitHub's own, so no exemption",
    ),
    (
        DEPENDABOT,
        BY_DEPENDABOT * COMMIT_LIST_LIMIT,
        REQUIRED_REVIEWERS,
        "a list at GitHub's commit cap may hide a commit, so it means no exemption",
    ),
    (
        {"login": "dependabot[bot]", "type": "User"},
        BY_DEPENDABOT,
        REQUIRED_REVIEWERS,
        "an account that isn't a bot can't take Dependabot's exemption",
    ),
    (
        {"login": "renovate[bot]", "type": "Bot"},
        [commit("renovate[bot]")],
        REQUIRED_REVIEWERS,
        "another bot needs both bots",
    ),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", sha=OLD)],
        REQUIRED_REVIEWERS,
        "commits that end at another head, read after a push, mean no exemption",
    ),
    (None, [], REQUIRED_REVIEWERS, "a deleted author needs both bots"),
]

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


# (reviewers that haven't approved, reviewers still reviewing, the status's state, promise)
STATUS_CASES = [
    ([], [], "success", "both approvals set the status to success"),
    (["CodeRabbit"], ["CodeRabbit"], "pending", "a bot still reviewing keeps the status pending"),
    (
        ["CodeRabbit", "Gitar"],
        ["Gitar"],
        "pending",
        "one bot finished without approving stays pending while the other reviews",
    ),
    (["CodeRabbit"], [], "failure", "the status fails only once both finished and one didn't approve"),
]

# (reviews oldest first, expected pass, promise), for a pull request by Dependabot.
DEPENDABOT_CASES = [
    ([review(GITAR, "APPROVED")], True, "Gitar's approval alone passes Dependabot's pull request"),
    ([review(RABBIT, "APPROVED")], False, "CodeRabbit's approval alone doesn't pass Dependabot's pull request"),
    ([review(GITAR, "APPROVED", OLD)], False, "Gitar's approval of an older commit doesn't pass it"),
    ([review(GITAR, "CHANGES_REQUESTED")], False, "Gitar asking for changes holds it"),
]

# (reviewers still reviewing, logins with a review of the head commit, whether to look again,
#  promise)
SETTLING_CASES = [
    (["CodeRabbit"], frozenset({RABBIT}), True, "a bot that reviewed while its check run is going is looked at again"),
    (["CodeRabbit"], frozenset({GITAR}), False, "a bot that hasn't reviewed yet starts its own run when it does"),
    ([], frozenset({RABBIT, GITAR}), False, "nothing is looked at again once both finished"),
]


# The environment run() reads, which run_exit sets for a case and puts back after it.
RUN_ENVIRONMENT = ("PULL_REQUEST_NUMBER", "GITHUB_REPOSITORY", "GITHUB_STEP_SUMMARY", "REQUIRED_HEAD_SHA")

# (REQUIRED_HEAD_SHA, whether the run stops with NOT_APPROVED, the promise), against HEAD. Each
# runs through wrong_head() and through run() itself, with both bots' approvals of HEAD.
HEAD_CASES = [
    (HEAD, False, "a run for the current head goes on to the verdict"),
    ("", False, "a run that names no head checks the current one"),
    (OLD, True, "a run for an older head stops, since the pull request moved on"),
]


def status_failures() -> int:
    """Runs the cases for the commit status, and returns how many failed."""
    failures = 0
    for missing, reviewing, expected_state, promise in STATUS_CASES:
        found_state, description = commit_status(missing, reviewing, HEAD)
        if found_state != expected_state or len(description) > DESCRIPTION_LIMIT:
            failures += 1
            print(f"FAIL: {promise}: expected {expected_state}, got {found_state}: {description}", file=sys.stderr)
    state, description = commit_status([], [], HEAD, ONLY_GITAR)
    if state != "success" or not description.startswith("Gitar approved"):
        failures += 1
        print(f"FAIL: Dependabot's success names only Gitar: {state}: {description}", file=sys.stderr)
    if still_reviewing({RABBIT: None, GITAR: check_run("gitar-bot")}, frozenset(), ONLY_GITAR):
        failures += 1
        print("FAIL: CodeRabbit's missing check run doesn't hold Dependabot's pull request", file=sys.stderr)
    for reviewing, reviewed, expected_settling, promise in SETTLING_CASES:
        found_settling = still_settling(reviewing, reviewed)
        if found_settling != expected_settling:
            failures += 1
            print(f"FAIL: {promise}: expected {expected_settling}, got {found_settling}", file=sys.stderr)
    return failures


def run_exit(
    required_head: str,
    reviews: list[dict[str, Any]] | None = None,
    author: dict[str, Any] | None = None,
    commit_read: str = "answered",
) -> int | str | None:
    """Runs run() with REQUIRED_HEAD_SHA set as given, and returns its exit status.

    GitHub's answers are stood in for: pull request 1 by author, a person when None, with the
    reviews given, both bots' approvals of HEAD when None, and Dependabot's own commits when
    commit_read is "answered"; "refused" makes reading them fail and "timeout" makes it time out.
    The status is None when run() returns.
    """

    def answered_commits(_repository: str, _number: str) -> list[dict[str, Any]]:
        if commit_read == "refused":
            raise subprocess.CalledProcessError(1, GITHUB_CLI, stderr="refused")
        if commit_read == "timeout":
            raise subprocess.TimeoutExpired(GITHUB_CLI, CALL_TIMEOUT_SECONDS)
        return BY_DEPENDABOT

    module = globals()
    answered_reviews = reviews if reviews is not None else [review(RABBIT, "APPROVED"), review(GITAR, "APPROVED")]
    answered_author = author if author is not None else {"login": "JoeOCT91", "type": "User"}
    stand_ins = {
        "pull_request_reviews": lambda _repository, _number: answered_reviews,
        "head_and_author": lambda _repository, _number: (HEAD, answered_author),
        "pull_request_commits": answered_commits,
    }
    saved_functions = {name: module[name] for name in stand_ins}
    saved_environment = {name: os.environ.get(name) for name in RUN_ENVIRONMENT}
    module.update(stand_ins)
    os.environ.update({"PULL_REQUEST_NUMBER": "1", "GITHUB_REPOSITORY": "owner/repo"})
    os.environ.pop("GITHUB_STEP_SUMMARY", None)
    os.environ["REQUIRED_HEAD_SHA"] = required_head
    try:
        with (
            open(os.devnull, "w", encoding="utf-8") as quiet,
            contextlib.redirect_stdout(quiet),
            contextlib.redirect_stderr(quiet),
        ):
            run()
    except SystemExit as stopped:
        return stopped.code
    finally:
        module.update(saved_functions)
        for name, value in saved_environment.items():
            if value is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = value
    return None


def run_status_with(stand_ins: dict[str, Any]) -> int | str | None:
    """Runs run_status() for ready pull request 1 with the functions given stood in for.

    Pauses take no time. The status is the exit status, or None when run_status() returns.
    """
    module = globals()
    stand_ins = {**stand_ins, "pause": lambda _seconds: None}
    saved_functions = {name: module[name] for name in stand_ins}
    saved_environment = {name: os.environ.get(name) for name in (*RUN_ENVIRONMENT, "EVENT_HEAD_SHA")}
    module.update(stand_ins)
    os.environ.update({"PULL_REQUEST_NUMBER": "1", "GITHUB_REPOSITORY": "owner/repo"})
    os.environ.pop("GITHUB_STEP_SUMMARY", None)
    os.environ.pop("EVENT_HEAD_SHA", None)
    try:
        with (
            open(os.devnull, "w", encoding="utf-8") as quiet,
            contextlib.redirect_stdout(quiet),
            contextlib.redirect_stderr(quiet),
        ):
            run_status()
    except SystemExit as stopped:
        return stopped.code
    finally:
        module.update(saved_functions)
        for name, value in saved_environment.items():
            if value is None:
                os.environ.pop(name, None)
            else:
                os.environ[name] = value
    return None


def refused_write_exit(answers: str) -> int | str | None:
    """Runs run_status() with GitHub answering its writes as given, and returns its exit status.

    Each letter of answers is GitHub's answer to one write, in order: "r" refuses it, "t" times
    it out and "a" accepts it. Each accepted write is followed by a read with a new decision
    while letters remain, as when a review lands meanwhile; the read after the last letter
    repeats the decision the last accepted write showed, with no check run going. Pull request 1
    is ready. The status is None when run_status() returns.
    """
    calls = {"writes": 0, "accepted": 0}

    def answering_write(_repository: str, _decision: Decision) -> None:
        answer = answers[calls["writes"]] if calls["writes"] < len(answers) else "a"
        calls["writes"] += 1
        if answer == "r":
            raise subprocess.CalledProcessError(1, GITHUB_CLI, stderr="refused")
        if answer == "t":
            raise subprocess.TimeoutExpired(GITHUB_CLI, CALL_TIMEOUT_SECONDS)
        if calls["writes"] < len(answers):
            calls["accepted"] += 1

    def changing_read(_repository: str, _number: str) -> Decision:
        return Decision(HEAD, False, "pending", f"Read {calls['accepted']}.", [], False)

    return run_status_with({"read_decision": changing_read, "write_status": answering_write})


# (GitHub's answers to the writes, the exit status run_status() ends with, the promise).
REFUSED_WRITE_CASES = [
    ("r" * (WRITE_ATTEMPTS - 1) + "a", None, "a refused write is tried again until GitHub takes it"),
    ("r" * WRITE_ATTEMPTS, 1, "the run fails once GitHub refused every attempt, so no stale status passes"),
    (
        "r" * (WRITE_ATTEMPTS - 1) + "a" + "r" * (WRITE_ATTEMPTS - 1) + "a",
        None,
        "only refusals in a row count, so an accepted write starts the count again",
    ),
    ("t" * (WRITE_ATTEMPTS - 1) + "a", None, "a write that times out is tried again like a refused one"),
    ("t" * WRITE_ATTEMPTS, 1, "the run fails once every write timed out, so no stale status passes"),
]


def timed_out_write_failures() -> int:
    """Runs run_status() with a write that times out, and returns how many failed.

    GitHub may still have stored that write. The reads show the first decision, a second one,
    then the first again. The second's write times out, so the status may show it: the run must
    write the first decision once more.
    """
    first = Decision(HEAD, False, "pending", "First.", [], False)
    second = Decision(HEAD, False, "pending", "Second.", [], False)
    reads = [first, second, first, first, first]
    shown: list[str] = []

    def next_read(_repository: str, _number: str) -> Decision:
        return reads.pop(0) if len(reads) > 1 else reads[0]

    def timing_out_write(_repository: str, decision: Decision) -> None:
        shown.append(decision.description)
        if decision is second:
            raise subprocess.TimeoutExpired(GITHUB_CLI, CALL_TIMEOUT_SECONDS)

    run_status_with({"read_decision": next_read, "write_status": timing_out_write})
    if shown and shown[-1] == first.description:
        return 0
    print(f"FAIL: after a write timed out, the status still ends on the latest decision: {shown}", file=sys.stderr)
    return 1


def call_timeout_failures() -> int:
    """Runs every GitHub CLI call against a gh that never answers, and returns how many failed.

    A stalled call must end with TimeoutExpired, which the callers try again or report, instead
    of using up the job's time. The stand-in gh would answer after a few seconds, so a call with
    no time limit returns instead of raising.
    """
    module = globals()
    saved = {name: module[name] for name in ("GITHUB_CLI", "CALL_TIMEOUT_SECONDS")}
    calls = {
        "a read": lambda: github_output("repos/owner/repo/pulls/1", paginate=False),
        "a paged read": lambda: github_output("repos/owner/repo/pulls/1/reviews", paginate=True),
        "the status write": lambda: write_status("owner/repo", Decision(HEAD, False, "pending", "Waiting.", [], False)),
    }
    failures = 0
    with tempfile.TemporaryDirectory() as folder:
        stalled = pathlib.Path(folder) / "gh"
        stalled.write_text("#!/bin/sh\nexec sleep 3\n", encoding="utf-8")
        stalled.chmod(0o700)
        module.update({"GITHUB_CLI": str(stalled), "CALL_TIMEOUT_SECONDS": 0.2})
        try:
            for name, call in calls.items():
                try:
                    call()
                except subprocess.TimeoutExpired:
                    continue
                failures += 1
                print(f"FAIL: {name} to a gh that never answers ends at the time limit", file=sys.stderr)
        finally:
            module.update(saved)
    return failures


def run_failures() -> int:
    """Runs HEAD_CASES through run() itself, and returns how many failed."""
    failures = 0
    for required_head, expected_wrong, promise in HEAD_CASES:
        expected_exit = NOT_APPROVED if expected_wrong else None
        found_exit = run_exit(required_head)
        if found_exit != expected_exit:
            failures += 1
            print(f"FAIL: {promise} (run): expected exit {expected_exit}, got {found_exit}", file=sys.stderr)
    if run_exit(HEAD, [review(GITAR, "APPROVED")], DEPENDABOT) is not None:
        failures += 1
        print("FAIL: run() passes Dependabot's pull request on Gitar's approval alone", file=sys.stderr)
    if run_exit(HEAD, [review(GITAR, "APPROVED")], DEPENDABOT, commit_read="refused") != 1:
        failures += 1
        print(
            "FAIL: run() ends undecided, not NOT_APPROVED, when Gitar approved but commits can't be read",
            file=sys.stderr,
        )
    if run_exit(HEAD, None, DEPENDABOT, commit_read="refused") is not None:
        failures += 1
        print("FAIL: run() passes when both bots approved, though Dependabot's commits can't be read", file=sys.stderr)
    if run_exit(HEAD, [review(GITAR, "DISMISSED")], DEPENDABOT, commit_read="refused") != NOT_APPROVED:
        failures += 1
        print("FAIL: run() gives Gitar's withdrawn approval as a verdict when commits can't be read", file=sys.stderr)
    if run_exit(HEAD, [review(GITAR, "APPROVED")]) != NOT_APPROVED:
        failures += 1
        print("FAIL: run() holds a person's pull request with Gitar's approval alone", file=sys.stderr)
    for refusals, expected_exit, promise in REFUSED_WRITE_CASES:
        found_exit = refused_write_exit(refusals)
        if found_exit != expected_exit:
            failures += 1
            print(f"FAIL: {promise}: expected exit {expected_exit}, got {found_exit}", file=sys.stderr)
    return failures + read_order_failures()


def read_order_failures() -> int:
    """Runs the cases for when the commits decide the verdict, and returns how many failed.

    A refused read of the commits ends the run undecided, so a case that reaches a verdict while
    the read is refused shows the reviews decided it alone.
    """
    failures = 0
    withdrawn = [review(RABBIT, "APPROVED", OLD), review(RABBIT, "DISMISSED", OLD), review(GITAR, "APPROVED")]
    refusals = [
        ([review(GITAR, "CHANGES_REQUESTED")], "Gitar's refusal holds Dependabot's pull request"),
        (withdrawn, "CodeRabbit's withdrawn review holds Dependabot's pull request"),
        ([review(RABBIT, "CHANGES_REQUESTED"), review(GITAR, "APPROVED")], "CodeRabbit's change request holds it"),
    ]
    for answer in ("answered", "refused", "timeout"):
        for reviews, promise in refusals:
            found_exit = run_exit(HEAD, reviews, DEPENDABOT, commit_read=answer)
            if found_exit != NOT_APPROVED:
                failures += 1
                print(f"FAIL: {promise} ({answer=}): {found_exit}", file=sys.stderr)
        if run_exit(HEAD, None, DEPENDABOT, commit_read=answer) is not None:
            failures += 1
            print(f"FAIL: both approvals pass Dependabot's pull request ({answer=})", file=sys.stderr)
    if run_exit(HEAD, [review(GITAR, "APPROVED")], DEPENDABOT) is not None:
        failures += 1
        print("FAIL: Gitar's approval alone passes a pull request of Dependabot's own commits", file=sys.stderr)
    for answer in ("refused", "timeout"):
        if run_exit(HEAD, [review(GITAR, "APPROVED")], DEPENDABOT, commit_read=answer) != 1:
            failures += 1
            print(f"FAIL: a commit read that is {answer} ends the run undecided", file=sys.stderr)
    decision = pending_refusal_decision()
    if decision.state != "pending" or "CodeRabbit" not in decision.description:
        failures += 1
        print(
            f"FAIL: the status waits for CodeRabbit on a Dependabot pull request someone else pushed to, "
            f"even after Gitar's refusal: {decision.state}: {decision.description}",
            file=sys.stderr,
        )
    return failures


def pending_refusal_decision() -> Decision:
    """Runs read_decision() for a Dependabot pull request that a person pushed to.

    Gitar asked for changes on the head and CodeRabbit is still reviewing it.
    """
    module = globals()
    stand_ins = {
        "pull_request_reviews": lambda _repository, _number: [review(GITAR, "CHANGES_REQUESTED")],
        "github_object": lambda _path: {"head": {"sha": HEAD}, "user": DEPENDABOT, "draft": False},
        "pull_request_commits": lambda _repository, _number: [commit("dependabot[bot]", sha=OLD), commit("JoeOCT91")],
        "latest_review_checks": lambda _repository, _commit: {
            RABBIT: check_run("coderabbitai", "in_progress"),
            GITAR: check_run("gitar-bot"),
        },
    }
    saved_functions = {name: module[name] for name in stand_ins}
    module.update(stand_ins)
    try:
        return read_decision("owner/repo", "1")
    finally:
        module.update(saved_functions)


def author_failures() -> int:
    """Runs the cases for the reviewers an author needs, and returns how many failed."""
    failures = 0
    for reviews, expected, promise in DEPENDABOT_CASES:
        found, lines = verdict(reviews, HEAD, ONLY_GITAR)
        if found != expected:
            failures += 1
            print(f"FAIL: {promise}: expected {expected}, got {found}", *lines, sep="\n  ", file=sys.stderr)
    for author, commits, expected_reviewers, promise in AUTHOR_CASES:
        if required_reviewers(author, commits, HEAD) != expected_reviewers:
            failures += 1
            print(f"FAIL: {promise}", file=sys.stderr)
    return failures


def self_check() -> None:
    """Runs the script's own cases, and exits with a failure when one fails."""
    failures = status_failures() + run_failures() + author_failures()
    failures += call_timeout_failures() + timed_out_write_failures()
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
    for required_head, expected_wrong, promise in HEAD_CASES:
        if wrong_head(required_head, HEAD) != expected_wrong:
            failures += 1
            print(f"FAIL: {promise}: expected {expected_wrong}", file=sys.stderr)
    lines = verdict([review(RABBIT, "APPROVED", OLD)], HEAD)[1]
    if "not the head commit" not in lines[0] or "hasn't approved" not in lines[1]:
        failures += 1
        print("FAIL: the summary says why each reviewer is missing", *lines, sep="\n  ", file=sys.stderr)
    if failures:
        sys.exit(1)
    count = (
        len(CASES)
        + len(WAIT_CASES)
        + len(STATUS_CASES)
        + len(SETTLING_CASES)
        + 2 * len(HEAD_CASES)
        + len(REFUSED_WRITE_CASES)
        + len(DEPENDABOT_CASES)
        + len(AUTHOR_CASES)
        + 14
    )
    print(f"All {count} cases pass.")


def main() -> None:
    """Checks the pull request, or runs the self-check."""
    arguments = sys.argv[1:]
    if arguments == ["--self-check"]:
        self_check()
    elif arguments == ["--status"]:
        run_status()
    elif not arguments:
        run()
    else:
        sys.exit("Usage: check-reviewer-approvals.py [--status | --self-check]")


if __name__ == "__main__":
    main()
