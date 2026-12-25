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
  case approved and before every reviewer did. So a refusal is given without waiting on that read.
  When the commits excuse a reviewer, the reviews are read again after them, for the status too,
  so a review that skipped reviewer posted during that read still ends the exemption.
  The run's GitHub calls share DECISION_LIMIT_SECONDS, which ends inside the merge queue job's
  3-minute limit, so a slow read that GitHub still answers in that time decides the run instead
  of failing it. When the commits can't be read, both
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
  such check run there but has reviewed that commit. CodeRabbit completes its check run without
  reviewing when it is over its hourly limit. It hasn't finished then: the status stays pending
  and says that the review was refused and has to be asked for again. It replaces a job that
  waited up to 30 minutes and was cancelled by each review, which the pull request then listed
  as a failing check.
  It reads the reviews again after each write, so a review that landed meanwhile is never lost
  behind an older status. The workflow also runs it when a bot's own check run completes, since
  a bot can finish after its last review or without a new one. A bot's review can also arrive a
  moment before its check run completes, so while a bot that has reviewed the head commit still
  has its check run going, it looks again every POLL_SECONDS for up to SETTLE_LIMIT_SECONDS.
  A draft gets no status, since neither bot reviews one, and a run started for a commit a push
  has replaced (EVENT_HEAD_SHA, the commit of the event that started it) writes nothing, since
  the new head's own run decides.
  Each of its GitHub calls stops after CALL_TIMEOUT_SECONDS, so a stalled one is tried again.
  A read or write that GitHub refuses or doesn't answer in time is tried again after
  POLL_SECONDS. A repository's ruleset may require the status, so a failed write is never taken
  as written. A read that can't tell which reviewers the head needs, because the commits
  couldn't be read, counts as a failed call too: the status it sets waits for every reviewer,
  and the run reads again instead of taking that status as settled. Once CALL_ATTEMPTS calls
  failed since the last write GitHub took, or a call fails once STATUS_LIMIT_SECONDS, the time
  all its calls share, has run out, the run fails, so a stale status never stands behind a
  passing run. SETTLE_LIMIT_SECONDS ends only the looking again, never the retries of a failed
  call, so a write that fails late is still tried again. The shared time ends the run inside its
  job's 5-minute limit however slowly GitHub answers.
- Main's check runs the copy of this script on the pull request's base branch, so a pull
  request can't change the rule that holds it.
- A repository's auto-merge script, which its Auto-merge workflow runs from main, can run
  main's copy too, with no argument and REQUIRED_HEAD_SHA set to the head commit it read. It
  passes only when that commit is the head this run reads and both bots approved it, so its
  verdict and that commit are the same read. It exits with 3 when an approval is missing or the
  head moved, and with 1 when it couldn't decide, as after a failed call or an answer from GitHub
  it can't read, so auto-merge is turned off only on a verdict. An undecided run still says why
  in its summary and in an error line.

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

REVIEWER_APPROVALS_DECISION_SECONDS, REVIEWER_APPROVALS_CALL_SECONDS,
REVIEWER_APPROVALS_POLL_SECONDS, REVIEWER_APPROVALS_SETTLE_SECONDS and
REVIEWER_APPROVALS_STATUS_SECONDS, when set, replace DECISION_LIMIT_SECONDS,
CALL_TIMEOUT_SECONDS, POLL_SECONDS, SETTLE_LIMIT_SECONDS and STATUS_LIMIT_SECONDS with shorter
times. Only the self-check sets them, so its cases run the script itself without the real waits.
"""

import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
from collections.abc import Mapping
from typing import Any, NamedTuple, NoReturn


def seconds_setting(name: str, default: float) -> float:
    """The seconds the environment variable name gives, or default when it is unset or empty.

    A setting can only shorten the time, so no environment makes a run wait longer than this
    script says.
    """
    value = os.environ.get(name, "")
    if not value:
        return default
    try:
        seconds = float(value)
    except ValueError:
        sys.exit(f"{name} isn't a number of seconds: {value!r}")
    if not 0 <= seconds <= default:
        sys.exit(f"{name} must be from 0 to {default:g} seconds, not {value!r}")
    return seconds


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
# The longest one GitHub CLI call of --status may take, so a stalled call is tried again instead
# of holding the run.
CALL_TIMEOUT_SECONDS = seconds_setting("REVIEWER_APPROVALS_CALL_SECONDS", 60)
# The time all the GitHub CLI calls of a decision share. The merge queue's required job stops after
# 3 minutes, so this ends before it and the run still says why it failed.
DECISION_LIMIT_SECONDS = seconds_setting("REVIEWER_APPROVALS_DECISION_SECONDS", 150)
# The time all the GitHub CLI calls of one --status run share. Its job stops after 5 minutes, so
# this, with one POLL_SECONDS wait after it, ends before it. It is longer than SETTLE_LIMIT_SECONDS,
# so a run that stops looking on time never reaches it.
STATUS_LIMIT_SECONDS = seconds_setting("REVIEWER_APPROVALS_STATUS_SECONDS", 4 * 60)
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
# The title each reviewer's check run has when the bot refused to review the commit because it was
# over its review limit. The run still completes, so only its title tells it from a review.
REFUSED_TITLES = {"coderabbitai[bot]": "Review rate limited"}
# The commit status --status sets, and the longest description GitHub takes for one.
STATUS_CONTEXT = "Reviewer approvals so far"
DESCRIPTION_LIMIT = 140
# How long --status keeps looking while a bot that has reviewed the head commit still has its own
# check run going, and how often it looks.
SETTLE_LIMIT_SECONDS = seconds_setting("REVIEWER_APPROVALS_SETTLE_SECONDS", 2 * 60)
POLL_SECONDS = seconds_setting("REVIEWER_APPROVALS_POLL_SECONDS", 15)
# How many GitHub calls --status lets fail since the last write GitHub took before it fails.
CALL_ATTEMPTS = 4
# The review states that set a reviewer's standing. COMMENTED and PENDING don't.
DECIDING_STATES = {"APPROVED", "CHANGES_REQUESTED", "DISMISSED"}
GITHUB_CLI = shutil.which("gh") or "gh"
# What a GitHub call raises when GitHub refuses it, doesn't answer in time, or answers with
# something other than what its API documents.
GITHUB_FAILURES = (subprocess.CalledProcessError, subprocess.TimeoutExpired, KeyError, TypeError, ValueError)
# The exit status of a verdict that the head commit isn't approved by both bots, or isn't the
# commit REQUIRED_HEAD_SHA names. Only this status is a verdict: any other failure, such as a
# failed call or an answer from GitHub this script can't read, ends with another status, so a
# caller never takes it for a missing approval.
NOT_APPROVED = 3


class CallLimit:
    """How long the next GitHub CLI call may take.

    A run gives all its calls one deadline. A decision lets a slow read use the time a quick one
    left; --status also stops each call after CALL_TIMEOUT_SECONDS, so a stalled one is tried
    again while time is left.
    """

    def __init__(self) -> None:
        self.deadline: float | None = None
        self.each: float | None = CALL_TIMEOUT_SECONDS

    def start(self, seconds: float, *, each: float | None) -> None:
        """Gives the run's calls seconds from now, and each call at most each, when set."""
        self.deadline = time.monotonic() + seconds
        self.each = each

    def expired(self) -> bool:
        """Whether the run's shared time has run out."""
        return self.deadline is not None and time.monotonic() >= self.deadline

    def seconds(self) -> float:
        """The time the next call may take. Past the deadline it is too short for any call."""
        limits = [] if self.each is None else [self.each]
        if self.deadline is not None:
            limits.append(max(self.deadline - time.monotonic(), 0.001))
        return min(limits) if limits else CALL_TIMEOUT_SECONDS


CALL_LIMIT = CallLimit()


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
    except GITHUB_FAILURES as failure:
        print(
            f"::warning::The commits of #{number} could not be read, so every reviewer is needed: "
            f"{failure_detail(failure)}"
        )
        return REQUIRED_REVIEWERS, False
    return required_reviewers(author, commits, head), True


def recheck_exemption(
    repository: str,
    number: str,
    author: dict[str, Any] | None,
    reviewers: dict[str, str],
    reviews: list[dict[str, Any]],
) -> tuple[dict[str, str], list[dict[str, Any]]]:
    """(reviewers, reviews) once more, when the commits excused a reviewer.

    The commits are read after the reviews, so a skipped reviewer can request changes or approve
    while they are read. Its review ends the exemption, so the reviews are read again after the
    commits, and any reviewer they show deciding is needed again. A failed read raises, as the
    first read does.
    """
    if reviewers == REQUIRED_REVIEWERS:
        return reviewers, reviews
    fresh = pull_request_reviews(repository, number)
    needed = exempt_reviewers(author, fresh)
    return {login: name for login, name in REQUIRED_REVIEWERS.items() if login in reviewers or login in needed}, fresh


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
    return subprocess.run(arguments, check=True, capture_output=True, text=True, timeout=CALL_LIMIT.seconds()).stdout


def failure_detail(failure: Exception) -> str:
    """What a failed GitHub call said, or the failure itself when it said nothing."""
    detail = getattr(failure, "stderr", None)
    # A timed-out call holds what it captured as bytes, even with text=True.
    if isinstance(detail, bytes):
        detail = detail.decode(errors="replace")
    return (detail or str(failure)).strip()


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


def account(item: dict[str, Any], key: str) -> dict[str, Any] | None:
    """The account item names under key, or None for a deleted one.

    Anything but an object or null isn't the account GitHub documents, so it fails the read
    instead of a later step.
    """
    value = item.get(key)
    if value is not None and not isinstance(value, dict):
        raise TypeError(f"GitHub answered with a {key} that isn't an account.")
    return value


def accounts_checked(items: list[dict[str, Any]], *keys: str) -> list[dict[str, Any]]:
    """items, once each one's accounts under keys are objects or null."""
    for item in items:
        for key in keys:
            account(item, key)
    return items


def head_and_author(repository: str, number: str) -> tuple[str, dict[str, Any] | None]:
    """The SHA of the pull request's head commit, and its author as GitHub returns it."""
    pull_request = github_object(f"repos/{repository}/pulls/{number}")
    commit = pull_request["head"]["sha"]
    if not isinstance(commit, str) or not commit:
        raise TypeError(f"GitHub named no head commit for #{number}.")
    return commit, account(pull_request, "user")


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


def refused_reviews(
    latest_checks: dict[str, dict[str, Any] | None],
    reviewed: frozenset[str],
    reviewers: dict[str, str] = REQUIRED_REVIEWERS,
) -> list[str]:
    """The names of the required reviewers that refused to review the head commit.

    The arguments are still_reviewing's. A bot that has a review of the commit reviewed it, so a
    second request it refused changes nothing.
    """
    refused = []
    for login, name in reviewers.items():
        output = (latest_checks.get(login) or {}).get("output") or {}
        if login not in reviewed and login in REFUSED_TITLES and output.get("title") == REFUSED_TITLES[login]:
            refused.append(name)
    return refused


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
    known: bool


def missing_approvals(
    reviews: list[dict[str, Any]], head: str, reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> list[str]:
    """The names of the reviewers in reviewers that haven't approved the head commit."""
    return [name for login, name in reviewers.items() if not standing(reviews, login, head)[0]]


def commit_status(
    missing: list[str],
    reviewing: list[str],
    refused: list[str],
    head: str,
    reviewers: dict[str, str] = REQUIRED_REVIEWERS,
) -> tuple[str, str]:
    """(state, description) of the status for the head commit.

    missing names the reviewers that haven't approved it, reviewing those still reviewing it,
    refused those that refused to for their review limit, and reviewers every reviewer the pull
    request needs. A refusal is named only once nobody is reviewing and everyone else approved,
    since until then there is something else to wait for or to fix first.
    """
    if not missing:
        return "success", f"{' and '.join(reviewers.values())} approved {head[:7]}."
    if reviewing:
        return "pending", f"Waiting for {' and '.join(reviewing)} to finish reviewing {head[:7]}."
    finished = [name for name in missing if name not in refused]
    if not finished:
        return "pending", f"{' and '.join(refused)} is over its review limit, so ask it to review {head[:7]} again."
    return "failure", f"{' and '.join(finished)} finished reviewing {head[:7]} without approving it."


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
    author = account(pull_request, "user")
    reviewers, known = reviewers_for(repository, number, author, head, reviews)
    reviewers, reviews = recheck_exemption(repository, number, author, reviewers, reviews)
    lines = verdict(reviews, head, reviewers)[1]
    missing = missing_approvals(reviews, head, reviewers)
    reviewed = reviewed_logins(reviews, head)
    checks = latest_review_checks(repository, head) if missing else {}
    reviewing = still_reviewing(checks, reviewed, reviewers) if missing else []
    refused = refused_reviews(checks, reviewed, reviewers)
    state, description = commit_status(missing, reviewing, refused, head, reviewers)
    settling = still_settling(reviewing, reviewed, reviewers)
    return Decision(head, bool(pull_request.get("draft")), state, description, lines, settling, known)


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
    subprocess.run(arguments, check=True, capture_output=True, text=True, timeout=CALL_LIMIT.seconds())


def pull_request_commits(repository: str, number: str) -> list[dict[str, Any]]:
    """Every commit of the pull request, oldest first."""
    return accounts_checked(
        github_list(f"repos/{repository}/pulls/{number}/commits?per_page=100"), "author", "committer"
    )


def pull_request_reviews(repository: str, number: str) -> list[dict[str, Any]]:
    """Every review of the pull request, oldest first."""
    return accounts_checked(github_list(f"repos/{repository}/pulls/{number}/reviews?per_page=100"), "user")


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
    CALL_LIMIT.start(DECISION_LIMIT_SECONDS, each=None)
    try:
        # The reviews are read before the head, so they are never older than the head they meet.
        reviews = pull_request_reviews(repository, number)
        current_head, author = head_and_author(repository, number)
    except GITHUB_FAILURES as failure:
        undecided(number, f"#{number} or its reviews could not be read: {failure_detail(failure)}")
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
        try:
            reviewers, reviews = recheck_exemption(repository, number, author, reviewers, reviews)
        except GITHUB_FAILURES as failure:
            undecided(number, f"The reviews of #{number} could not be read again: {failure_detail(failure)}")
    else:
        reviewers, known = least, True
    passed, lines = verdict(reviews, current_head, reviewers)
    names = " and ".join(reviewers.values())
    heading = f"{names} approved the head commit." if passed else f"Waiting for {names} to approve the head commit."
    report = "\n".join([f"### Reviewer approvals: #{number}", "", heading, "", *lines])
    print(report)
    write_summary(report)
    if not passed and not known:
        undecided(
            number,
            f"The commits of #{number} could not be read, so whether its author's own approvals "
            "are enough isn't known.",
        )
    if not passed:
        print(
            f"::error::{names} must approve the head commit. The Auto-merge workflow turns "
            "auto-merge on once they have, and the pull request joins the merge queue then.",
            file=sys.stderr,
        )
        sys.exit(NOT_APPROVED)


def undecided(number: str, reason: str) -> NoReturn:
    """Ends a run that couldn't decide with exit 1, saying why in the summary and an error line."""
    message = f"{reason} This run decides nothing and fails; a later run reads GitHub again."
    write_summary("\n".join([f"### Reviewer approvals: #{number}", "", message]))
    print(f"::error::{message}", file=sys.stderr)
    sys.exit(1)


def pause(seconds: float) -> None:
    """Waits between reads."""
    time.sleep(seconds)


def run_status() -> None:
    """Sets the "Reviewer approvals so far" status of the pull request the environment names.

    It writes the status, then reads again, and stops once a read matches what it last wrote and
    no bot that has reviewed the head commit still has its check run going.
    """
    number = pull_request_number()
    repository = os.environ["GITHUB_REPOSITORY"]
    event_head = os.environ.get("EVENT_HEAD_SHA", "")
    CALL_LIMIT.start(STATUS_LIMIT_SECONDS, each=CALL_TIMEOUT_SECONDS)
    deadline = time.monotonic() + SETTLE_LIMIT_SECONDS
    written: tuple[str, str, str] | None = None
    failed = 0
    while True:
        try:
            decision = read_decision(repository, number)
        except GITHUB_FAILURES as failure:
            failed += 1
            print(f"::warning::GitHub could not be read: {failure_detail(failure)}")
            retry_or_fail(failed)
            continue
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
                # recorded as written: it is tried again. GitHub may still have stored a write
                # that timed out, so after a timeout no write counts as confirmed and the next
                # read is written again.
                failed += 1
                if isinstance(failure, subprocess.TimeoutExpired):
                    written = None
                print(f"::warning::The status could not be set: {failure_detail(failure)}")
                retry_or_fail(failed)
                continue
            written = (decision.head, decision.state, decision.description)
            failed = 0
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
        if not decision.known:
            # The status waits for every reviewer, which may be more than the head needs, so it
            # isn't settled until a read shows the commits.
            failed += 1
            print(f"::warning::The commits of #{number} could not be read, so they are read again.")
            retry_or_fail(failed)
            continue
        if not decision.settling or time.monotonic() >= deadline:
            return
        pause(POLL_SECONDS)


def retry_or_fail(failed: int) -> None:
    """Waits before --status tries a failed call again, or fails the run when it has tried enough.

    failed counts the calls that failed since the last write GitHub took. The run fails once
    CALL_ATTEMPTS have, or once a call fails after the run's shared STATUS_LIMIT_SECONDS, so with
    one POLL_SECONDS wait after it the run ends inside its job's time.
    """
    if failed >= CALL_ATTEMPTS or CALL_LIMIT.expired():
        print(
            f"::error::{failed} GitHub calls failed since the last status GitHub took, so it may still "
            "show an older decision.",
            file=sys.stderr,
        )
        sys.exit(1)
    pause(POLL_SECONDS)


# The self-check runs this script as its callers do, as a separate process, against a stand-in
# GitHub CLI that answers from a scenario file and records each status GitHub would store. A case
# checks only what a caller sees: the exit status, what the run printed and the statuses stored.
HEAD = "a" * 40
OLD = "b" * 40
RABBIT = "coderabbitai[bot]"
GITAR = "gitar-bot[bot]"
PERSON = {"login": "JoeOCT91", "type": "User"}
DEPENDABOT = {"login": "dependabot[bot]", "type": "Bot"}
# How long a case may run before it counts as hung, and how long a stalled stand-in call lasts.
# A stall models a GitHub call that never answers; the script must end it, so no case waits on it.
CASE_LIMIT_SECONDS = 20
STALL_SECONDS = 60
# The stand-in gh. The scenario maps each read to its answers, each tagged with how many statuses
# must be stored before it applies, so a case can change what GitHub shows once a status is set,
# as when a review lands meanwhile. Each answer is {"json": value}, {"fail": true} or
# {"stall": true}. Its "writes" letters answer the status writes in order: "a" stores one, "r"
# refuses it and "t" stores it but never answers, as when GitHub took a write whose answer was
# lost. Writes past the letters are stored. An answer with "slow" comes after that many seconds.
# Its "first" maps a read's kind to the answers its first calls get, in order, before the tagged
# answers apply, as when a read fails once and GitHub answers the next.
FAKE_GH = """
import json, os, sys, time, urllib.parse

def main():
    arguments = sys.argv[1:]
    with open(os.environ["FAKE_GH_SCENARIO"], encoding="utf-8") as source:
        scenario = json.load(source)
    stored_path = os.environ["FAKE_GH_STORED"]
    with open(stored_path, "a+", encoding="utf-8") as stored_file:
        stored_file.seek(0)
        stored = [line for line in stored_file.read().splitlines() if line]
    method = arguments[arguments.index("--method") + 1]
    path = next(argument for argument in arguments if argument.startswith("repos/"))
    if method == "POST":
        attempts_path = stored_path + ".attempts"
        with open(attempts_path, "a+", encoding="utf-8") as attempts_file:
            attempts_file.seek(0)
            attempt = len(attempts_file.read())
            attempts_file.write(".")
        letters = scenario.get("writes", "")
        answer = letters[attempt] if attempt < len(letters) else "a"
        if answer == "r":
            sys.exit("refused")
        fields = dict(
            arguments[index + 1].split("=", 1) for index, argument in enumerate(arguments) if argument == "-f"
        )
        with open(stored_path, "a", encoding="utf-8") as stored_file:
            stored_file.write(json.dumps({"state": fields["state"], "description": fields["description"]}) + "\\n")
        if answer == "t":
            time.sleep(float(os.environ["FAKE_GH_STALL"]))
        return
    route, _, query = path.partition("?")
    if route.endswith("/check-runs"):
        kind = "checks:" + urllib.parse.parse_qs(query)["check_name"][0]
    elif route.endswith("/reviews"):
        kind = "reviews"
    elif route.endswith("/commits"):
        kind = "commits"
    else:
        kind = "pull"
    first = scenario.get("first", {}).get(kind, [])
    with open(stored_path + "." + kind.replace(":", "-"), "a+", encoding="utf-8") as calls_file:
        calls_file.seek(0)
        call = len(calls_file.read())
        calls_file.write(".")
    if call < len(first):
        answer = first[call]
    else:
        answer = [entry for after, entry in scenario[kind] if after <= len(stored)][-1]
    time.sleep(answer.get("slow", 0))
    if answer.get("stall"):
        time.sleep(float(os.environ["FAKE_GH_STALL"]))
    if answer.get("fail"):
        sys.exit("GitHub refused the read")
    value = answer["json"]
    print(json.dumps([value] if "--slurp" in arguments else value))

main()
"""


class Outcome(NamedTuple):
    """What one run of the script showed: its exit status, its output and the statuses stored."""

    exit_status: int | None
    output: str
    statuses: list[dict[str, str]]


def check_run(app: str, status: str = "completed") -> dict[str, Any]:
    """A check run as the API returns it, with only the fields the status reads."""
    return {"id": 1, "app": {"slug": app}, "status": status}


def review(login: str, state: str, commit: str = HEAD, account_type: str = "Bot") -> dict[str, Any]:
    """A review as the API returns it, with only the fields the verdict reads."""
    return {"user": {"login": login, "type": account_type}, "state": state, "commit_id": commit}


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
BOTH_APPROVED = [review(RABBIT, "APPROVED"), review(GITAR, "APPROVED")]
BOTH_FINISHED = {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot")}
# What a commit read answers: the commits, a refusal or a call that never answers.
COMMIT_READS = {"answered": None, "refused": {"fail": True}, "timeout": {"stall": True}}


def github(
    reviews: list[dict[str, Any]],
    author: dict[str, Any] | None = PERSON,
    *,
    commits: list[dict[str, Any]] | None = None,
    checks: Mapping[str, dict[str, Any] | None] | None = None,
    commit_read: str = "answered",
) -> dict[str, Any]:
    """A scenario for pull request 1 at HEAD, ready, as GitHub answers it until a status is stored.

    checks holds each reviewer's newest check run on HEAD, or None for none, and is both bots'
    completed runs when left out. commits are Dependabot's own when left out.
    """
    latest = BOTH_FINISHED if checks is None else checks
    commit_answer = COMMIT_READS[commit_read] or {"json": BY_DEPENDABOT if commits is None else commits}
    scenario: dict[str, Any] = {
        "pull": [[0, {"json": {"head": {"sha": HEAD}, "user": author, "draft": False}}]],
        "reviews": [[0, {"json": reviews}]],
        "commits": [[0, commit_answer]],
    }
    for login, (_, name) in REVIEW_CHECKS.items():
        found = latest.get(login)
        scenario[f"checks:{name}"] = [[0, {"json": {"check_runs": [found] if found else []}}]]
    return scenario


def once_stored(scenario: dict[str, Any], stored: int, **later: object) -> dict[str, Any]:
    """The scenario, with the reads later names answering as given once stored statuses are set.

    A key is a read's kind, with checks_CodeRabbit and checks_Gitar for the bots' check runs.
    """
    for kind, value in later.items():
        scenario[kind.replace("checks_", "checks:")].append([stored, {"json": value}])
    return scenario


def checks_answer(check: dict[str, Any] | None) -> dict[str, Any]:
    """A check-run read that answers with the one check run, or none."""
    return {"check_runs": [check] if check else []}


def run_script(
    scenario: dict[str, Any], *arguments: str, call_seconds: float | None = None, **environment: str
) -> Outcome:
    """Runs this script with arguments against the stand-in gh answering scenario.

    Its waits between reads take no time, and a bot still settling is looked at again for up to
    10 seconds. call_seconds shortens each call's time limit, for cases where a call stalls.
    environment adds variables such as REQUIRED_HEAD_SHA.
    """
    with tempfile.TemporaryDirectory() as folder:
        place = pathlib.Path(folder)
        fake = place / "gh"
        fake.write_text(f"#!{sys.executable} -I\n{FAKE_GH}", encoding="utf-8")
        fake.chmod(0o700)
        (place / "scenario.json").write_text(json.dumps(scenario), encoding="utf-8")
        stored_path = place / "stored.jsonl"
        variables = {
            name: value
            for name, value in os.environ.items()
            if name not in {"GITHUB_STEP_SUMMARY", "EVENT_HEAD_SHA", "REQUIRED_HEAD_SHA", "GITHUB_RUN_ID"}
        }
        variables |= {
            "PATH": f"{place}{os.pathsep}{os.environ.get('PATH', '')}",
            "GH_TOKEN": "unused",
            "GITHUB_REPOSITORY": "owner/repo",
            "PULL_REQUEST_NUMBER": "1",
            "REVIEWER_APPROVALS_POLL_SECONDS": "0",
            "REVIEWER_APPROVALS_SETTLE_SECONDS": "10",
            "FAKE_GH_SCENARIO": str(place / "scenario.json"),
            "FAKE_GH_STORED": str(stored_path),
            "FAKE_GH_STALL": str(STALL_SECONDS),
            **environment,
        }
        if call_seconds is not None:
            variables["REVIEWER_APPROVALS_CALL_SECONDS"] = str(call_seconds)
            variables["REVIEWER_APPROVALS_DECISION_SECONDS"] = str(call_seconds)
        try:
            # The arguments are this script's own path and flags.
            finished = subprocess.run(
                [sys.executable, "-I", __file__, *arguments],
                env=variables,
                capture_output=True,
                text=True,
                timeout=CASE_LIMIT_SECONDS,
                check=False,
            )
        except subprocess.TimeoutExpired:
            return Outcome(None, "the run didn't end", [])
        stored = stored_path.read_text(encoding="utf-8").splitlines() if stored_path.exists() else []
        return Outcome(finished.returncode, finished.stdout + finished.stderr, [json.loads(line) for line in stored])


def last_status(outcome: Outcome) -> tuple[str, str]:
    """(state, description) of the status GitHub holds after the run, or empty strings for none."""
    if not outcome.statuses:
        return "", ""
    return outcome.statuses[-1]["state"], outcome.statuses[-1]["description"]


# (reviews oldest first, the decision's exit status, promise), for a person's pull request.
CASES = [
    (BOTH_APPROVED, 0, "both bots approving the head commit passes"),
    ([review(RABBIT, "APPROVED")], NOT_APPROVED, "CodeRabbit's approval alone fails"),
    ([review(GITAR, "APPROVED")], NOT_APPROVED, "Gitar's approval alone fails"),
    ([], NOT_APPROVED, "no reviews fail"),
    (
        [review(RABBIT, "APPROVED"), review(GITAR, "APPROVED", OLD)],
        NOT_APPROVED,
        "an approval of an older commit fails",
    ),
    ([*BOTH_APPROVED, review(GITAR, "CHANGES_REQUESTED")], NOT_APPROVED, "changes requested after an approval fail"),
    (
        [review(RABBIT, "CHANGES_REQUESTED"), *BOTH_APPROVED],
        0,
        "an approval after changes were requested passes",
    ),
    (
        [*BOTH_APPROVED, review(RABBIT, "COMMENTED"), review(GITAR, "COMMENTED")],
        0,
        "a later comment-only review keeps the approval",
    ),
    (
        [
            review(RABBIT, "APPROVED"),
            review(GITAR, "APPROVED", OLD),
            review(GITAR, "DISMISSED", OLD),
            review(GITAR, "COMMENTED"),
        ],
        NOT_APPROVED,
        "a dismissed approval followed by only a comment fails",
    ),
    ([review(RABBIT, "APPROVED"), review(GITAR, "DISMISSED")], NOT_APPROVED, "a dismissed review fails"),
    (
        [review(RABBIT, "APPROVED"), review("JoeOCT91", "APPROVED", account_type="User")],
        NOT_APPROVED,
        "a person's approval doesn't stand in for Gitar's",
    ),
    (
        [review(RABBIT, "APPROVED"), review(GITAR, "APPROVED", account_type="User")],
        NOT_APPROVED,
        "an account that isn't a bot can't pass as one",
    ),
    (
        [review(RABBIT, "APPROVED"), {"user": None, "state": "APPROVED", "commit_id": HEAD}, review(GITAR, "APPROVED")],
        0,
        "a review from a deleted account is skipped",
    ),
]

# (author, its pull request's commits, whether Gitar's approval alone passes it, promise)
AUTHOR_CASES = [
    (PERSON, [commit("JoeOCT91")], False, "a person's pull request needs both bots"),
    (DEPENDABOT, BY_DEPENDABOT, True, "Dependabot's pull request needs only Gitar"),
    (DEPENDABOT, BY_DEPENDABOT * 2, True, "Dependabot's own rebase keeps the exemption"),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", sha=OLD), commit("JoeOCT91")],
        False,
        "a commit someone else pushed brings CodeRabbit back",
    ),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", sha=OLD), commit(None)],
        False,
        "a commit GitHub matched to no account brings CodeRabbit back",
    ),
    (DEPENDABOT, [commit("dependabot[bot]", verified=False)], False, "an unverified commit brings CodeRabbit back"),
    (DEPENDABOT, [], False, "no commits read means no exemption"),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", committer="JoeOCT91")],
        False,
        "a commit someone rewrote keeps Dependabot as author but not as GitHub's own, so no exemption",
    ),
    (
        DEPENDABOT,
        BY_DEPENDABOT * COMMIT_LIST_LIMIT,
        False,
        "a list at GitHub's commit cap may hide a commit, so it means no exemption",
    ),
    (
        {"login": "dependabot[bot]", "type": "User"},
        BY_DEPENDABOT,
        False,
        "an account that isn't a bot can't take Dependabot's exemption",
    ),
    ({"login": "renovate[bot]", "type": "Bot"}, [commit("renovate[bot]")], False, "another bot needs both bots"),
    (
        DEPENDABOT,
        [commit("dependabot[bot]", sha=OLD)],
        False,
        "commits that end at another head, read after a push, mean no exemption",
    ),
    (None, [], False, "a deleted author needs both bots"),
]

# (reviews oldest first, the decision's exit status, promise), for Dependabot's own pull request.
DEPENDABOT_CASES = [
    ([review(GITAR, "APPROVED")], 0, "Gitar's approval alone passes Dependabot's pull request"),
    ([review(RABBIT, "APPROVED")], NOT_APPROVED, "CodeRabbit's approval alone doesn't pass Dependabot's pull request"),
    ([review(GITAR, "APPROVED", OLD)], NOT_APPROVED, "Gitar's approval of an older commit doesn't pass it"),
    ([review(GITAR, "CHANGES_REQUESTED")], NOT_APPROVED, "Gitar asking for changes holds it"),
    (BOTH_APPROVED, 0, "both approvals pass Dependabot's pull request"),
    (
        [review(RABBIT, "APPROVED", OLD), review(RABBIT, "DISMISSED", OLD), review(GITAR, "APPROVED")],
        NOT_APPROVED,
        "CodeRabbit's withdrawn review holds Dependabot's pull request",
    ),
    (
        [review(RABBIT, "CHANGES_REQUESTED"), review(GITAR, "APPROVED")],
        NOT_APPROVED,
        "CodeRabbit's change request holds Dependabot's pull request",
    ),
]

# (REQUIRED_HEAD_SHA, the decision's exit status with both bots' approvals of HEAD, promise)
HEAD_CASES = [
    (HEAD, 0, "a run for the current head goes on to the verdict"),
    ("", 0, "a run that names no head checks the current one"),
    (OLD, NOT_APPROVED, "a run for an older head stops, since the pull request moved on"),
]

# (reviews, the decision's exit status when Dependabot's commits can't be read, promise). A
# verdict the reviews give alone never waits on the commits, so it stands; a pass that turns on
# the commits ends the run undecided (exit 1), so no caller takes it for a missing approval.
UNREAD_COMMIT_CASES = [
    ([review(GITAR, "APPROVED")], 1, "Gitar's approval alone ends the run undecided"),
    (BOTH_APPROVED, 0, "both approvals pass without the commits"),
    ([review(GITAR, "DISMISSED")], NOT_APPROVED, "Gitar's withdrawn approval is a verdict"),
    ([review(GITAR, "CHANGES_REQUESTED")], NOT_APPROVED, "Gitar's refusal is a verdict"),
    (
        [review(RABBIT, "APPROVED", OLD), review(RABBIT, "DISMISSED", OLD), review(GITAR, "APPROVED")],
        NOT_APPROVED,
        "CodeRabbit's withdrawn review is a verdict",
    ),
    (
        [review(RABBIT, "CHANGES_REQUESTED"), review(GITAR, "APPROVED")],
        NOT_APPROVED,
        "CodeRabbit's change request is a verdict",
    ),
]

# (each reviewer's newest check run on HEAD, logins with only a comment on HEAD, the names the
#  status still waits for, promise). Neither bot has approved, so the status fails once both
# finished.
WAIT_CASES = [
    (BOTH_FINISHED, (), [], "both bots' check runs completed means both finished"),
    (
        {RABBIT: check_run("coderabbitai", "waiting"), GITAR: check_run("gitar-bot")},
        (),
        ["CodeRabbit"],
        "a check run whose status isn't completed is still reviewing",
    ),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot", "in_progress")},
        (),
        ["Gitar"],
        "Gitar's check run in progress means Gitar is still reviewing",
    ),
    (
        {RABBIT: check_run("coderabbitai", "queued"), GITAR: None},
        (),
        ["CodeRabbit", "Gitar"],
        "a queued check run, or none yet, means still reviewing",
    ),
    ({RABBIT: None, GITAR: None}, (), ["CodeRabbit", "Gitar"], "no check runs at all means both are still reviewing"),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("github-actions")},
        (),
        ["Gitar"],
        "a check run of the same name from another app doesn't count",
    ),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: None},
        (GITAR,),
        [],
        "a review of the head commit with no check run of the bot's own means it finished",
    ),
    (
        {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot", "in_progress")},
        (GITAR,),
        ["Gitar"],
        "a check run still in progress keeps the bot reviewing, even after a review",
    ),
    (
        {RABBIT: None, GITAR: check_run("gitar-bot")},
        (GITAR,),
        ["CodeRabbit"],
        "another bot's review doesn't finish one with no check run",
    ),
]

# (scenario, the state of the status GitHub holds at the end, words its description holds,
#  promise)
STATUS_CASES = [
    (github(BOTH_APPROVED), "success", "CodeRabbit and Gitar approved", "both approvals set the status to success"),
    (
        github([review(GITAR, "APPROVED")], checks={RABBIT: check_run("coderabbitai", "in_progress"), GITAR: None}),
        "pending",
        "Waiting for CodeRabbit",
        "a bot still reviewing keeps the status pending",
    ),
    (
        github(
            [review(RABBIT, "CHANGES_REQUESTED", OLD)],
            checks={RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot", "in_progress")},
        ),
        "pending",
        "Waiting for Gitar",
        "one bot finished without approving stays pending while the other reviews",
    ),
    (
        github([review(RABBIT, "CHANGES_REQUESTED", OLD), review(GITAR, "APPROVED")]),
        "failure",
        "CodeRabbit finished reviewing",
        "the status fails only once both finished and one didn't approve",
    ),
    (
        github([review(GITAR, "APPROVED")], DEPENDABOT, checks={RABBIT: None, GITAR: check_run("gitar-bot")}),
        "success",
        "Gitar approved",
        "Dependabot's success names only Gitar, and CodeRabbit's missing check run doesn't hold it",
    ),
    (
        github(
            [review(GITAR, "CHANGES_REQUESTED")],
            DEPENDABOT,
            commits=[commit("dependabot[bot]", sha=OLD), commit("JoeOCT91")],
            checks={RABBIT: check_run("coderabbitai", "in_progress"), GITAR: check_run("gitar-bot")},
        ),
        "pending",
        "CodeRabbit",
        (
            "the status waits for CodeRabbit on a Dependabot pull request someone else pushed to, "
            "even after Gitar's refusal"
        ),
    ),
    (
        once_stored(
            github(
                [review(GITAR, "APPROVED"), review(RABBIT, "COMMENTED")],
                checks={RABBIT: check_run("coderabbitai", "in_progress"), GITAR: check_run("gitar-bot")},
            ),
            1,
            checks_CodeRabbit=checks_answer(check_run("coderabbitai")),
        ),
        "failure",
        "CodeRabbit finished reviewing",
        "a bot that reviewed while its check run is going is looked at again",
    ),
]
REFUSED = check_run("coderabbitai") | {"output": {"title": REFUSED_TITLES[RABBIT]}}
REFUSED_CHECKS = {RABBIT: REFUSED, GITAR: check_run("gitar-bot")}
STATUS_CASES += [
    (
        github([review(GITAR, "APPROVED")], checks=REFUSED_CHECKS),
        "pending",
        "CodeRabbit is over its review limit",
        "a review refused for its limit is still owed, though its check run completed",
    ),
    (
        github([review(RABBIT, "APPROVED", OLD), review(GITAR, "APPROVED")], checks=REFUSED_CHECKS),
        "pending",
        "CodeRabbit is over its review limit",
        "a review of an older commit doesn't stand for the refused one",
    ),
    (
        github([review(RABBIT, "CHANGES_REQUESTED"), review(GITAR, "APPROVED")], checks=REFUSED_CHECKS),
        "failure",
        "CodeRabbit finished reviewing",
        "a second request refused after a review of the head changes nothing",
    ),
    (
        github([review(GITAR, "CHANGES_REQUESTED")], checks=REFUSED_CHECKS),
        "failure",
        "Gitar finished reviewing",
        "another bot's refusal to approve comes before the refused review",
    ),
]
# A bot that hasn't reviewed the head commit starts its own run when it does, so this run stops
# after one write instead of looking again until the settle limit, which the case runs at its
# full length.
UNREVIEWED_CASE = github(
    [review(GITAR, "APPROVED")],
    checks={RABBIT: check_run("coderabbitai", "in_progress"), GITAR: check_run("gitar-bot")},
)


def changing_decision(writes: str) -> dict[str, Any]:
    """A scenario whose status changes once one is stored, as when a review lands meanwhile.

    It waits for CodeRabbit, then CodeRabbit finishes without approving.
    """
    waiting = {RABBIT: check_run("coderabbitai", "in_progress"), GITAR: check_run("gitar-bot")}
    scenario = github([review(GITAR, "APPROVED")], checks=waiting)
    scenario["writes"] = writes
    return once_stored(
        scenario,
        1,
        reviews=[review(GITAR, "APPROVED"), review(RABBIT, "CHANGES_REQUESTED", OLD)],
        checks_CodeRabbit=checks_answer(check_run("coderabbitai")),
    )


# (GitHub's answers to the status writes, the run's exit status, promise)
WRITE_CASES = [
    ("r" * (CALL_ATTEMPTS - 1) + "a", 0, "a refused write is tried again until GitHub takes it"),
    ("r" * CALL_ATTEMPTS, 1, "the run fails once GitHub refused every attempt, so no stale status passes"),
    (
        "r" * (CALL_ATTEMPTS - 1) + "a" + "r" * (CALL_ATTEMPTS - 1) + "a",
        0,
        "only refusals in a row count, so an accepted write starts the count again",
    ),
    ("t" * (CALL_ATTEMPTS - 1) + "a", 0, "a write that times out is tried again like a refused one"),
    ("t" * CALL_ATTEMPTS, 1, "the run fails once every write timed out, so no stale status passes"),
]

# (the read that fails, how its first calls fail, the run's exit status, promise). Both bots
# finished and CodeRabbit didn't approve, so every read is needed, and a run that reads GitHub in
# the end sets the status to failure.
READ_CASES = [
    ("reviews", [{"fail": True}], 0, "a refused read is tried again"),
    ("pull", [{"stall": True}], 0, "a read that never answers is tried again"),
    ("checks:Gitar", [{"fail": True}] * (CALL_ATTEMPTS - 1), 0, "a read is tried until GitHub answers it"),
    ("reviews", [{"fail": True}] * CALL_ATTEMPTS, 1, "the run fails once every read failed"),
    ("pull", [{"fail": True}, {"stall": True}] * CALL_ATTEMPTS, 1, "refused and stalled reads count together"),
]


def decision_failures() -> int:
    """Runs the cases for the decision, and returns how many failed."""
    failures = 0
    cases = [(github(reviews), {}, expected, promise) for reviews, expected, promise in CASES]
    cases += [
        (github([review(GITAR, "APPROVED")], author, commits=commits), {}, 0 if alone else NOT_APPROVED, promise)
        for author, commits, alone, promise in AUTHOR_CASES
    ]
    cases += [(github(reviews, DEPENDABOT), {}, expected, promise) for reviews, expected, promise in DEPENDABOT_CASES]
    cases += [
        (github(BOTH_APPROVED), {"REQUIRED_HEAD_SHA": required_head}, expected, promise)
        for required_head, expected, promise in HEAD_CASES
    ]
    cases += [
        (github(reviews, DEPENDABOT, commit_read="refused"), {}, expected, f"{promise} (commits refused)")
        for reviews, expected, promise in UNREAD_COMMIT_CASES
    ]
    for scenario, environment, expected, promise in cases:
        outcome = run_script(scenario, **environment)
        if outcome.exit_status != expected:
            failures += 1
            print(f"FAIL: {promise}: expected exit {expected}, got {outcome.exit_status}", file=sys.stderr)
    # A commit read that never answers must end inside the decision's time, as a refused one does.
    for reviews, expected, promise in UNREAD_COMMIT_CASES:
        # The time covers the reads before the stalled one too, which are slow on a one-core runner.
        outcome = run_script(github(reviews, DEPENDABOT, commit_read="timeout"), call_seconds=5)
        if outcome.exit_status != expected:
            failures += 1
            print(
                f"FAIL: {promise} (commits stalled): expected exit {expected}, got {outcome.exit_status}",
                file=sys.stderr,
            )
    # A change request that lands while the commits are read ends the exemption it would have given.
    late_refusal = github([review(GITAR, "APPROVED")], DEPENDABOT)
    late_refusal["first"] = {"reviews": [{"json": [review(GITAR, "APPROVED")]}]}
    late_refusal["reviews"] = [[0, {"json": [review(GITAR, "APPROVED"), review(RABBIT, "CHANGES_REQUESTED")]}]]
    outcome = run_script(late_refusal)
    if outcome.exit_status != NOT_APPROVED:
        failures += 1
        print(
            f"FAIL: CodeRabbit's change request during the commit read holds the pull request: "
            f"expected exit {NOT_APPROVED}, got {outcome.exit_status}",
            file=sys.stderr,
        )
    # A second read of the reviews that fails leaves the run undecided, never passed.
    unread_again = github([review(GITAR, "APPROVED")], DEPENDABOT)
    unread_again["first"] = {"reviews": [{"json": [review(GITAR, "APPROVED")]}]}
    unread_again["reviews"] = [[0, {"fail": True}]]
    outcome = run_script(unread_again)
    if outcome.exit_status != 1 or "could not be read" not in outcome.output:
        failures += 1
        print(f"FAIL: reviews that can't be read again end the run undecided: {outcome.exit_status}", file=sys.stderr)
    output = run_script(github([review(RABBIT, "APPROVED", OLD)])).output
    if "not the head commit" not in output or "hasn't approved" not in output:
        failures += 1
        print("FAIL: the summary says why each reviewer is missing", output, sep="\n  ", file=sys.stderr)
    return failures


def stalled_read_failures() -> int:
    """Runs a decision against reads that never answer, and returns how many failed.

    A stalled read must end the run inside its time, with no verdict, instead of using up the
    job's time.
    """
    failures = 0
    stalled_pull = github(BOTH_APPROVED)
    stalled_pull["pull"] = [[0, {"stall": True}]]
    stalled_reviews = github(BOTH_APPROVED)
    stalled_reviews["reviews"] = [[0, {"stall": True}]]
    refused_pull = github(BOTH_APPROVED)
    refused_pull["pull"] = [[0, {"fail": True}]]
    refused_reviews = github(BOTH_APPROVED)
    refused_reviews["reviews"] = [[0, {"fail": True}]]
    reads = (
        (stalled_pull, "a read that never answers"),
        (stalled_reviews, "a paged read that never answers"),
        (refused_pull, "a refused read"),
        (refused_reviews, "a refused paged read"),
    )
    for scenario, promise in reads:
        outcome = run_script(scenario, call_seconds=1)
        if outcome.exit_status != 1 or "::error::" not in outcome.output or "could not be read" not in outcome.output:
            failures += 1
            print(
                f"FAIL: {promise} ends the run undecided and says why: {outcome.exit_status}",
                outcome.output,
                sep="\n  ",
                file=sys.stderr,
            )
    # A decision's calls share its time, so a read slower than one --status call may take still
    # decides when GitHub answers it in time.
    slow_reviews = github(BOTH_APPROVED)
    slow_reviews["reviews"] = [[0, {"json": BOTH_APPROVED, "slow": 2}]]
    outcome = run_script(slow_reviews, REVIEWER_APPROVALS_CALL_SECONDS="1", REVIEWER_APPROVALS_DECISION_SECONDS="10")
    if outcome.exit_status != 0:
        failures += 1
        print(
            f"FAIL: a slow read answered within the decision's time decides it: {outcome.exit_status}", file=sys.stderr
        )
    return failures


def status_failures() -> int:
    """Runs the cases for the commit status, and returns how many failed."""
    failures = 0
    cases = [
        (scenario, expected_state, words, promise, {}) for scenario, expected_state, words, promise in STATUS_CASES
    ]
    cases.append(
        (
            UNREVIEWED_CASE,
            "pending",
            "Waiting for CodeRabbit",
            "a bot that hasn't reviewed yet isn't looked at again",
            {"REVIEWER_APPROVALS_SETTLE_SECONDS": ""},
        )
    )
    for checks, commented, waiting, promise in WAIT_CASES:
        scenario = github([review(login, "COMMENTED") for login in commented], checks=checks)
        if waiting:
            words = f"Waiting for {' and '.join(waiting)}"
            cases.append((scenario, "pending", words, promise, {"REVIEWER_APPROVALS_SETTLE_SECONDS": "0"}))
        else:
            cases.append((scenario, "failure", "finished reviewing", promise, {}))
    for scenario, expected_state, words, promise, environment in cases:
        outcome = run_script(scenario, "--status", **environment)
        state, description = last_status(outcome)
        if outcome.exit_status != 0 or state != expected_state or words not in description:
            failures += 1
            print(
                f"FAIL: {promise}: expected {expected_state} with {words!r}, got exit {outcome.exit_status}, "
                f"{state}: {description}",
                file=sys.stderr,
            )
        if any(len(status["description"]) > DESCRIPTION_LIMIT for status in outcome.statuses):
            failures += 1
            print(f"FAIL: {promise}: a description is longer than GitHub takes", file=sys.stderr)
    # The status reads the reviews again after the commits too, before it writes anything.
    late_refusal = github([review(GITAR, "APPROVED")], DEPENDABOT)
    late_refusal["first"] = {"reviews": [{"json": [review(GITAR, "APPROVED")]}]}
    late_refusal["reviews"] = [[0, {"json": [review(GITAR, "APPROVED"), review(RABBIT, "CHANGES_REQUESTED")]}]]
    outcome = run_script(late_refusal, "--status")
    if outcome.exit_status != 0 or any(status["state"] == "success" for status in outcome.statuses):
        failures += 1
        print(f"FAIL: a change request during the commit read never shows success: {outcome.statuses}", file=sys.stderr)
    for writes, expected_exit, promise in WRITE_CASES:
        call_seconds = 1 if "t" in writes else None
        outcome = run_script(changing_decision(writes), "--status", call_seconds=call_seconds)
        state = last_status(outcome)[0]
        if outcome.exit_status != expected_exit or (expected_exit == 0 and state != "failure"):
            failures += 1
            print(
                f"FAIL: {promise}: expected exit {expected_exit}, got {outcome.exit_status}, {state}", file=sys.stderr
            )
    return failures + read_failures() + timed_out_write_failures()


def read_failures() -> int:
    """Runs --status against reads that fail, and returns how many cases failed."""
    failures = 0
    for kind, answers, expected_exit, promise in READ_CASES:
        scenario = github([review(RABBIT, "CHANGES_REQUESTED", OLD), review(GITAR, "APPROVED")])
        scenario["first"] = {kind: answers}
        outcome = run_script(scenario, "--status", call_seconds=1)
        state = last_status(outcome)[0]
        expected_state = "failure" if expected_exit == 0 else ""
        if outcome.exit_status != expected_exit or state != expected_state:
            failures += 1
            print(
                f"FAIL: {promise}: expected exit {expected_exit} with {expected_state or 'no status'}, "
                f"got {outcome.exit_status}, {state or 'no status'}",
                file=sys.stderr,
            )
    # A call that fails once the run's time has run out ends the run at once, so it ends inside
    # its job.
    # The run's time is gone before the first read, so that read fails, and the run must stop
    # after that one failure instead of trying again CALL_ATTEMPTS times.
    late = github(BOTH_APPROVED)
    outcome = run_script(late, "--status", REVIEWER_APPROVALS_STATUS_SECONDS="0")
    tries = outcome.output.count("GitHub could not be read")
    if outcome.exit_status != 1 or outcome.statuses or tries != 1:
        failures += 1
        print(
            f"FAIL: a call that fails after the run's time ends the run: exit {outcome.exit_status}, "
            f"{tries} failed reads",
            file=sys.stderr,
        )
    # The settle limit ends only the looking again, so a write refused after it is still tried.
    refused_late = github(BOTH_APPROVED)
    refused_late["writes"] = "ra"
    outcome = run_script(refused_late, "--status", REVIEWER_APPROVALS_SETTLE_SECONDS="0")
    if outcome.exit_status != 0 or last_status(outcome)[0] != "success":
        failures += 1
        print(
            f"FAIL: a write refused after the settle limit is tried again: {outcome.exit_status}, "
            f"{last_status(outcome)[0] or 'no status'}",
            file=sys.stderr,
        )
    # The run's calls share one budget, so reads that each answer within a call's time still
    # can't hold the run past it.
    slow = github(BOTH_APPROVED)
    slow["reviews"] = [[0, {"json": BOTH_APPROVED, "slow": 3}]]
    outcome = run_script(slow, "--status", REVIEWER_APPROVALS_CALL_SECONDS="5", REVIEWER_APPROVALS_STATUS_SECONDS="2")
    if outcome.exit_status != 1 or outcome.statuses:
        failures += 1
        print(f"FAIL: slow reads can't run past the run's time: {outcome.exit_status}", file=sys.stderr)
    return failures + unread_commit_status_failures()


def unread_commit_status_failures() -> int:
    """Runs --status on a Dependabot pull request with unreadable commits; returns how many failed.

    Gitar approved and CodeRabbit finished without a deciding review, so only the commits tell
    whether Gitar's approval is enough.
    """
    failures = 0
    # (how the first commit reads fail, the run's exit status, the state GitHub holds at the end,
    #  promise)
    cases = [
        ([{"fail": True}] * 2, 0, "success", "the commits are read again until a read shows them"),
        (
            [{"fail": True}] * (CALL_ATTEMPTS + 1),
            1,
            "failure",
            "the run fails once every commit read since its status was set failed",
        ),
    ]
    for answers, expected_exit, expected_state, promise in cases:
        scenario = github([review(GITAR, "APPROVED")], DEPENDABOT)
        scenario["first"] = {"commits": answers}
        outcome = run_script(scenario, "--status")
        state = last_status(outcome)[0]
        if outcome.exit_status != expected_exit or state != expected_state:
            failures += 1
            print(
                f"FAIL: {promise}: expected exit {expected_exit} with {expected_state}, "
                f"got {outcome.exit_status}, {state or 'no status'}",
                file=sys.stderr,
            )
    return failures + malformed_account_failures()


def malformed_account_failures() -> int:
    """Runs decisions and status runs on GitHub answers whose accounts aren't accounts.

    Returns how many failed. Such an answer fails the read, so the run ends undecided and says
    why instead of crashing or taking the account as a deleted one.
    """
    failures = 0
    for name, scenario in MALFORMED_ACCOUNT_CASES:
        for arguments, run_name in (((), "a decision"), (("--status",), "a status run")):
            outcome = run_script(scenario, *arguments)
            if outcome.exit_status != 1 or "Traceback" in outcome.output or "account" not in outcome.output:
                failures += 1
                print(
                    f"FAIL: {run_name} fails {name}: {outcome.exit_status}",
                    outcome.output,
                    sep="\n  ",
                    file=sys.stderr,
                )
    return failures


def authored_by(author: object) -> dict[str, Any]:
    """A scenario where both bots approved a pull request whose author GitHub gives as author."""
    scenario = github(BOTH_APPROVED)
    scenario["pull"][0][1]["json"]["user"] = author
    return scenario


def malformed_commit(**accounts: object) -> dict[str, Any]:
    """Dependabot's own commit, with the accounts given in place of its own."""
    return commit("dependabot[bot]") | accounts


# (what is malformed, a scenario where it decides the run). The commits are read only for
# Dependabot's pull request with Gitar's approval alone.
MALFORMED_ACCOUNT_CASES = [
    ("a review whose account isn't one", github([{"user": "gitar-bot[bot]", "state": "APPROVED", "commit_id": HEAD}])),
    ("a review whose account is an empty list", github([{"user": [], "state": "APPROVED", "commit_id": HEAD}])),
    ("a pull request whose author isn't an account", authored_by("JoeOCT91")),
    ("a pull request whose author is an empty list", authored_by([])),
    (
        "a commit whose author isn't an account",
        github([review(GITAR, "APPROVED")], DEPENDABOT, commits=[malformed_commit(author="dependabot[bot]")]),
    ),
    (
        "a commit whose committer is an empty list",
        github([review(GITAR, "APPROVED")], DEPENDABOT, commits=[malformed_commit(committer=[])]),
    ),
]


def setting_failures() -> int:
    """Runs the script with time settings it must refuse, and returns how many cases failed.

    A setting can only shorten a wait, so a run with any other value stops before it calls GitHub
    and names the setting.
    """
    failures = 0
    for value in ("soon", "-1", "61", "nan"):
        outcome = run_script(github(BOTH_APPROVED), REVIEWER_APPROVALS_CALL_SECONDS=value)
        named = "REVIEWER_APPROVALS_CALL_SECONDS" in outcome.output
        if outcome.exit_status in {0, None} or not named or outcome.statuses:
            failures += 1
            print(f"FAIL: a call time of {value!r} is refused: {outcome.exit_status}", outcome.output, file=sys.stderr)
    for value in ("0", "30"):
        outcome = run_script(github(BOTH_APPROVED), REVIEWER_APPROVALS_CALL_SECONDS=value)
        if outcome.exit_status != 0:
            failures += 1
            print(f"FAIL: a call time of {value!r} is taken: {outcome.exit_status}", outcome.output, file=sys.stderr)
    return failures


def timed_out_write_failures() -> int:
    """Runs a status write that times out after GitHub stored it, and returns how many failed.

    GitHub shows the run a wait for CodeRabbit, then CodeRabbit finishing without approving, then
    a wait again as CodeRabbit reviews once more. The failure's write times out, though GitHub
    stored it, so the run must write the wait again rather than take the old one as standing.
    """
    waiting = {RABBIT: check_run("coderabbitai", "in_progress"), GITAR: check_run("gitar-bot")}
    refused = [review(GITAR, "APPROVED"), review(RABBIT, "CHANGES_REQUESTED", OLD)]
    scenario = github([review(GITAR, "APPROVED")], checks=waiting)
    scenario["writes"] = "at"
    scenario = once_stored(scenario, 1, reviews=refused)
    scenario = once_stored(scenario, 1, checks_CodeRabbit=checks_answer(check_run("coderabbitai")))
    scenario = once_stored(scenario, 2, checks_CodeRabbit=checks_answer(check_run("coderabbitai", "in_progress")))
    outcome = run_script(scenario, "--status", call_seconds=1)
    if outcome.exit_status == 0 and last_status(outcome)[0] == "pending":
        return 0
    print(
        f"FAIL: after a write timed out, the status ends on the latest decision: {outcome.exit_status}, "
        f"{last_status(outcome)}",
        file=sys.stderr,
    )
    return 1


def self_check() -> None:
    """Runs the script's own cases, and exits with a failure when one fails."""
    failures = decision_failures() + stalled_read_failures() + status_failures() + setting_failures()
    if failures:
        sys.exit(1)
    count = (
        len(CASES)
        + len(AUTHOR_CASES)
        + len(DEPENDABOT_CASES)
        + len(HEAD_CASES)
        + 2 * len(UNREAD_COMMIT_CASES)
        + len(STATUS_CASES)
        + len(WAIT_CASES)
        + len(WRITE_CASES)
        + len(READ_CASES)
        + 2 * len(MALFORMED_ACCOUNT_CASES)
        + 22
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
