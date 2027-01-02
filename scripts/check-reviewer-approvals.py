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
until both have, or until CodeRabbit has and Bugbot has passed in Gitar's place while Gitar is
out of reviews, as below. Main's ruleset can ask for a number of approvals but can't name the
reviewers, so this script, run as the required "Reviewer approvals" check when main's merge queue
tests the pull request, and to set the "Reviewer approvals so far" status on the pull request's
head commit, is the one home for these rules:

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
- While Gitar's review limit holds, Bugbot reviews in its place, so a pull request still gets two
  reviews (Yousef, 2026-12-25). Gitar is out of reviews when its own comment on the pull request,
  last updated this month, holds a line that starts with its note that the author has reached the
  monthly PR review limit, or that says so in a quoted note. Its note that the author is only
  close to the limit never counts, and the limit resets on the first of each month, so a note
  from an earlier month is stale. A note of Gitar's about a limit in other words never counts
  either, since it may mean anything, but the status names it: in December 2026 one with new words
  stopped every merge for four days and nothing said why.
  Bugbot stands in only while Gitar has no review of the head commit and no check run of its own
  going on it, and only on a pull request a person opened, since Bugbot reviews no bot's: one a
  bot opened, such as Dependabot's, keeps waiting for Gitar.
  On a person's pull request that Bugbot's plan doesn't cover, Bugbot never runs, so the status
  says it hasn't reviewed the head commit.
  Bugbot's newest "Cursor Bugbot" check run on the head commit counts as Gitar's approval when
  it finished a review, titled "Bugbot Review" with "completed review" in its summary, and ended
  in success, which Bugbot gives only when the review found nothing and none of its earlier
  comments on the pull request is unresolved. A run that skipped its commit because no file
  changed since Bugbot's last review stands for that review: an earlier run on the same commit,
  as when bugbot run is asked again, or one on the first parents before it, up to SKIP_WALK_LIMIT
  commits back, past each commit that Bugbot ran no check on, such as one pushed together with a
  later commit. The walk stays on the pull request's own commits, so it never reaches a review of
  main or of another pull request: after a rebase it finds none, and the pull request waits. A
  run still going or one that couldn't review there decides as it would on the head commit. Any
  pass, on the head commit or found that way, counts only while Bugbot has posted no review on
  the pull request after it and no review thread Bugbot opened there is unresolved. Bugbot posts
  a review only when it found issues, so a later one means its last review found issues, even on
  a commit a rewrite took off the branch, and an unresolved thread is what Bugbot's own next run
  would fail on. A run that couldn't review, as over Bugbot's own usage limit, never counts. A
  change request Gitar left on an older commit still holds the pull request, as on GitHub's own
  page, until it is dismissed or Gitar reviews again. A check run belongs to its commit, so
  Bugbot's run counts for each pull request with that head commit, and each still needs
  CodeRabbit's own approval. The status calls Bugbot "Bugbot (for Gitar)" and says what its run
  shows. A failed read of what the stand-in needs leaves a decision
  undecided, as a failed commit read does. Bugbot reviews a repository only while it is switched
  on there; engineering-standards' README says when.
- With --queued it decides whether a pull request that waits in main's merge queue stays there.
  "Leave the merge queue" runs it after a review, and after a Bugbot run that didn't pass. The
  queue tested the entry once, or decides it by itself when it does, so this asks only whether
  something ended the approvals it accepted: a withdrawn approval, a change request, or a finished
  Bugbot run or an unresolved Bugbot comment that ends its pass. Bugbot's pass stays counted when
  the month ends, when Gitar starts a review or only comments, and while a newer Bugbot run is
  going, since the review was a real one (2026-12-25). BUGBOT_RUN_COMMIT, when set, is the commit
  of the Bugbot run that started it: a pull request whose commits don't include it stays without
  reading its approvals, since that run can't matter to it, so a failed read of those takes
  nothing out. When its commits can't be read, or may be cut short, the approvals decide, and a
  list GitHub never answers leaves them most of the run's time.
- The run summary says, for each reviewer, whether it approved, and if not, what it did last.
- With --status it sets one commit status, "Reviewer approvals so far", on the head commit, and
  the run itself passes (Yousef, 2026-12-04). Each push, each review and each completed bot
  check run runs it again, and the status changes in place, so the pull request shows one line
  for it. The status is pending
  while either bot is still reviewing the head commit, success once both approved it, and
  failure only when both finished and one didn't approve. A bot has finished when its own check
  run on the head commit, the newest of that name from its app, has completed, or when it has no
  such check run there but has reviewed that commit. CodeRabbit's answer in a thread is no
  review. A failure names each bot that asked for changes on the head commit, and each that
  finished without a verdict on it. Gitar's approval can come some seconds after its check run
  completes, so a failure is set only after RED_WAIT_SECONDS while no bot that finished has given
  the head commit a verdict. A change request on an older commit is named with that commit.
  CodeRabbit completes its check run without reviewing when it is over its hourly limit. It hasn't
  finished then: the status stays pending and says that the review was refused and has to be asked
  for again. It replaces a job that waited up to 30 minutes and was cancelled by each review, which
  the pull request then listed as a failing check.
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
- With --stand-in-trial it reads a pull request as if Gitar were out of reviews and had never
  looked at it, and prints what the status would say with Bugbot in its place. It writes nothing.
  The Reviewer approvals workflow runs it by hand, with the token the real run has, so the
  stand-in can be tried before it is needed.
- Main's check runs the copy of this script on the pull request's base branch, so a pull
  request can't change the rule that holds it.
- A repository's auto-merge script, which its Auto-merge workflow runs from main, can run
  main's copy too, with no argument and REQUIRED_HEAD_SHA set to the head commit it read. It
  passes only when that commit is the head this run reads and both reviewers approved it, so its
  verdict and that commit are the same read. It exits with 3 when an approval is missing or the
  head moved, and with 1 when it couldn't decide, as after a failed call or an answer from GitHub
  it can't read, so auto-merge is turned off only on a verdict. An undecided run still says why
  in its summary and in an error line. Bugbot's pass in Gitar's place posts no review, so it
  starts no Auto-merge run: one that lands after CodeRabbit's approval leaves auto-merge off until
  the next push, label or review, and engineering-standards' README says how to start it then.

It reads the pull request, its reviews and the check runs on its head commit through the API, and
while Bugbot may stand in for Gitar, the pull request's comments and the head's first parents too.
It runs no code from them. With --status it also writes the one commit status.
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
       check-reviewer-approvals.py --queued      decides whether a pull request stays in the
                                                 merge queue; also reads BUGBOT_RUN_COMMIT when set
       check-reviewer-approvals.py --stand-in-trial  prints the status as it would be were Gitar
                                                     out of reviews, and writes nothing
       check-reviewer-approvals.py --self-check  runs its own cases and exits

REVIEWER_APPROVALS_DECISION_SECONDS, REVIEWER_APPROVALS_CALL_SECONDS,
REVIEWER_APPROVALS_POLL_SECONDS, REVIEWER_APPROVALS_RED_WAIT_SECONDS,
REVIEWER_APPROVALS_SETTLE_SECONDS and REVIEWER_APPROVALS_STATUS_SECONDS, when set, replace
DECISION_LIMIT_SECONDS, CALL_TIMEOUT_SECONDS, POLL_SECONDS, RED_WAIT_SECONDS,
SETTLE_LIMIT_SECONDS and STATUS_LIMIT_SECONDS with shorter times. The self-check sets them, so its
cases run the script itself without the real waits. "Leave the merge queue" sets the first, so
its tries end within minutes.
"""

import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.parse
from collections.abc import Mapping, Sequence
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
# The longest the --queued commit list may take, a quarter of that time, so a list GitHub never
# answers still leaves the approvals most of it.
QUEUED_COMMITS_SECONDS = DECISION_LIMIT_SECONDS / 4
# The time all the GitHub CLI calls of one --status run share. Its job stops after 5 minutes, so
# this, with one POLL_SECONDS wait after it, ends before it. It is longer than SETTLE_LIMIT_SECONDS,
# so a run that stops looking on time never reaches it.
STATUS_LIMIT_SECONDS = seconds_setting("REVIEWER_APPROVALS_STATUS_SECONDS", 4 * 60)
# The account GitHub commits as when it signs a commit itself, as it does each of Dependabot's. A
# commit someone rewrote on their own machine, by an amend, a rebase or a cherry-pick, keeps its
# author but names them as committer, so it is never taken for the bot's own.
GITHUB_COMMITTER = "web-flow"
CODERABBIT_LOGIN = "coderabbitai[bot]"
# Each required reviewer's own check run: the app that posts it and its name. It completes once
# the bot has finished reviewing the commit it is on.
REVIEW_CHECKS = {
    CODERABBIT_LOGIN: ("coderabbitai", "CodeRabbit"),
    "gitar-bot[bot]": ("gitar-bot", "Gitar"),
}
# The title each reviewer's check run has when the bot refused to review the commit because it was
# over its review limit. The run still completes, so only its title tells it from a review.
REFUSED_TITLES = {CODERABBIT_LOGIN: "Review rate limited"}
# The reviewer Bugbot reviews in place of while that reviewer's review limit holds, and the name
# the status gives Bugbot then.
STOOD_IN_FOR = "gitar-bot[bot]"
STAND_IN_NAME = "Bugbot (for Gitar)"
# Gitar's note that its review limit holds, a line in its own comment on the pull request. At the
# limit the line starts "Monthly PR review limit reached for this author" (seen 2026-12-27).
# Before it, the comment quotes "> This author is close to the monthly PR review limit", which
# never counts, so a quoted line that says the limit is reached counts too. The words are matched
# in lowercase.
GITAR_LIMIT_REACHED = "monthly pr review limit reached for this author"
GITAR_LIMIT_LINE = "> this author "
GITAR_LIMIT_WORDS = "review limit"
GITAR_CLOSE_WORDS = "close to"
# What a line of Gitar's that speaks of a limit has beside one of the words for it: each of its
# notes so far offers its sales address or names the author, and no review of code did. A line
# like that which is none of the notes known here is one whose meaning a person has to add. The
# note about a faster model is known, since Gitar's reviews go on under it.
LIMIT_WORDS = ("limit", "quota", "allowance")
LIMIT_NOTE_SIGNS = ("contact sales", "this author", "resets on")
GITAR_FAST_WORDS = "on a faster model"
# Bugbot's own check run: the app that posts it and its name. A run that finished a review has the
# title and the words below in its summary; one that couldn't run is titled "Error". Its
# conclusion is success only when the review found nothing and no comment of an earlier Bugbot
# run on the pull request is unresolved. The words are matched in lowercase.
BUGBOT_CHECK = ("cursor", "Cursor Bugbot")
# Bugbot's account. It posts a review on the pull request only when its review found issues.
BUGBOT_LOGIN = "cursor[bot]"
# The query for the pull request's review threads, a page at a time: whether each is resolved, and
# the account that opened it. gh fills in $endCursor as it pages.
THREADS_QUERY = (
    "query($owner: String!, $name: String!, $number: Int!, $endCursor: String) {"
    " repository(owner: $owner, name: $name) { pullRequest(number: $number) {"
    " reviewThreads(first: 100, after: $endCursor) { pageInfo { hasNextPage endCursor }"
    " nodes { isResolved comments(first: 1) { nodes { author { __typename login } } } } } } } }"
)
BUGBOT_REVIEW_TITLE = "Bugbot Review"
BUGBOT_FINISHED = "completed review"
# The words of a Bugbot run that skipped its commit because no file changed since its last review,
# and how many commits back the stand-in looks along the first parents for that review.
BUGBOT_UNCHANGED = "no file changed since the last review"
SKIP_WALK_LIMIT = 5
# What Bugbot's check runs show while it stands in for Gitar, and GITAR_HELD for Gitar being out of
# reviews with its change request on an older commit still holding the pull request.
BUGBOT_PASSED = "passed"
BUGBOT_FOUND = "found issues"
BUGBOT_REVIEWING = "reviewing"
BUGBOT_NOT_STARTED = "not started"
BUGBOT_NOT_RUN = "couldn't run"
BUGBOT_SKIPPED = "skipped"
GITAR_HELD = "held"
# Gitar's comment holds a note about a limit that this script doesn't know, so Bugbot isn't asked,
# and what the status adds to say so.
GITAR_NOTE_UNKNOWN = "unknown note"
# Short enough for the longest status it goes on.
UNKNOWN_NOTE_HINT = " Gitar names an unknown limit."
# The summary's line for each of them. {head} is the head commit, {held} the commit Gitar's change
# request is on.
STAND_IN_LINES = {
    BUGBOT_PASSED: "passed the head commit {head}, since Gitar is out of reviews",
    BUGBOT_FOUND: "didn't pass the head commit {head}: fix what it found and resolve its comments",
    BUGBOT_REVIEWING: "is still reviewing the head commit {head}",
    BUGBOT_NOT_STARTED: "hasn't reviewed the head commit {head}: switch it on here or comment bugbot run",
    BUGBOT_NOT_RUN: "couldn't review the head commit {head} (its limit?): comment bugbot run later",
    GITAR_HELD: "can't stand in while Gitar's change request on {held} holds the pull request",
    GITAR_NOTE_UNKNOWN: (
        "isn't asked: Gitar's comment names a limit in words this check doesn't know. If Gitar is out of reviews,"
        " add them to check-reviewer-approvals.py in engineering-standards"
    ),
}
# What the status adds while a reviewer hasn't finished or gave no verdict, by what stand_in finds.
STATUS_HINTS = {
    BUGBOT_NOT_STARTED: " If Bugbot hasn't started, switch it on or comment bugbot run.",
    GITAR_NOTE_UNKNOWN: UNKNOWN_NOTE_HINT,
}
# What the status says of a bot whose check run completed though it neither approved nor asked for
# changes. scripts/check-review-flow.py in engineering-standards looks for these words.
NO_VERDICT_WORDS = "without a verdict"
# What the status says of a bot that refused a review for its limit. The same script reads them.
REFUSED_WORDS = "is over its review limit"
# The commit status --status sets, and the longest description GitHub takes for one.
STATUS_CONTEXT = "Reviewer approvals so far"
DESCRIPTION_LIMIT = 140
# How long --status keeps looking while a bot that has reviewed the head commit still has its own
# check run going, and how often it looks.
SETTLE_LIMIT_SECONDS = seconds_setting("REVIEWER_APPROVALS_SETTLE_SECONDS", 2 * 60)
POLL_SECONDS = seconds_setting("REVIEWER_APPROVALS_POLL_SECONDS", 15)
# How long --status waits before it says that a bot finished without a verdict. Gitar's approval
# was seen to come 20 seconds after its check run completed.
RED_WAIT_SECONDS = seconds_setting("REVIEWER_APPROVALS_RED_WAIT_SECONDS", 30)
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
    left, but the commit list of --queued gets QUEUED_COMMITS_SECONDS at most. --status also stops
    each call after CALL_TIMEOUT_SECONDS, so a stalled one is tried again while time is left.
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


def latest_deciding(reviews: list[dict[str, Any]], login: str) -> dict[str, Any] | None:
    """The bot's latest review that approves, requests changes or was dismissed, or None.

    reviews is GitHub's list, oldest first. Only a review from a Bot account with that login counts.
    """
    deciding = [
        review
        for review in reviews
        if (review.get("user") or {}).get("login") == login
        and (review.get("user") or {}).get("type") == "Bot"
        and review.get("state") in DECIDING_STATES
    ]
    return deciding[-1] if deciding else None


def standing(reviews: list[dict[str, Any]], login: str, head_commit: str) -> tuple[bool, str]:
    """(approved, reason) for one reviewer. reviews is GitHub's list, oldest first."""
    latest = latest_deciding(reviews, login)
    if latest is None:
        return False, "hasn't approved or requested changes yet"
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


def newest_check(repository: str, commit: str, app: str, check_name: str) -> dict[str, Any] | None:
    """The newest check run named check_name on the commit from app, or None when there is none.

    A run that another app posted under the same name doesn't count.
    """
    name = urllib.parse.quote(check_name)
    path = f"repos/{repository}/commits/{commit}/check-runs?check_name={name}&filter=latest&per_page=100"
    runs = [check for check in github_object(path).get("check_runs", []) if (check.get("app") or {}).get("slug") == app]
    return max(runs, key=lambda check: check.get("id", 0), default=None)


def latest_review_checks(repository: str, commit: str) -> dict[str, dict[str, Any] | None]:
    """For each required reviewer, its newest check run on the commit, from its own app, or None."""
    return {login: newest_check(repository, commit, app, name) for login, (app, name) in REVIEW_CHECKS.items()}


def bugbot_outcome(check: dict[str, Any] | None) -> str:
    """What one Bugbot check run shows, as one of the BUGBOT_ values.

    check is Bugbot's newest check run on a commit, or None when it has none there.
    """
    if check is None:
        return BUGBOT_NOT_STARTED
    if check.get("status") != "completed":
        return BUGBOT_REVIEWING
    output = check.get("output") or {}
    summary = str(output.get("summary") or "").lower()
    if output.get("title") != BUGBOT_REVIEW_TITLE:
        return BUGBOT_NOT_RUN
    if BUGBOT_UNCHANGED in summary:
        return BUGBOT_SKIPPED
    if BUGBOT_FINISHED not in summary:
        return BUGBOT_NOT_RUN
    return BUGBOT_PASSED if check.get("conclusion") == "success" else BUGBOT_FOUND


def first_parent(repository: str, commit: str) -> str:
    """The commit's first parent, or an empty string for a commit with none."""
    parents = github_object(f"repos/{repository}/commits/{commit}")["parents"]
    parent = parents[0]["sha"] if parents else ""
    if not isinstance(parent, str):
        raise TypeError(f"GitHub named a parent of {commit[:7]} that isn't a commit.")
    return parent


def bugbot_runs(repository: str, commit: str, *, finished_only: bool = False) -> list[dict[str, Any]]:
    """Every Bugbot check run on the commit, newest first, or only those that finished.

    A run another app posted under Bugbot's name is left out.

    Raises:
        ValueError: when the commit has more runs of that name than one page holds, which no
            commit has had, so the decision is left undecided rather than made on some of them.
    """
    app, name = BUGBOT_CHECK
    path = (
        f"repos/{repository}/commits/{commit}/check-runs?check_name={urllib.parse.quote(name)}&filter=all&per_page=100"
    )
    answer = github_object(path)
    runs = answer.get("check_runs", [])
    if answer.get("total_count", len(runs)) > len(runs):
        raise ValueError(f"{commit[:7]} has more {name} runs than one page holds.")
    own = [run for run in runs if (run.get("app") or {}).get("slug") == app]
    if finished_only:
        own = [run for run in own if run.get("status") == "completed"]
    return sorted(own, key=run_id, reverse=True)


def run_id(check: dict[str, Any]) -> int:
    """A check run's id, which grows with each new run."""
    return int(check.get("id", 0))


def deciding_run(runs: list[dict[str, Any]]) -> dict[str, Any] | None:
    """Of Bugbot's runs on one commit, newest first, the newest that didn't skip it, or None.

    A skip stands for Bugbot's last review, so the newest run before it that didn't skip decides
    instead. None means the commit has no run, or that its every run skipped.
    """
    return next((run for run in runs if bugbot_outcome(run) != BUGBOT_SKIPPED), None)


def issue_comments(repository: str, number: str) -> list[dict[str, Any]]:
    """Every comment in the pull request's conversation, oldest first."""
    return accounts_checked(github_list(f"repos/{repository}/issues/{number}/comments?per_page=100"), "user")


def limit_reached(line: str) -> bool:
    """Whether a lowercase line is Gitar's note that the author has reached its review limit."""
    quoted = line.startswith(GITAR_LIMIT_LINE) and GITAR_LIMIT_WORDS in line and GITAR_CLOSE_WORDS not in line
    return line.startswith(GITAR_LIMIT_REACHED) or quoted


def limit_note(body: object) -> bool:
    """Whether a comment's text holds Gitar's note that the author has reached its review limit."""
    return any(limit_reached(line) for line in str(body or "").lower().splitlines())


def unknown_limit_note(body: object) -> str:
    """The first line of Gitar's comment about a limit in words this script doesn't know, or "".

    engineering-standards' scripts/check-review-flow.py reads it too, to tell a person the same day.
    """
    for line in str(body or "").splitlines():
        lowered = line.lower()
        speaks = any(word in lowered for word in LIMIT_WORDS) and any(sign in lowered for sign in LIMIT_NOTE_SIGNS)
        close = lowered.startswith(GITAR_LIMIT_LINE) and GITAR_LIMIT_WORDS in lowered
        known = limit_reached(lowered) or close or GITAR_FAST_WORDS in lowered
        if speaks and not known:
            return line.strip()
    return ""


def gitar_notes(comments: list[dict[str, Any]], month: str) -> list[object]:
    """The text of Gitar's own comments last updated in month (2026-12).

    comments is the pull request's conversation as GitHub lists it. Gitar's limit resets on the
    first of each month, so a note last updated in an earlier month is stale.
    """
    return [
        comment.get("body")
        for comment in comments
        if (comment.get("user") or {}).get("login") == STOOD_IN_FOR
        and (comment.get("user") or {}).get("type") == "Bot"
        and str(comment.get("updated_at") or "").startswith(month)
    ]


class PullRequest(NamedTuple):
    """The pull request a decision is for: its repository, number, head commit and author.

    queued is whether the merge queue holds it, so the decision is only whether something ended the
    approvals the queue accepted. trial is whether it is read as if Gitar were out of reviews.
    """

    repository: str
    number: str
    head: str
    author: dict[str, Any] | None
    queued: bool = False
    trial: bool = False


def opened_by_person(author: dict[str, Any] | None) -> bool:
    """Whether a person's account opened the pull request, since Bugbot reviews no bot's."""
    return (author or {}).get("type") == "User"


def last_review(pull: PullRequest, runs: list[dict[str, Any]]) -> dict[str, Any] | None:
    """The Bugbot run that a skip of the head commit stands for, or None for none within reach.

    runs are Bugbot's runs on the head commit, newest first. The run is the newest that didn't
    skip, on the head commit or on the first parents before it, up to SKIP_WALK_LIMIT commits
    back, past each commit whose every run skipped and each commit Bugbot ran no check on. The
    walk stays on the pull request's own commits, so it never reaches a review of main or of
    another pull request, as after a rebase.

    Raises:
        ValueError: when the pull request has as many commits as GitHub lists, since the list may
            then be cut short.
    """
    found = deciding_run(runs)
    if found is not None:
        return found
    commits = pull_request_commits(pull.repository, pull.number)
    if len(commits) >= COMMIT_LIST_LIMIT:
        raise ValueError(f"#{pull.number} has more commits than GitHub lists.")
    own = {commit.get("sha") for commit in commits}
    commit = pull.head
    for _ in range(SKIP_WALK_LIMIT):
        commit = first_parent(pull.repository, commit)
        if commit not in own:
            return None
        found = deciding_run(bugbot_runs(pull.repository, commit, finished_only=pull.queued))
        if found is not None:
            return found
    return None


def reviewed_after(reviews: list[dict[str, Any]], run: dict[str, Any]) -> bool:
    """Whether Bugbot posted a review on the pull request after the run finished.

    Bugbot posts one only when a review found issues, so a later one means its last review found
    issues, even on a commit that is no longer on the branch.
    """
    finished = str(run.get("completed_at") or "")
    return any(
        (review.get("user") or {}).get("login") == BUGBOT_LOGIN and str(review.get("submitted_at") or "") > finished
        for review in reviews
    )


def review_threads(pull: PullRequest) -> list[dict[str, Any]]:
    """Every review thread of the pull request, as GitHub's GraphQL API lists them."""
    owner, name = pull.repository.split("/", 1)
    arguments = [GITHUB_CLI, "api", "graphql", "--paginate", "--slurp", "-f", f"query={THREADS_QUERY}"]
    arguments += ["-f", f"owner={owner}", "-f", f"name={name}", "-F", f"number={pull.number}"]
    # The arguments are this script's own: a fixed query, the repository GitHub named and the
    # pull request's number.
    output = subprocess.run(arguments, check=True, capture_output=True, text=True, timeout=CALL_LIMIT.seconds())
    pages = json.loads(output.stdout)
    if not isinstance(pages, list):
        raise TypeError("GitHub answered the review threads with something other than a list of pages.")
    connections = [page["data"]["repository"]["pullRequest"]["reviewThreads"] for page in pages]
    return [thread for connection in connections for thread in connection["nodes"] if isinstance(thread, dict)]


def bugbot_thread_open(pull: PullRequest) -> bool:
    """Whether a review thread Bugbot opened on the pull request is unresolved.

    Bugbot's own run ends in success only while none is, so one unresolved since Bugbot's last run
    holds the pull request as that next run would. GraphQL names a bot by its login without the
    "[bot]" the REST API adds, so either form counts.
    """
    login = BUGBOT_LOGIN.removesuffix("[bot]")
    for thread in review_threads(pull):
        comments = (thread.get("comments") or {}).get("nodes") or [{}]
        author = (comments[0] or {}).get("author") or {}
        opener = str(author.get("login") or "").removesuffix("[bot]")
        if not thread.get("isResolved") and author.get("__typename") == "Bot" and opener == login:
            return True
    return False


def bugbot_verdict(pull: PullRequest, reviews: list[dict[str, Any]]) -> str:
    """What Bugbot's review of the head commit shows, as one of the BUGBOT_ values but skipped.

    The newest run on the head commit decides, unless it skipped the commit because no file
    changed since Bugbot's last review: then the run last_review finds decides for it, and no
    review within reach counts as a run that couldn't review. A pass counts only while Bugbot has
    posted no review on the pull request after it and no thread Bugbot opened is unresolved, as
    Bugbot's own success asks; otherwise it counts as findings. For a queued pull request a run
    still going has ended nothing, so the newest finished run decides, and BUGBOT_REVIEWING means
    that none has finished.
    """
    runs = bugbot_runs(pull.repository, pull.head)
    if not runs:
        return BUGBOT_NOT_STARTED
    if pull.queued:
        runs = [run for run in runs if run.get("status") == "completed"]
        if not runs:
            return BUGBOT_REVIEWING
    run = runs[0] if bugbot_outcome(runs[0]) != BUGBOT_SKIPPED else last_review(pull, runs)
    if run is None:
        return BUGBOT_NOT_RUN
    outcome = bugbot_outcome(run)
    if outcome == BUGBOT_PASSED and (reviewed_after(reviews, run) or bugbot_thread_open(pull)):
        return BUGBOT_FOUND
    return outcome


def stand_in(pull: PullRequest, reviews: list[dict[str, Any]], gitar_check: dict[str, Any] | None) -> str:
    """How Bugbot stands in for Gitar on the head commit: a BUGBOT_ or GITAR_ value, or "".

    gitar_check is Gitar's newest check run on the head commit, or None. Bugbot never stands in on
    a pull request a bot opened, though an unknown note of Gitar's is named there too. Gitar's
    comments are read only once Gitar has no review of the head commit and no check run going on
    it, and Bugbot's runs only once Gitar's note says it is
    out of reviews. For a queued pull request neither is asked, since a pass the queue accepted
    stands when the month ends or Gitar starts a review. Gitar's comments on its head end nothing
    either; only its verdict there does.
    """
    reviewing = gitar_check is not None and gitar_check.get("status") != "completed"
    decided = held_commit(reviews) == pull.head
    reviewed = decided if pull.queued else STOOD_IN_FOR in reviewed_logins(reviews, pull.head)
    if reviewing or reviewed:
        return ""
    if not pull.queued and not pull.trial:
        month = time.strftime("%Y-%m", time.gmtime())
        notes = gitar_notes(issue_comments(pull.repository, pull.number), month)
        if not any(limit_note(note) for note in notes):
            return GITAR_NOTE_UNKNOWN if any(unknown_limit_note(note) for note in notes) else ""
    if not opened_by_person(pull.author):
        return ""
    if (latest_deciding(reviews, STOOD_IN_FOR) or {}).get("state") == "CHANGES_REQUESTED":
        return GITAR_HELD
    return bugbot_verdict(pull, reviews)


def held_commit(reviews: list[dict[str, Any]]) -> str:
    """The commit of Gitar's latest deciding review, or an empty string for none."""
    return str((latest_deciding(reviews, STOOD_IN_FOR) or {}).get("commit_id") or "")


def stand_in_line(outcome: str, head: str, reviews: list[dict[str, Any]]) -> str:
    """The summary's line for what Bugbot shows while it stands in for Gitar."""
    return f"- {STAND_IN_NAME}: {STAND_IN_LINES[outcome].format(head=head[:7], held=held_commit(reviews)[:7])}."


def reviewer_names(reviewers: dict[str, str], outcome: str) -> list[str]:
    """The reviewers' names, with Bugbot's in Gitar's place while Bugbot stands in for Gitar."""
    standing_in = outcome not in {"", GITAR_HELD, GITAR_NOTE_UNKNOWN}
    return [STAND_IN_NAME if standing_in and login == STOOD_IN_FOR else name for login, name in reviewers.items()]


class Decision(NamedTuple):
    """What one read of the pull request says its status should be."""

    head: str
    draft: bool
    state: str
    description: str
    lines: list[str]
    settling: bool
    known: bool
    # Whether a bot finished without ever giving the head commit a verdict, which may still come.
    unsaid: bool


def missing_approvals(
    reviews: list[dict[str, Any]], head: str, reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> list[str]:
    """The names of the reviewers in reviewers that haven't approved the head commit."""
    return [name for login, name in reviewers.items() if not standing(reviews, login, head)[0]]


def change_requests(reviews: list[dict[str, Any]], reviewers: dict[str, str] = REQUIRED_REVIEWERS) -> dict[str, str]:
    """The commit of each standing change request, by the name its reviewer has in reviewers."""
    standing_requests = {}
    for login, name in reviewers.items():
        latest = latest_deciding(reviews, login) or {}
        if latest.get("state") == "CHANGES_REQUESTED":
            standing_requests[name] = str(latest.get("commit_id") or "")
    return standing_requests


class Progress(NamedTuple):
    """Where the reviews of the head commit stand, by the reviewers' names.

    missing names the reviewers that haven't approved it, reviewing those still reviewing it,
    refused those that refused to review it for their review limit, and requests the commit each
    standing change request is on.
    """

    missing: list[str]
    reviewing: list[str]
    refused: list[str]
    requests: dict[str, str]


def finished_reviewers(progress: Progress, outcome: str) -> list[str]:
    """The names of the reviewers that hold the head commit back though they aren't owed a review.

    Gitar isn't one while it is out of reviews with a change request on an older commit.
    """
    gitar = REQUIRED_REVIEWERS[STOOD_IN_FOR]
    return [
        name for name in progress.missing if name not in progress.refused and (outcome != GITAR_HELD or name != gitar)
    ]


def failure_words(finished: list[str], requests: dict[str, str], head: str) -> str:
    """What each bot that finished without approving the head commit did instead."""
    asked = [name for name in finished if requests.get(name) == head]
    older = [name for name in finished if requests.get(name, head) != head]
    silent = [name for name in finished if name not in requests]
    said = [f"{' and '.join(asked)} asked for changes on {head[:7]}."] if asked else []
    said += [f"{name}'s change request on {requests[name][:7]} still stands." for name in older]
    if silent:
        said.append(f"{' and '.join(silent)} finished reviewing {head[:7]} {NO_VERDICT_WORDS}.")
    return " ".join(said)


def commit_status(
    progress: Progress,
    head: str,
    reviewers: dict[str, str] = REQUIRED_REVIEWERS,
    outcome: str = "",
    held: str = "",
) -> tuple[str, str]:
    """(state, description) of the status for the head commit.

    reviewers names every reviewer the pull request needs. A refusal is named only once nobody is
    reviewing and everyone else approved, since until then there is something else to wait for or
    to fix first. outcome is what stand_in found, with progress as stand_in_progress leaves it, and
    held the commit of Gitar's change request that holds the pull request while Gitar is out.
    """
    missing, reviewing, refused, requests = progress
    if not missing:
        return "success", f"{' and '.join(reviewer_names(reviewers, outcome))} approved {head[:7]}."
    hint = STATUS_HINTS.get(outcome, "")
    if reviewing:
        return "pending", f"Waiting for {' and '.join(reviewing)} to finish reviewing {head[:7]}.{hint}"
    if finished := finished_reviewers(progress, outcome):
        return "failure", f"{failure_words(finished, requests, head)}{hint}"
    if outcome == GITAR_HELD:
        return "pending", (
            f"Gitar is out of reviews, and its change request on {held[:7]} holds {head[:7]} until it is "
            "dismissed or Gitar reviews again."
        )
    return "pending", refusal(refused, head)


def refusal(refused: list[str], head: str) -> str:
    """The status's description when every reviewer missing refused to review the head commit."""
    if refused == [STAND_IN_NAME]:
        return f"{STAND_IN_NAME} couldn't review {head[:7]} (its limit?), so comment bugbot run later."
    if len(refused) > 1:
        return f"{' and '.join(refused)} couldn't review {head[:7]}, so ask each to review it again."
    return f"{refused[0]} {REFUSED_WORDS}, so ask it to review {head[:7]} again."


def stand_in_progress(outcome: str, progress: Progress, head: str) -> Progress:
    """The progress commit_status reads, with Bugbot in Gitar's place while it stands in.

    Gitar out of reviews isn't reviewing, whatever its check runs show. Bugbot's place is missing
    unless it passed the head commit, and reviewing while its run is going or yet to start.
    """
    if outcome in {"", GITAR_NOTE_UNKNOWN}:
        return progress
    gitar = REQUIRED_REVIEWERS[STOOD_IN_FOR]
    missing, reviewing, refused, requests = progress
    reviewing = [name for name in reviewing if name != gitar]
    if outcome == GITAR_HELD:
        return progress._replace(reviewing=reviewing)
    others = [name for name in missing if name != gitar]
    missing = others if outcome == BUGBOT_PASSED else [*others, STAND_IN_NAME]
    if outcome in {BUGBOT_REVIEWING, BUGBOT_NOT_STARTED}:
        reviewing = [*reviewing, STAND_IN_NAME]
    if outcome == BUGBOT_NOT_RUN:
        refused = [*refused, STAND_IN_NAME]
    if outcome == BUGBOT_FOUND:
        requests = {**requests, STAND_IN_NAME: head}
    return Progress(missing, reviewing, refused, requests)


def is_reply(submitted: dict[str, Any]) -> bool:
    """Whether the review is only CodeRabbit's answer in a thread.

    GitHub stores such an answer as a comment-only review of the head commit, with no text of its
    own. A review by CodeRabbit that comments always has text, while Gitar's may have none.
    """
    login = (submitted.get("user") or {}).get("login")
    return login == CODERABBIT_LOGIN and submitted.get("state") == "COMMENTED" and not submitted.get("body")


def reviewed_logins(reviews: list[dict[str, Any]], commit: str) -> frozenset[str]:
    """The logins that posted a review of the commit. An answer in a thread is none."""
    return frozenset(
        (submitted.get("user") or {}).get("login", "")
        for submitted in reviews
        if submitted.get("commit_id") == commit and not is_reply(submitted)
    )


def still_settling(
    reviewing: list[str], reviewed: frozenset[str], reviewers: dict[str, str] = REQUIRED_REVIEWERS
) -> bool:
    """Whether a bot that has reviewed the head commit still has its own check run going.

    Its review has already started this run, so this run looks again shortly rather than leave
    the status pending until the check run's own run sets it.
    """
    return any(name in reviewing for login, name in reviewers.items() if login in reviewed)


def read_decision(repository: str, number: str, *, trial: bool = False) -> Decision:
    """Reads the pull request, its reviews and the bots' check runs once, and decides the status.

    A trial reads them as if Gitar were out of reviews and had never looked at the pull request.
    """
    # The reviews are read before the head, so they are never older than the head they meet.
    reviews = pull_request_reviews(repository, number)
    pull_request = github_object(f"repos/{repository}/pulls/{number}")
    head = pull_request["head"]["sha"]
    author = account(pull_request, "user")
    reviewers, known = reviewers_for(repository, number, author, head, reviews)
    reviewers, reviews = recheck_exemption(repository, number, author, reviewers, reviews)
    if trial:
        reviews = [review for review in reviews if (review.get("user") or {}).get("login") != STOOD_IN_FOR]
    lines = verdict(reviews, head, reviewers)[1]
    missing = missing_approvals(reviews, head, reviewers)
    reviewed = reviewed_logins(reviews, head)
    checks = latest_review_checks(repository, head) if missing else {}
    if trial:
        checks[STOOD_IN_FOR] = None
    reviewing = still_reviewing(checks, reviewed, reviewers) if missing else []
    refused = refused_reviews(checks, reviewed, reviewers)
    settling = still_settling(reviewing, reviewed, reviewers)
    outcome = ""
    if REQUIRED_REVIEWERS[STOOD_IN_FOR] in missing:
        pull = PullRequest(repository, number, head, author, trial=trial)
        outcome = stand_in(pull, reviews, checks.get(STOOD_IN_FOR))
    if outcome:
        lines = [*lines, stand_in_line(outcome, head, reviews)]
    requests = change_requests(reviews, reviewers)
    progress = stand_in_progress(outcome, Progress(missing, reviewing, refused, requests), head)
    state, description = commit_status(progress, head, reviewers, outcome, held_commit(reviews))
    finished = set(finished_reviewers(progress, outcome))
    silent = {
        name for login, name in reviewers.items() if (latest_deciding(reviews, login) or {}).get("commit_id") != head
    }
    # One bot's verdict on the head makes the failure certain, whatever a silent one still says. The
    # stand-in is never silent here: its findings are its verdict.
    unsaid = state == "failure" and bool(finished) and finished <= silent
    return Decision(head, bool(pull_request.get("draft")), state, description, lines, settling, known, unsaid)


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


def outside_pull_request(repository: str, number: str, commit: str) -> bool:
    """Whether the pull request surely doesn't hold the commit.

    Commits that can't be read, or as many as GitHub lists, prove nothing, so the answer is no.
    """
    try:
        commits = pull_request_commits(repository, number)
    except GITHUB_FAILURES as failure:
        print(f"The commits of #{number} could not be read: {failure_detail(failure)}", file=sys.stderr)
        return False
    return len(commits) < COMMIT_LIST_LIMIT and commit not in {found.get("sha") for found in commits}


def run(*, queued: bool = False) -> None:
    """Checks the reviews of the pull request the environment names, and exits with the verdict.

    queued asks only whether something ended the approvals the merge queue accepted.
    """
    number = pull_request_number()
    repository = os.environ["GITHUB_REPOSITORY"]
    CALL_LIMIT.start(DECISION_LIMIT_SECONDS, each=None)
    run_commit = os.environ.get("BUGBOT_RUN_COMMIT", "") if queued else ""
    if run_commit:
        CALL_LIMIT.each = QUEUED_COMMITS_SECONDS
        if outside_pull_request(repository, number, run_commit):
            print(f"Bugbot's run on {run_commit[:7]} can't matter to #{number}, which doesn't hold that commit.")
            return
        CALL_LIMIT.each = None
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
    # reading the commits. A pass, Bugbot's in Gitar's place too, is decided again once the
    # commits say which reviewers the head needs.
    least = exempt_reviewers(author, reviews)
    pull = PullRequest(repository, number, current_head, author, queued)
    decision = decision_with_stand_in(pull, reviews, least)
    reviewers, known = least, True
    if decision[0]:
        reviewers, known = reviewers_for(repository, number, author, current_head, reviews)
        try:
            reviewers, fresh = recheck_exemption(repository, number, author, reviewers, reviews)
        except GITHUB_FAILURES as failure:
            undecided(number, f"The reviews of #{number} could not be read again: {failure_detail(failure)}")
        if reviewers != least or fresh is not reviews:
            reviews = fresh
            decision = decision_with_stand_in(pull, reviews, reviewers)
    passed, lines, outcome = decision
    names = " and ".join(reviewer_names(reviewers, outcome))
    approved = "kept their approval of" if queued else "approved"
    heading = f"{names} {approved} the head commit." if passed else f"Waiting for {names} to approve the head commit."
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


def decision_with_stand_in(
    pull: PullRequest, reviews: list[dict[str, Any]], reviewers: dict[str, str]
) -> tuple[bool, list[str], str]:
    """(passed, lines, outcome): the verdict, with Bugbot in Gitar's place while it stands in.

    Bugbot is looked at only when Gitar is the one reviewer missing, since only then can its review
    change the verdict. A read that fails leaves the run undecided. A queued pull request passes
    while Bugbot's first run on its head is going too, since nothing has ended an approval yet.
    """
    passed, lines = verdict(reviews, pull.head, reviewers)
    if passed or missing_approvals(reviews, pull.head, reviewers) != [REQUIRED_REVIEWERS[STOOD_IN_FOR]]:
        return passed, lines, ""
    app, name = REVIEW_CHECKS[STOOD_IN_FOR]
    try:
        gitar_check = None if pull.queued else newest_check(pull.repository, pull.head, app, name)
        outcome = stand_in(pull, reviews, gitar_check)
    except GITHUB_FAILURES as failure:
        undecided(
            pull.number,
            f"Whether Bugbot stands in for Gitar on #{pull.number} could not be read: {failure_detail(failure)}",
        )
    if not outcome:
        return False, lines, ""
    standing_outcomes = {BUGBOT_PASSED, BUGBOT_REVIEWING} if pull.queued else {BUGBOT_PASSED}
    return outcome in standing_outcomes, [*lines, stand_in_line(outcome, pull.head, reviews)], outcome


def run_trial() -> None:
    """Prints what the status of the pull request would say were Gitar out of reviews.

    It always reads the review threads, which a real run reads only once Bugbot passed, since a
    token that can't read them would hold every pull request the day Bugbot first stands in.
    """
    number = pull_request_number()
    repository = os.environ["GITHUB_REPOSITORY"]
    CALL_LIMIT.start(DECISION_LIMIT_SECONDS, each=None)
    try:
        author = head_and_author(repository, number)[1]
        if not opened_by_person(author):
            print(f"Bugbot never stands in on a pull request a bot opened, as #{number}.")
            return
        decision = read_decision(repository, number, trial=True)
        pull = PullRequest(repository, number, decision.head, author, trial=True)
        threads = len(review_threads(pull))
        unresolved = "one" if bugbot_thread_open(pull) else "none"
    except GITHUB_FAILURES as failure:
        undecided(number, f"What the stand-in needs could not be read: {failure_detail(failure)}")
    report = "\n".join(
        [
            f"### Were Gitar out of reviews: #{number}",
            "",
            f"{decision.state}: {decision.description}",
            "",
            *decision.lines,
            f"- {threads} review thread{'' if threads == 1 else 's'}, {unresolved} of Bugbot's unresolved.",
        ]
    )
    print(report)
    write_summary(report)


def undecided(number: str, reason: str) -> NoReturn:
    """Ends a run that couldn't decide with exit 1, saying why in the summary and an error line."""
    message = f"{reason} This run decides nothing and fails; a later run reads GitHub again."
    write_summary("\n".join([f"### Reviewer approvals: #{number}", "", message]))
    print(f"::error::{message}", file=sys.stderr)
    sys.exit(1)


def pause(seconds: float) -> None:
    """Waits between reads."""
    time.sleep(seconds)


class RedWait:
    """Holds back a failure that a late approval of a bot that finished may still end.

    One run waits RED_WAIT_SECONDS once, from the first such failure it reads.
    """

    def __init__(self) -> None:
        self.ends: float | None = None

    def holds(self, decision: Decision) -> bool:
        """Whether the decision's failure must wait and be read again."""
        if not decision.unsaid:
            return False
        if self.ends is None:
            self.ends = time.monotonic() + RED_WAIT_SECONDS
        return time.monotonic() < self.ends


def no_status_reason(decision: Decision, number: str, event_head: str) -> str:
    """Why this run sets no status on the pull request, or an empty string when it sets one."""
    if decision.draft:
        return f"#{number} is a draft, which neither bot reviews, so it gets no status."
    if event_head and decision.head != event_head:
        return f"A push replaced {event_head[:7]}, the head commit this run was for; the run for the new head decides."
    return ""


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
    red_wait = RedWait()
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
        if reason := no_status_reason(decision, number, event_head):
            print(reason)
            return
        if red_wait.holds(decision):
            pause(POLL_SECONDS)
            continue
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
RABBIT = CODERABBIT_LOGIN
GITAR = "gitar-bot[bot]"
PERSON = {"login": "JoeOCT91", "type": "User"}
OTHER_PERSON = {"login": "a-contributor", "type": "User"}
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
    method = "GRAPHQL" if "graphql" in arguments else arguments[arguments.index("--method") + 1]
    paths = (argument for argument in arguments if argument.startswith("repos/"))
    path = "graphql" if method == "GRAPHQL" else next(paths)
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
    if route == "graphql":
        kind = "threads"
    elif route.endswith("/check-runs"):
        kind = "checks:" + urllib.parse.parse_qs(query)["check_name"][0]
    elif route.endswith("/reviews"):
        kind = "reviews"
    elif route.endswith("/commits"):
        kind = "commits"
    elif route.endswith("/comments"):
        kind = "comments"
    elif "/commits/" in route:
        kind = "commit"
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
    # GitHub answers a check-run read with only each app's newest run of the name, unless it asks
    # for every run with filter=all.
    if kind.startswith("checks:") and isinstance(value, dict):
        if urllib.parse.parse_qs(query).get("filter", ["latest"])[0] != "all":
            newest = {}
            for run in value.get("check_runs", []):
                slug = (run.get("app") or {}).get("slug")
                if slug not in newest or run.get("id", 0) > newest[slug].get("id", 0):
                    newest[slug] = run
            value = {**value, "total_count": len(newest), "check_runs": list(newest.values())}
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


def review(
    login: str, state: str, commit: str = HEAD, account_type: str = "Bot", body: str = "Findings."
) -> dict[str, Any]:
    """A review as the API returns it, with only the fields the verdict reads."""
    return {"user": {"login": login, "type": account_type}, "state": state, "commit_id": commit, "body": body}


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


def review_thread(login: str = "cursor", *, resolved: bool = False, account_type: str = "Bot") -> dict[str, Any]:
    """A review thread as GraphQL lists it, with only the fields the stand-in reads."""
    author = {"__typename": account_type, "login": login}
    return {"isResolved": resolved, "comments": {"nodes": [{"author": author}]}}


def threads_answer(threads: list[dict[str, Any]]) -> dict[str, Any]:
    """One page of the pull request's review threads, as GraphQL answers it."""
    connection = {"pageInfo": {"hasNextPage": False, "endCursor": None}, "nodes": threads}
    return {"data": {"repository": {"pullRequest": {"reviewThreads": connection}}}}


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
    completed runs when left out. commits are Dependabot's own when left out. The conversation has
    no comments, Bugbot has no check run on any commit, and every commit's first parent is OLD.
    """
    latest = BOTH_FINISHED if checks is None else checks
    commit_answer = COMMIT_READS[commit_read] or {"json": BY_DEPENDABOT if commits is None else commits}
    scenario: dict[str, Any] = {
        "pull": [[0, {"json": {"head": {"sha": HEAD}, "user": author, "draft": False}}]],
        "reviews": [[0, {"json": reviews}]],
        "commits": [[0, commit_answer]],
        "comments": [[0, {"json": []}]],
        "commit": [[0, {"json": {"sha": HEAD, "parents": [{"sha": OLD}]}}]],
        "threads": [[0, {"json": threads_answer([])}]],
        f"checks:{BUGBOT_CHECK[1]}": [[0, {"json": {"check_runs": []}}]],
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


def checks_answer(check: dict[str, Any] | tuple[dict[str, Any], ...] | None) -> dict[str, Any]:
    """A check-run read that answers with the one check run, or none.

    A tuple of runs, newest first, answers with each, its id growing with each newer run.
    """
    runs = check if isinstance(check, tuple) else (check,) if check else ()
    answered = (
        [{**run, "id": len(runs) - index} for index, run in enumerate(runs)] if isinstance(check, tuple) else runs
    )
    return {"total_count": len(runs), "check_runs": list(answered)}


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
            "REVIEWER_APPROVALS_RED_WAIT_SECONDS": "0",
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
        f"CodeRabbit's change request on {OLD[:7]} still stands.",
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
        f"CodeRabbit asked for changes on {HEAD[:7]}.",
        "a second request refused after a review of the head changes nothing",
    ),
    (
        github([review(RABBIT, "COMMENTED", body=""), review(GITAR, "APPROVED")], checks=REFUSED_CHECKS),
        "pending",
        "CodeRabbit is over its review limit",
        "CodeRabbit's answer in a thread is no review of the refused commit",
    ),
    (
        github([review(RABBIT, "COMMENTED"), review(GITAR, "APPROVED")], checks=REFUSED_CHECKS),
        "failure",
        "CodeRabbit finished reviewing",
        "a review that only comments is one",
    ),
    (
        github([review(RABBIT, "CHANGES_REQUESTED", body=""), review(GITAR, "APPROVED")], checks=REFUSED_CHECKS),
        "failure",
        "CodeRabbit asked for changes",
        "a change request with no words is a review",
    ),
    (
        github([review(GITAR, "CHANGES_REQUESTED")], checks=REFUSED_CHECKS),
        "failure",
        "Gitar asked for changes",
        "another bot's refusal to approve comes before the refused review",
    ),
    (
        github([review(RABBIT, "CHANGES_REQUESTED"), review(GITAR, "COMMENTED")]),
        "failure",
        f"CodeRabbit asked for changes on {HEAD[:7]}. Gitar finished reviewing {HEAD[:7]} without a verdict.",
        "a change request and a missing verdict are told apart",
    ),
    (
        github([review(RABBIT, "CHANGES_REQUESTED"), review(GITAR, "CHANGES_REQUESTED")]),
        "failure",
        f"CodeRabbit and Gitar asked for changes on {HEAD[:7]}.",
        "both change requests are named together",
    ),
    (
        github([review(RABBIT, "CHANGES_REQUESTED", OLD), review(RABBIT, "COMMENTED"), review(GITAR, "APPROVED")]),
        "failure",
        f"CodeRabbit's change request on {OLD[:7]} still stands.",
        "a change request on an older commit is named with that commit, also after a comment",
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
    return failures + red_wait_failures() + read_failures() + timed_out_write_failures()


def red_wait_failures() -> int:
    """Runs --status with its wait before red, and returns how many cases failed."""
    failures = 0
    # A run that waited here would last longer than CASE_LIMIT_SECONDS, and so end as hung.
    held = [review(GITAR, "CHANGES_REQUESTED", OLD), review(RABBIT, "CHANGES_REQUESTED")]
    for scenario, promise in (
        (github([review(GITAR, "CHANGES_REQUESTED"), review(RABBIT, "APPROVED")]), "a change request is said at once"),
        (github([review(GITAR, "DISMISSED"), review(RABBIT, "APPROVED")]), "a dismissed review is said at once"),
        (github([review(RABBIT, "CHANGES_REQUESTED")]), "a change request is said at once beside a silent bot"),
        (stand_in_scenario(held, None), "a change request is said at once while Gitar's older one holds"),
        (stand_in_scenario([], bugbot_run(conclusion="neutral")), "Bugbot's findings are said at once"),
    ):
        outcome = run_script(scenario, "--status", REVIEWER_APPROVALS_RED_WAIT_SECONDS="")
        if last_status(outcome)[0] != "failure":
            failures += 1
            print(f"FAIL: {promise}: got exit {outcome.exit_status}, {outcome.statuses}", file=sys.stderr)
    # Gitar's approval arrives a few reads after its check run completed.
    scenario = github([review(RABBIT, "APPROVED"), review(GITAR, "APPROVED")])
    scenario["first"] = {"reviews": [{"json": [review(RABBIT, "APPROVED")]}] * 3}
    outcome = run_script(scenario, "--status", REVIEWER_APPROVALS_RED_WAIT_SECONDS="")
    if [status["state"] for status in outcome.statuses] != ["success"]:
        failures += 1
        print(f"FAIL: an approval that comes a moment late shows no red: {outcome.statuses}", file=sys.stderr)
    return failures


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


# When each of Bugbot's finished runs ended, and a time before and after it.
BUGBOT_RAN_AT = "2026-12-25T18:00:00Z"
BEFORE_THE_RUN = "2026-12-25T17:30:00Z"
AFTER_THE_RUN = "2026-12-25T18:30:00Z"
# Gitar's own words when the limit is reached, as it posted them on 27 December 2026.
GITAR_OUT_NOTE = (
    "Monthly PR review limit reached for this author, resets January 1. PRs already reviewed this month keep"
    " their reviews. [Contact sales](mailto:support@gitar.ai) for a higher limit."
)
GITAR_QUOTED_OUT_NOTE = (
    "> [!WARNING]\n> This author has reached the monthly PR review limit, which resets on **January 1**."
)
GITAR_CLOSE_NOTE = "> [!NOTE]\n> This author is close to the monthly PR review limit, which resets on **January 1**."
GITAR_FAST_NOTE = (
    "> [!NOTE]\n> This author is opening PRs at a high volume, so reviews run on a faster model until the pace"
    " drops, or by **January 1** at the latest. [Contact sales](mailto:support@gitar.ai) for a higher limit."
)
# A note no version of Gitar's has worn yet, and its own words about a change that reads limits.
GITAR_NEW_NOTE = (
    "**Reviews are paused** until January 1: the plan's quota is used up. [Contact sales](mailto:support@gitar.ai)."
)
GITAR_PROSE = "The reviewer-approval check now recognizes a new limit-note format. Approved; no open findings."


def gitar_note(body: str = GITAR_OUT_NOTE, updated_at: str = "", account_type: str = "Bot") -> dict[str, Any]:
    """Gitar's comment on the pull request as the API returns it, last updated now by default."""
    when = updated_at or time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    return {"user": {"login": GITAR, "type": account_type}, "body": body, "updated_at": when}


def bugbot_run(
    conclusion: str | None = "success",
    *,
    status: str = "completed",
    title: str = BUGBOT_REVIEW_TITLE,
    summary: str = "**Final Result:** Bugbot completed review - no issues found!",
    app: str = "cursor",
) -> dict[str, Any]:
    """A Bugbot check run as the API returns it, with only the fields the stand-in reads."""
    output = {"title": title, "summary": summary}
    run = {"id": 1, "app": {"slug": app}, "status": status, "conclusion": conclusion, "output": output}
    return {**run, "completed_at": BUGBOT_RAN_AT} if status == "completed" else run


def bugbot_review(submitted_at: str) -> dict[str, Any]:
    """The review Bugbot posts on the pull request when it finds issues, on an older commit."""
    return {**review(BUGBOT_LOGIN, "COMMENTED", OLD), "submitted_at": submitted_at}


def with_stand_in(
    scenario: dict[str, Any],
    bugbot: dict[str, Any] | tuple[dict[str, Any], ...] | None,
    comments: list[dict[str, Any]] | None = None,
) -> dict[str, Any]:
    """The scenario, with the conversation's comments and Bugbot's newest check run on every commit.

    bugbot is None for no run or a tuple for several, newest first, and comments Gitar's note that
    its review limit is reached when left out.
    """
    scenario["comments"] = [[0, {"json": [gitar_note()] if comments is None else comments}]]
    scenario[f"checks:{BUGBOT_CHECK[1]}"] = [[0, {"json": checks_answer(bugbot)}]]
    return scenario


def stand_in_scenario(
    reviews: list[dict[str, Any]],
    bugbot: dict[str, Any] | tuple[dict[str, Any], ...] | None = None,
    *,
    comments: list[dict[str, Any]] | None = None,
    checks: Mapping[str, dict[str, Any] | None] | None = None,
) -> dict[str, Any]:
    """The scenario github gives a person's pull request, with with_stand_in's comments and run."""
    return with_stand_in(github(reviews, checks=checks), bugbot, comments)


RABBIT_APPROVED = [review(RABBIT, "APPROVED")]
BUGBOT_PASS = bugbot_run()
BUGBOT_FINDINGS = bugbot_run("neutral", summary="**Final Result:** Bugbot completed review and found 2 issues.")
BUGBOT_ERROR = bugbot_run("neutral", title="Error", summary="Bugbot run failed.")
BUGBOT_SKIP = bugbot_run(
    "neutral", summary="**Final Result:** Bugbot skipped this commit because no file changed since the last review."
)
BUGBOT_GOING = bugbot_run(None, status="in_progress", summary="Bugbot Analysis Progress (4s elapsed)")
GITAR_REVIEWING = {RABBIT: check_run("coderabbitai"), GITAR: check_run("gitar-bot", "in_progress")}


# A check-run read whose one page holds fewer of Bugbot's runs than the commit has.
PAGED_RUNS = {"total_count": 101, "check_runs": [bugbot_run()]}


def walked(
    runs: Sequence[dict[str, Any] | tuple[dict[str, Any], ...] | None],
    earlier: dict[str, Any] | tuple[dict[str, Any], ...] | None,
    *,
    reviews: list[dict[str, Any]] | None = None,
    own: bool = True,
) -> dict[str, Any]:
    """CodeRabbit's approval and reviews while Gitar is out, and Bugbot's runs on walked commits.

    The first commits read, HEAD and then its first parents, have runs as Bugbot's run in turn,
    None for no run or a tuple for several, newest first, and each commit after them has earlier.
    Every first parent is OLD, one of the pull request's own commits unless own is False.
    """
    scenario = stand_in_scenario([*RABBIT_APPROVED, *(reviews or [])], earlier)
    scenario["first"] = {f"checks:{BUGBOT_CHECK[1]}": [{"json": checks_answer(run)} for run in runs]}
    commits = [commit(PERSON["login"], sha=OLD), commit(PERSON["login"])] if own else [commit(PERSON["login"])]
    scenario["commits"] = [[0, {"json": commits}]]
    return scenario


def after_unchanged(earlier: dict[str, Any] | None, skips: int = 1, unchecked: int = 0) -> dict[str, Any]:
    """CodeRabbit's approval while Gitar is out, and Bugbot's skips of unchanged commits.

    As walked: the first skips commits read have a skip as Bugbot's run, and the unchecked
    commits after them have no run.
    """
    return walked([BUGBOT_SKIP] * skips + [None] * unchecked, earlier)


def with_threads(scenario: dict[str, Any], threads: list[dict[str, Any]]) -> dict[str, Any]:
    """The scenario, with the pull request's review threads."""
    scenario["threads"] = [[0, {"json": threads_answer(threads)}]]
    return scenario


def unreadable(kind: str, scenario: dict[str, Any]) -> dict[str, Any]:
    """The scenario, with every read of kind refused."""
    scenario[kind] = [[0, {"fail": True}]]
    return scenario


# (scenario, the decision's exit status, promise). Gitar is out of reviews and has no review of
# HEAD, and its check run there has completed, unless a case says otherwise.
STAND_IN_CASES = [
    (stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS), 0, "Bugbot's pass stands for Gitar's while Gitar is out"),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note(GITAR_QUOTED_OUT_NOTE)]),
        0,
        "the note counts in the quoted form of Gitar's reached-the-limit note too",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[]),
        NOT_APPROVED,
        "Bugbot's pass doesn't count while Gitar can still review",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note(GITAR_CLOSE_NOTE)]),
        NOT_APPROVED,
        "Gitar's note that the author is only close to the limit doesn't count",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note(updated_at="2000-01-31T23:59:59Z")]),
        NOT_APPROVED,
        "a note last updated in an earlier month doesn't count, since the limit has reset",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note(account_type="User")]),
        NOT_APPROVED,
        "the note counts only from Gitar's own Bot account",
    ),
    (
        stand_in_scenario(
            RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note("It counts against the monthly PR review limit.")]
        ),
        NOT_APPROVED,
        "words about the limit outside Gitar's note don't count",
    ),
    (stand_in_scenario(RABBIT_APPROVED, BUGBOT_FINDINGS), NOT_APPROVED, "Bugbot's review that found issues fails"),
    (stand_in_scenario(RABBIT_APPROVED, BUGBOT_ERROR), NOT_APPROVED, "a Bugbot run that couldn't review never counts"),
    (
        stand_in_scenario(RABBIT_APPROVED, bugbot_run(title="Error")),
        NOT_APPROVED,
        "a run that ended in success under another title doesn't count",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, bugbot_run(summary="Bugbot Analysis Progress")),
        NOT_APPROVED,
        "a run whose summary shows no finished review doesn't count",
    ),
    (stand_in_scenario(RABBIT_APPROVED, BUGBOT_GOING), NOT_APPROVED, "a Bugbot run still going doesn't count yet"),
    (stand_in_scenario(RABBIT_APPROVED), NOT_APPROVED, "no Bugbot run on the head commit means no review"),
    (
        stand_in_scenario(RABBIT_APPROVED, bugbot_run(app="github-actions")),
        NOT_APPROVED,
        "a run another app posts under Bugbot's name doesn't count",
    ),
    (
        stand_in_scenario([*RABBIT_APPROVED, review(GITAR, "CHANGES_REQUESTED")], BUGBOT_PASS),
        NOT_APPROVED,
        "Gitar's own review of the head commit comes before the stand-in",
    ),
    (
        stand_in_scenario([*RABBIT_APPROVED, review(GITAR, "COMMENTED", body="")], BUGBOT_PASS),
        NOT_APPROVED,
        "a comment-only review of the head commit by Gitar means Gitar reviewed it",
    ),
    (
        stand_in_scenario([review(GITAR, "CHANGES_REQUESTED", OLD), *RABBIT_APPROVED], BUGBOT_PASS),
        NOT_APPROVED,
        "Gitar's change request on an older commit still holds the pull request",
    ),
    (
        stand_in_scenario(
            [review(GITAR, "CHANGES_REQUESTED", OLD), review(GITAR, "DISMISSED", OLD), *RABBIT_APPROVED], BUGBOT_PASS
        ),
        0,
        "once Gitar's change request is dismissed, Bugbot stands in",
    ),
    (
        stand_in_scenario([review(GITAR, "APPROVED", OLD), *RABBIT_APPROVED], BUGBOT_PASS),
        0,
        "Gitar's approval of an older commit leaves Bugbot free to stand in",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, checks=GITAR_REVIEWING),
        NOT_APPROVED,
        "Gitar's own check run going on the head commit means Gitar is reviewing it",
    ),
    (stand_in_scenario([], BUGBOT_PASS), NOT_APPROVED, "Bugbot stands in for Gitar only, never for CodeRabbit"),
    (
        with_stand_in(github(RABBIT_APPROVED, OTHER_PERSON, commits=[commit(OTHER_PERSON["login"])]), BUGBOT_PASS),
        0,
        "Bugbot stands in on any person's pull request it reviewed, since the script names no account",
    ),
    (after_unchanged(BUGBOT_PASS), 0, "a skip of an unchanged commit stands for Bugbot's last review, which passed"),
    (after_unchanged(BUGBOT_FINDINGS), NOT_APPROVED, "a skip stands for Bugbot's last review, which found issues"),
    (after_unchanged(None), NOT_APPROVED, "a skip with no Bugbot run on any commit within the limit isn't a review"),
    (
        after_unchanged(BUGBOT_PASS, unchecked=1),
        0,
        "a skip stands for a pass behind a commit Bugbot ran no check on, such as one pushed with the next",
    ),
    (
        after_unchanged(BUGBOT_PASS, 0, unchecked=1),
        NOT_APPROVED,
        "Bugbot's pass of an older commit doesn't count while Bugbot hasn't started on the head",
    ),
    (
        after_unchanged(BUGBOT_FINDINGS, 2, unchecked=2),
        NOT_APPROVED,
        "a skip stands for findings behind commits Bugbot ran no check on",
    ),
    (
        walked([BUGBOT_SKIP, None, BUGBOT_FINDINGS], BUGBOT_PASS),
        NOT_APPROVED,
        "a skip stands for the findings of Bugbot's last review, never for an older pass behind them",
    ),
    (
        walked([(BUGBOT_SKIP, BUGBOT_PASS)], BUGBOT_FINDINGS),
        0,
        "a skip asked for again on the head stands for Bugbot's earlier pass of the head itself",
    ),
    (
        walked([(BUGBOT_SKIP, BUGBOT_FINDINGS)], BUGBOT_PASS),
        NOT_APPROVED,
        "a skip asked for again on the head stands for its earlier findings, never for a parent's pass",
    ),
    (
        walked([BUGBOT_SKIP, (BUGBOT_SKIP, BUGBOT_FINDINGS)], BUGBOT_PASS),
        NOT_APPROVED,
        "a parent's skip asked for again stands for that parent's earlier findings, never for a pass behind",
    ),
    (
        walked([BUGBOT_SKIP, (BUGBOT_SKIP, BUGBOT_PASS)], BUGBOT_FINDINGS),
        0,
        "a parent's skip asked for again stands for that parent's earlier pass, never for findings behind",
    ),
    (
        walked([(BUGBOT_PASS, BUGBOT_FINDINGS)], None),
        0,
        "Bugbot's newest review of the head decides over an older one",
    ),
    (
        walked([BUGBOT_SKIP, BUGBOT_GOING], BUGBOT_PASS),
        NOT_APPROVED,
        "a skip waits for a review still going on the commit before it, never counting an older pass",
    ),
    (
        walked([BUGBOT_SKIP, BUGBOT_ERROR], BUGBOT_PASS),
        NOT_APPROVED,
        "a skip behind which Bugbot couldn't review never counts an older pass",
    ),
    (
        walked([BUGBOT_SKIP], BUGBOT_PASS, own=False),
        NOT_APPROVED,
        "a skip never stands for a pass off the pull request's own commits, as on main after a rebase",
    ),
    (
        walked([BUGBOT_SKIP], BUGBOT_PASS, reviews=[bugbot_review(AFTER_THE_RUN)]),
        NOT_APPROVED,
        "a skip's pass doesn't count once Bugbot has posted a review after it, which only findings get",
    ),
    (
        walked([BUGBOT_SKIP], BUGBOT_PASS, reviews=[bugbot_review(BEFORE_THE_RUN)]),
        0,
        "Bugbot's review before the pass a skip stands for doesn't hold the pass back",
    ),
    (
        walked([(BUGBOT_SKIP, BUGBOT_PASS)], None, reviews=[bugbot_review(AFTER_THE_RUN)]),
        NOT_APPROVED,
        "a skip on the head doesn't count its own earlier pass once Bugbot has posted a review since",
    ),
    (
        walked([BUGBOT_PASS], None, reviews=[bugbot_review(AFTER_THE_RUN)]),
        NOT_APPROVED,
        "the head's own pass doesn't count once Bugbot has posted a review after it, as after a push back",
    ),
    (
        with_threads(stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS), [review_thread()]),
        NOT_APPROVED,
        "Bugbot's pass doesn't count while a thread Bugbot opened is unresolved, as its next run wouldn't",
    ),
    (
        with_threads(after_unchanged(BUGBOT_PASS), [review_thread("cursor[bot]")]),
        NOT_APPROVED,
        "a skip's pass doesn't count while a thread Bugbot opened is unresolved, under either login",
    ),
    (
        with_threads(
            stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS),
            [review_thread(resolved=True), review_thread("coderabbitai"), review_thread(account_type="User")],
        ),
        0,
        "Bugbot's resolved threads, another bot's open one and a person's of the same name leave the pass",
    ),
    (
        unreadable("threads", stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS)),
        1,
        "review threads that can't be read leave the decision undecided",
    ),
    (
        {**after_unchanged(BUGBOT_PASS), "commits": [[0, {"json": [commit(PERSON["login"])] * COMMIT_LIST_LIMIT}]]},
        1,
        "a pull request with as many commits as GitHub lists leaves a skip's walk undecided",
    ),
    (
        unreadable("commits", after_unchanged(BUGBOT_PASS)),
        1,
        "the pull request's commits that can't be read leave a skip's walk undecided",
    ),
    (
        after_unchanged(BUGBOT_PASS, unchecked=SKIP_WALK_LIMIT - 1),
        0,
        "a pass SKIP_WALK_LIMIT commits back behind commits with no run still counts",
    ),
    (
        after_unchanged(BUGBOT_PASS, unchecked=SKIP_WALK_LIMIT),
        NOT_APPROVED,
        "commits with no run count toward the walk's limit, as skips do",
    ),
    (
        after_unchanged(BUGBOT_PASS, SKIP_WALK_LIMIT),
        0,
        "a pass SKIP_WALK_LIMIT commits back behind skips still counts",
    ),
    (
        after_unchanged(BUGBOT_PASS, SKIP_WALK_LIMIT + 1),
        NOT_APPROVED,
        "a pass past the walk's limit is never read, so the skips count as no review",
    ),
    (
        with_stand_in(
            github([], DEPENDABOT, commits=[commit("dependabot[bot]", sha=OLD), commit("JoeOCT91")]), BUGBOT_PASS
        ),
        NOT_APPROVED,
        "Bugbot never stands in on a Dependabot pull request, even one someone else pushed to",
    ),
    (
        with_stand_in(github([], DEPENDABOT), BUGBOT_PASS),
        NOT_APPROVED,
        "a Dependabot pull request of its own commits waits for Gitar, since Bugbot reviews none",
    ),
    (
        unreadable("comments", stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS)),
        1,
        "Gitar's comments that can't be read leave the decision undecided",
    ),
    (
        unreadable(f"checks:{BUGBOT_CHECK[1]}", stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS)),
        1,
        "Bugbot's runs that can't be read leave the decision undecided",
    ),
    (
        {
            **stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS),
            "first": {f"checks:{BUGBOT_CHECK[1]}": [{"json": PAGED_RUNS}]},
        },
        1,
        "a commit with more Bugbot runs than one page holds leaves the decision undecided",
    ),
    (
        unreadable("commit", after_unchanged(BUGBOT_PASS)),
        1,
        "a parent commit that can't be read leaves the decision undecided",
    ),
]

# (scenario, the state of the status GitHub holds at the end, words its description holds,
#  promise). Gitar is out of reviews in each.
STAND_IN_STATUS_CASES = [
    (
        with_stand_in(github([], DEPENDABOT), None),
        "failure",
        "Gitar finished reviewing",
        "a Dependabot pull request's status waits for Gitar, never for Bugbot",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS),
        "success",
        f"CodeRabbit and {STAND_IN_NAME} approved",
        "Bugbot's pass sets the status to success",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, checks={RABBIT: check_run("coderabbitai"), GITAR: None}),
        "success",
        STAND_IN_NAME,
        "Gitar with no check run on the head commit doesn't hold Bugbot's pass back",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_GOING),
        "pending",
        f"Waiting for {STAND_IN_NAME}",
        "the status waits while Bugbot reviews",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED),
        "pending",
        "switch it on or comment bugbot run",
        "the status says how to start Bugbot when it hasn't started",
    ),
    (
        stand_in_scenario([], checks={RABBIT: check_run("coderabbitai", "in_progress"), GITAR: check_run("gitar-bot")}),
        "pending",
        f"Waiting for CodeRabbit and {STAND_IN_NAME} to finish reviewing {HEAD[:7]}. If Bugbot hasn't started",
        "the status waits for CodeRabbit and for Bugbot in Gitar's place, with the hint in full",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_FINDINGS),
        "failure",
        f"{STAND_IN_NAME} asked for changes",
        "Bugbot's findings fail the status",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_ERROR),
        "pending",
        "couldn't review",
        "a Bugbot run that couldn't review leaves the status pending, to ask again later",
    ),
    (
        stand_in_scenario([review(GITAR, "CHANGES_REQUESTED", OLD), *RABBIT_APPROVED], BUGBOT_PASS),
        "pending",
        f"change request on {OLD[:7]}",
        "the status names Gitar's change request that holds the pull request",
    ),
    (
        stand_in_scenario(
            [review(GITAR, "CHANGES_REQUESTED", OLD), *RABBIT_APPROVED],
            BUGBOT_PASS,
            checks={RABBIT: check_run("coderabbitai"), GITAR: None},
        ),
        "pending",
        f"change request on {OLD[:7]}",
        "Gitar out of reviews with no check run on the head commit isn't waited for",
    ),
    (
        stand_in_scenario(
            RABBIT_APPROVED,
            BUGBOT_PASS,
            comments=[gitar_note(GITAR_NEW_NOTE)],
            checks={RABBIT: check_run("coderabbitai"), GITAR: None},
        ),
        "pending",
        f"Waiting for Gitar to finish reviewing {HEAD[:7]}.{UNKNOWN_NOTE_HINT}",
        "a note of Gitar's about a limit in words this script doesn't know is named, and isn't taken for the limit",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note(GITAR_NEW_NOTE)]),
        "failure",
        f"without a verdict.{UNKNOWN_NOTE_HINT}",
        "the note is named when Gitar's check run completed without a review too",
    ),
    (
        stand_in_scenario(
            [], comments=[gitar_note(GITAR_NEW_NOTE)], checks={RABBIT: check_run("coderabbitai", "in_progress")}
        ),
        "pending",
        f"Waiting for CodeRabbit and Gitar to finish reviewing {HEAD[:7]}.{UNKNOWN_NOTE_HINT}",
        "the note is named in full while CodeRabbit reviews too",
    ),
    (
        stand_in_scenario([review(RABBIT, "CHANGES_REQUESTED", OLD)], comments=[gitar_note(GITAR_NEW_NOTE)]),
        "failure",
        (
            f"CodeRabbit's change request on {OLD[:7]} still stands."
            f" Gitar finished reviewing {HEAD[:7]} without a verdict.{UNKNOWN_NOTE_HINT}"
        ),
        "the longest status still names the note in full",
    ),
    (
        with_stand_in(
            github(RABBIT_APPROVED, DEPENDABOT, checks={RABBIT: check_run("coderabbitai"), GITAR: None}),
            None,
            [gitar_note(GITAR_NEW_NOTE)],
        ),
        "pending",
        f"Waiting for Gitar to finish reviewing {HEAD[:7]}.{UNKNOWN_NOTE_HINT}",
        "the note is named on a pull request a bot opened too",
    ),
]
# (Gitar's comment, whether it holds a note about a limit in words this script doesn't know).
UNKNOWN_NOTE_CASES = [
    (GITAR_NEW_NOTE, True, "a new wording is unknown"),
    (f"{GITAR_CLOSE_NOTE}\n\n{GITAR_NEW_NOTE}", True, "a new wording beside a known one is unknown"),
    (GITAR_OUT_NOTE, False, "the note that the limit is reached is known"),
    (GITAR_QUOTED_OUT_NOTE, False, "so is its quoted form"),
    (GITAR_CLOSE_NOTE, False, "the note that the author is close to the limit is known"),
    (
        "This author has no quota left. This plan isn't close to a reset. Contact sales.",
        True,
        "the words of that note in another line don't make it known",
    ),
    (GITAR_FAST_NOTE, False, "the note about a faster model is known, since the reviews go on"),
    (GITAR_PROSE, False, "a review of code about limits is no note"),
    ("> This author has no open findings.", False, "nor is a line that names the author and no limit"),
    (None, False, "a comment without text holds none"),
]
# (scenario, exit status, words in the output, promise), for a run with --stand-in-trial.
TRIAL_CASES = [
    (
        with_threads(stand_in_scenario(BOTH_APPROVED, BUGBOT_PASS, comments=[]), [review_thread(resolved=True)]),
        0,
        ["success: CodeRabbit and Bugbot (for Gitar) approved", "1 review thread, none of Bugbot's unresolved"],
        "a trial counts Bugbot's pass though Gitar reviewed and says nothing of a limit",
    ),
    (
        with_threads(stand_in_scenario(BOTH_APPROVED, BUGBOT_PASS, comments=[]), [review_thread()]),
        0,
        ["failure: Bugbot (for Gitar) asked for changes", "1 review thread, one of Bugbot's unresolved"],
        "a trial reads Bugbot's unresolved threads",
    ),
    (
        stand_in_scenario(BOTH_APPROVED, comments=[], checks=GITAR_REVIEWING),
        0,
        ["pending: Waiting for Bugbot (for Gitar)", "0 review threads"],
        "a trial says Bugbot hasn't started, and reads the threads all the same",
    ),
    (
        github(BOTH_APPROVED, DEPENDABOT),
        0,
        ["Bugbot never stands in on a pull request a bot opened"],
        "a trial on a bot's pull request says Bugbot never stands in there",
    ),
    (
        unreadable("threads", stand_in_scenario(BOTH_APPROVED, comments=[])),
        1,
        ["could not be read"],
        "a trial that can't read the threads fails, since that read is what it tries",
    ),
]


# (scenario, the exit status with --queued, promise), for a pull request in the merge queue, with
# Bugbot's runs and Gitar as in STAND_IN_CASES.
QUEUED_CASES = [
    (
        stand_in_scenario(RABBIT_APPROVED, (BUGBOT_GOING, BUGBOT_PASS)),
        0,
        "a newer Bugbot run still going doesn't end the pass the queue accepted",
    ),
    (stand_in_scenario(RABBIT_APPROVED, BUGBOT_GOING), 0, "Bugbot's only run still going has ended nothing"),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, comments=[gitar_note(updated_at="2000-01-31T23:59:59Z")]),
        0,
        "the end of the month in which Gitar was out doesn't end the pass",
    ),
    (
        unreadable("comments", stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS)),
        0,
        "whether Gitar is out isn't asked again, so comments that can't be read end nothing",
    ),
    (
        stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS, checks=GITAR_REVIEWING),
        0,
        "Gitar's own check run going doesn't end the pass",
    ),
    (
        walked([(BUGBOT_GOING, BUGBOT_SKIP)], BUGBOT_PASS),
        0,
        "a run still going leaves the skip before it to stand for Bugbot's last review",
    ),
    (
        walked([BUGBOT_SKIP], (BUGBOT_GOING, BUGBOT_FINDINGS)),
        NOT_APPROVED,
        "a run still going on an older commit doesn't hide the findings before it",
    ),
    (stand_in_scenario(RABBIT_APPROVED, (BUGBOT_FINDINGS, BUGBOT_PASS)), NOT_APPROVED, "later findings end the pass"),
    (stand_in_scenario(RABBIT_APPROVED, (BUGBOT_ERROR, BUGBOT_PASS)), NOT_APPROVED, "a later failed run ends the pass"),
    (
        stand_in_scenario(RABBIT_APPROVED, (BUGBOT_GOING, BUGBOT_FINDINGS, BUGBOT_PASS)),
        NOT_APPROVED,
        "a run still going doesn't bring back a pass that findings ended",
    ),
    (stand_in_scenario(RABBIT_APPROVED), NOT_APPROVED, "without a Bugbot run there is no pass to keep"),
    (
        with_threads(stand_in_scenario(RABBIT_APPROVED, BUGBOT_PASS), [review_thread()]),
        NOT_APPROVED,
        "an unresolved comment by Bugbot ends the pass",
    ),
    (stand_in_scenario([], BUGBOT_PASS), NOT_APPROVED, "CodeRabbit's withdrawn approval still counts"),
    (
        stand_in_scenario([*RABBIT_APPROVED, review(GITAR, "DISMISSED")], BUGBOT_PASS),
        NOT_APPROVED,
        "Gitar's dismissed approval of the head commit isn't replaced by Bugbot's pass",
    ),
    (
        stand_in_scenario([review(GITAR, "CHANGES_REQUESTED", OLD), *RABBIT_APPROVED], BUGBOT_PASS),
        NOT_APPROVED,
        "Gitar's change request on an older commit still holds a queued pull request",
    ),
    (
        stand_in_scenario([*RABBIT_APPROVED, review(GITAR, "COMMENTED")], BUGBOT_PASS),
        0,
        "Gitar's comments without a verdict leave Bugbot's pass standing in the queue",
    ),
    (github(BOTH_APPROVED), 0, "both approvals keep a pull request in the queue"),
]
# (scenario, the exit status with --queued and BUGBOT_RUN_COMMIT set to OLD, promise), for a Bugbot
# run on OLD that didn't pass. The queued pull request's head is HEAD.
RUN_COMMIT_CASES = [
    (
        unreadable("reviews", github([], commits=[commit(PERSON["login"])])),
        0,
        "a run on a commit the pull request doesn't hold changes nothing, and its reviews aren't read",
    ),
    (
        github([], commits=[commit(PERSON["login"], sha=OLD), commit(PERSON["login"])]),
        NOT_APPROVED,
        "a run on one of its commits has the approvals read",
    ),
    (github([], commit_read="refused"), NOT_APPROVED, "unread commits have the approvals decide"),
    (github(BOTH_APPROVED, commit_read="refused"), 0, "unread commits alone take nothing out"),
    (
        github([], commits=[commit(PERSON["login"])] * COMMIT_LIST_LIMIT),
        NOT_APPROVED,
        "a list of commits that may be cut short doesn't prove the run's commit isn't there",
    ),
]


def queued_failures() -> int:
    """Runs the cases for a pull request in the merge queue, and returns how many failed."""
    failures = 0
    runs = [(*case, "") for case in QUEUED_CASES] + [(*case, OLD) for case in RUN_COMMIT_CASES]
    for scenario, expected, promise, run_commit in runs:
        outcome = run_script(scenario, "--queued", BUGBOT_RUN_COMMIT=run_commit)
        if outcome.exit_status != expected:
            failures += 1
            print(f"FAIL: {promise}: expected exit {expected}, got {outcome.exit_status}", file=sys.stderr)
    # A commit list that GitHub never answers gets only a share of the decision's time.
    outcome = run_script(
        github(BOTH_APPROVED, commit_read="timeout"),
        "--queued",
        BUGBOT_RUN_COMMIT=OLD,
        REVIEWER_APPROVALS_DECISION_SECONDS="8",
    )
    if outcome.exit_status != 0:
        failures += 1
        print(
            f"FAIL: a commit list that never answers leaves time to read the approvals: got {outcome.exit_status}",
            outcome.output,
            sep="\n  ",
            file=sys.stderr,
        )
    return failures


def trial_failures() -> int:
    """Runs the cases for the trial and for Gitar's unknown notes, and returns how many failed."""
    failures = 0
    for scenario, expected, words, promise in TRIAL_CASES:
        outcome = run_script(scenario, "--stand-in-trial")
        if outcome.exit_status != expected or outcome.statuses or not all(word in outcome.output for word in words):
            failures += 1
            print(f"FAIL: {promise}: exit {outcome.exit_status}", outcome.output, sep="\n  ", file=sys.stderr)
    for body, expected, promise in UNKNOWN_NOTE_CASES:
        if bool(unknown_limit_note(body)) != expected:
            failures += 1
            print(f"FAIL: {promise}: {unknown_limit_note(body)!r}", file=sys.stderr)
    output = run_script(stand_in_scenario(RABBIT_APPROVED, comments=[gitar_note(GITAR_NEW_NOTE)])).output
    if "Waiting for CodeRabbit and Gitar to approve" not in output or f"{STAND_IN_NAME}: isn't asked" not in output:
        failures += 1
        print(
            "FAIL: a decision waits for Gitar, not Bugbot, under an unknown note", output, sep="\n  ", file=sys.stderr
        )
    return failures


def stand_in_failures() -> int:
    """Runs the cases for Bugbot standing in for Gitar, and returns how many failed."""
    failures = trial_failures()
    for scenario, expected, promise in STAND_IN_CASES:
        outcome = run_script(scenario)
        if outcome.exit_status != expected:
            failures += 1
            print(f"FAIL: {promise}: expected exit {expected}, got {outcome.exit_status}", file=sys.stderr)
    for scenario, expected_state, words, promise in STAND_IN_STATUS_CASES:
        outcome = run_script(scenario, "--status")
        state, description = last_status(outcome)
        if outcome.exit_status != 0 or state != expected_state or words not in description:
            failures += 1
            print(
                f"FAIL: {promise}: expected {expected_state} with {words!r}, got exit {outcome.exit_status}, "
                f"{state}: {description}",
                file=sys.stderr,
            )
    for arguments, run_name in (((), "a decision"), (("--status",), "a status run")):
        output = run_script(STAND_IN_CASES[0][0], *arguments).output
        if f"{STAND_IN_NAME}: passed the head commit" not in output:
            failures += 1
            print(f"FAIL: {run_name}'s summary says Bugbot stood in for Gitar", output, sep="\n  ", file=sys.stderr)
    return failures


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
    failures += stand_in_failures() + queued_failures()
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
        + len(STAND_IN_CASES)
        + len(STAND_IN_STATUS_CASES)
        + len(TRIAL_CASES)
        + len(UNKNOWN_NOTE_CASES)
        + len(QUEUED_CASES)
        + len(RUN_COMMIT_CASES)
        + 1  # the commit list that never answers
        + 30
    )
    print(f"All {count} cases pass.")


def main() -> None:
    """Checks the pull request, or runs the self-check."""
    arguments = sys.argv[1:]
    if arguments == ["--self-check"]:
        self_check()
    elif arguments == ["--status"]:
        run_status()
    elif arguments == ["--stand-in-trial"]:
        run_trial()
    elif arguments in ([], ["--queued"]):
        run(queued=bool(arguments))
    else:
        sys.exit("Usage: check-reviewer-approvals.py [--status | --queued | --stand-in-trial | --self-check]")


if __name__ == "__main__":
    main()
