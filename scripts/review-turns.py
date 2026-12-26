#!/usr/bin/env python3
#
#  review-turns.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Gives CodeRabbit's next review to the pull request that is next in line.

CodeRabbit's free plan reviews about one commit an hour in each repository, so finished pull
requests wait for a turn. People used to agree the order by hand; this script is the one home for
it (Yousef, 2026-12-25). A repository's review-turns.yml runs it with --wait, and says after which
events.

The line:

- The drafts that carry `review-when-green` are in line. The author puts the label on once, when
  the work is finished, and it stays until the merge. A draft without it is unfinished.
- A pull request already marked ready whose review CodeRabbit refused for its limit is in line too.
- Passed over until it changes: one with `hold`, one whose head hasn't passed the checks that
  .github/review-gate.toml requires or has a failed check, and one that conflicts with main.
- The order: one with `review-next` first, then one CodeRabbit refused, then one it has reviewed
  before, then the oldest.
- Not in line: a fork's pull request, an outsider's, one that doesn't go into the default branch,
  and Dependabot's, which CodeRabbit doesn't review.

The turn:

- It is free REVIEW_MINUTES after CodeRabbit's last review started, and not before the time
  CodeRabbit gave when it last refused one ("available in 57 minutes"): its limit adapts. A wait
  counts for LONGEST_WAIT at most, and then a review is tried.
- A draft gets its turn by being marked ready, which starts both review bots. A refused one gets
  it by the comment "@coderabbitai review".
- `review-next` comes off when the turn starts. A run that can't take it off warns, so a person can.
- A turn that was just given counts as used for START_MINUTES, until CodeRabbit's check shows, and
  so does a push to a pull request that is ready, since CodeRabbit reviews it. If no check shows
  by then, or it shows that CodeRabbit skipped the pull request, the turn is free again.
- Only a request from someone who works on the repository counts, on a pull request. Anyone can
  comment on a public one, and could hold every turn.
- A refused review is asked for once in REVIEW_MINUTES at most.

The wait:

- A turn comes free by time alone, and no event says so. GitHub starts scheduled runs hours late
  and drops some, so a schedule can't stand in for one (engineering-standards issue 204).
- With --wait the script looks again, LOOK_MINUTES apart at most, for as long as a pull request in
  line waits for nothing but time, and once more after a turn it gave, since CodeRabbit may refuse
  it. Each look reads main's settings, the line, the labels and the checks anew.
  When main has turned `turns` off, the run ends, and the Review gate marks each draft in line
  ready at its next event, as it does without this script. Nothing asks CodeRabbit again for a
  review it refused before that, so a person comments "@coderabbitai review" there.
- It ends when no pull request can take a turn. What makes one ready for its turn, such as a check
  that passes, is an event, and starts the workflow again.
- It also ends after WAIT_LIMIT, with a warning, while a pull request still waits. No wait is
  longer than LONGEST_WAIT, so by then the run has given a turn. CodeRabbit's answer to that turn
  runs Reviewer approvals, and that starts the workflow's next run, which waits for this one to
  end and then goes on. If CodeRabbit never answers, the line waits for the next event.
- A failed look is tried again until the run ends, and the run then ends as failed. After a turn
  the run stays up to LATE_LIMIT longer, for the look that shows whether CodeRabbit refused it.
- One run waits at a time: the workflow's concurrency group sees to that.

Nothing happens unless .github/review-gate.toml says `turns = true`. scripts/review-gate.sh reads
the same setting, and then leaves a green draft to this script instead of marking it ready itself.

GH_TOKEN is Yousef's own token: a pull request marked ready with the run's own token would start no
workflow. It runs no code from a pull request. Python 3.12 and the GitHub CLI, both on the runner.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/review-turns.py, so change it only in engineering-standards.

Usage: review-turns.py               reads GH_TOKEN and GITHUB_REPOSITORY (owner/name)
       review-turns.py --wait        the same, and stays while a pull request waits for its time
       review-turns.py --dry-run     prints the line and whose turn it is, and changes nothing;
                                     it works before `turns` is set
       review-turns.py --self-check  runs its own cases and exits
"""

import contextlib
import json
import os
import re
import shutil
import subprocess
import sys
import time
import tomllib
from collections.abc import Callable, Collection, Iterator
from datetime import UTC, datetime, timedelta
from operator import itemgetter
from pathlib import Path
from typing import Any, NamedTuple

IN_LINE_LABEL = "review-when-green"
NEXT_LABEL = "review-next"
HOLD_LABEL = "hold"
SETTINGS_FILE = Path(".github/review-gate.toml")
GITHUB_CLI = shutil.which("gh") or "gh"
# How long after a review started the next one is included, unless CodeRabbit says longer.
REVIEW_MINUTES = 60
# How long a turn that was given may take to show as CodeRabbit's check.
START_MINUTES = 5
# With --wait: the longest time between two looks at the line, and the time before the next look
# when GitHub needs only a moment, as to work out whether a pull request conflicts.
LOOK_MINUTES = 10
SOON_MINUTES = 1
# With --wait: when a run ends whatever the line is, and how much longer it may stay after a turn.
# Together they stay below the six hours GitHub gives a job.
WAIT_LIMIT = timedelta(hours=5)
LATE_LIMIT = timedelta(minutes=30)
# The longest wait CodeRabbit is believed on, below WAIT_LIMIT. After it, asking again is cheap: a
# review refused again names its new wait. The longest seen was an hour.
LONGEST_WAIT = timedelta(hours=4)
# How long one call to GitHub may take, so a call that hangs can't hold a run past its limit.
CALL_SECONDS = 120
# How often the look for a push that landed as a review started is tried.
CALL_TRIES = 3
# How far back a review or a refusal can still hold the turn. The longest wait seen was an hour;
# this is longer than WAIT_LIMIT, so a run never forgets what it is waiting for.
LOOK_BACK = timedelta(hours=6)
TURNS_OFF = f"{SETTINGS_FILE} doesn't set turns, so the Review gate marks finished drafts ready itself."
CODERABBIT_LOGIN = "coderabbitai[bot]"
CODERABBIT_APP = "coderabbitai"
CODERABBIT_CHECK = "CodeRabbit"
REFUSED_TITLE = "Review rate limited"
ASK_COMMENT = "@coderabbitai review"
ACTIONS_APP_ID = 15368
DEPENDABOT = "dependabot[bot]"
MEMBERS = {"OWNER", "MEMBER", "COLLABORATOR"}
UNKNOWN_CONFLICT = "GitHub hasn't said yet whether it conflicts with main"
RED = {"failure", "timed_out", "startup_failure"}
# CodeRabbit's words for when its next review is included, and one amount of time in them.
AVAILABLE = re.compile(r"next included review (?:will be )?available in ([^.*\n]+)", re.IGNORECASE)
AMOUNT = re.compile(r"(\d+) (hour|minute|second)")
# Runs the GitHub CLI with the arguments given and returns what it printed.
type GitHubCall = Callable[[list[str]], str]


class Clock(NamedTuple):
    """The time and how to let it pass, so the self-check needs no real wait."""

    now: Callable[[], datetime]
    sleep: Callable[[float], None]


class TurnError(Exception):
    """A call that failed or settings that can't be read, with a reason a person can act on."""


class Settings(NamedTuple):
    """.github/review-gate.toml: the checks a head must pass, and whether turns are handed out."""

    required_checks: list[str]
    turns: bool


class Look(NamedTuple):
    """The line as one look at it found it.

    `again_at` is when to look again, or None when nothing in line waits for time alone. `gave`
    says whether this look gave the turn.
    """

    lines: list[str]
    again_at: datetime | None = None
    gave: bool = False


class Check(NamedTuple):
    """The latest run of one check on a commit."""

    name: str
    app: str
    app_id: int
    status: str
    conclusion: str
    title: str
    started_at: datetime | None


class Pull(NamedTuple):
    """An open pull request that can be in line, with the checks on its head."""

    number: int
    head: str
    draft: bool
    labels: frozenset[str]
    checks: list[Check]
    reviewed_commits: list[str]


def run_gh(arguments: list[str], program: str = GITHUB_CLI, seconds: float = CALL_SECONDS) -> str:
    """Runs the GitHub CLI and returns what it printed.

    The self-check passes another program and a shorter time.

    Raises:
        TurnError: the call failed, or took longer than the seconds given.
    """
    # The arguments are this script's own: fixed API paths and numbers and commits GitHub gave.
    try:
        result = subprocess.run([program, *arguments], capture_output=True, text=True, check=False, timeout=seconds)
    except subprocess.TimeoutExpired as error:
        raise TurnError(f"gh {' '.join(arguments[:4])} took longer than {seconds} seconds") from error
    if result.returncode != 0:
        raise TurnError(f"gh {' '.join(arguments[:4])} failed: {result.stderr.strip()}")
    return result.stdout


def read_settings(text: str) -> Settings:
    """Reads the gate's settings.

    Raises:
        TurnError: the text isn't TOML, lists no required check, or `turns` isn't true or false.
    """
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        raise TurnError(f"{SETTINGS_FILE} can't be read: {error}") from error
    checks = data.get("required_checks")
    if not isinstance(checks, list) or not checks or not all(isinstance(check, str) for check in checks):
        raise TurnError(f"{SETTINGS_FILE} lists no required_checks")
    turns = data.get("turns", False)
    if not isinstance(turns, bool):
        raise TurnError(f"{SETTINGS_FILE}: turns is true or false, not {turns!r}")
    return Settings(checks, turns)


def moment(text: str | None) -> datetime | None:
    """Returns the time GitHub gave, or None when it gave none."""
    return datetime.fromisoformat(text) if text else None


def read_pages(call: GitHubCall, path: str) -> list[dict[str, Any]]:
    """Returns every item of a list GitHub gives page by page."""
    pages = json.loads(call(["api", "--paginate", "--slurp", path]))
    return [item for page in pages for item in page]


def read_checks(repository: str, commit: str, call: GitHubCall) -> list[Check]:
    """Returns the runs of the checks on the commit, the newest first.

    GitHub gives the latest run in each check suite, so one check has several when a push and a
    label each started its workflow.
    """
    path = f"repos/{repository}/commits/{commit}/check-runs?filter=latest&per_page=100"
    pages = json.loads(call(["api", "--paginate", "--slurp", path]))
    return [
        Check(
            run["name"],
            run["app"]["slug"],
            run["app"]["id"],
            run["status"],
            run["conclusion"] or "",
            (run.get("output") or {}).get("title") or "",
            moment(run["started_at"]),
        )
        for run in sorted((run for page in pages for run in page["check_runs"]), key=itemgetter("id"), reverse=True)
    ]


def coderabbit_check(checks: list[Check]) -> Check | None:
    """Returns CodeRabbit's own check, which says how its review of the commit went."""
    return next((check for check in checks if check.app == CODERABBIT_APP and check.name == CODERABBIT_CHECK), None)


def can_be_in_line(pull: dict[str, Any], repository: str) -> bool:
    """Says whether the pull request is one the line is for, whatever its state."""
    return (
        (pull["head"]["repo"] or {}).get("full_name") == repository
        and pull["base"]["ref"] == pull["base"]["repo"]["default_branch"]
        and pull["user"]["login"] != DEPENDABOT
        and pull["author_association"] in MEMBERS
    )


def is_review(review: dict[str, Any]) -> bool:
    """Whether CodeRabbit wrote it as a review.

    GitHub also stores its answer in a thread as a comment-only review of the head, with no text of
    its own. Counting that would take a refused pull request out of the line for good.
    """
    by_coderabbit = (review["user"] or {}).get("login") == CODERABBIT_LOGIN
    return by_coderabbit and (review["state"] != "COMMENTED" or bool(review["body"]))


def read_pull(repository: str, pull: dict[str, Any], call: GitHubCall) -> Pull:
    """Reads the checks on the pull request's head and the commits CodeRabbit reviewed."""
    reviews = read_pages(call, f"repos/{repository}/pulls/{pull['number']}/reviews?per_page=100")
    return Pull(
        pull["number"],
        pull["head"]["sha"],
        pull["draft"],
        frozenset(label["name"] for label in pull["labels"]),
        read_checks(repository, pull["head"]["sha"], call),
        [review["commit_id"] for review in reviews if is_review(review)],
    )


def is_refused(pull: Pull) -> bool:
    """Says whether CodeRabbit refused to review the head for its limit, and hasn't since."""
    check = coderabbit_check(pull.checks)
    return check is not None and check.title == REFUSED_TITLE and pull.head not in pull.reviewed_commits


def waiting_reason(pull: Pull, required_checks: list[str]) -> str:
    """Returns why the pull request can't take a turn now, or "" when it can."""
    if HOLD_LABEL in pull.labels:
        return f"it carries {HOLD_LABEL}"
    # The newest run of each check. A skipped run says nothing about the head, so it counts only
    # when no other run of the check exists.
    actions: dict[str, str] = {}
    for check in pull.checks:
        if check.app_id == ACTIONS_APP_ID and actions.get(check.name, "skipped") == "skipped":
            actions[check.name] = check.conclusion or check.status
    for name in required_checks:
        if actions.get(name) != "success":
            return f"{name} is {actions.get(name, 'missing')}"
    red = sorted(name for name, conclusion in actions.items() if conclusion in RED)
    return f"{', '.join(red)} failed" if red else ""


def in_line(pulls: list[Pull]) -> list[Pull]:
    """Returns the pull requests in line, the next one first."""
    waiting = [pull for pull in pulls if is_refused(pull) or (pull.draft and IN_LINE_LABEL in pull.labels)]
    return sorted(
        waiting,
        key=lambda pull: (
            NEXT_LABEL not in pull.labels,
            pull.draft or not is_refused(pull),
            not pull.reviewed_commits,
            pull.number,
        ),
    )


def announced_wait(body: str) -> timedelta | None:
    """Returns the wait CodeRabbit's comment names, up to LONGEST_WAIT, or None without one."""
    found = AVAILABLE.search(body)
    amounts = AMOUNT.findall(found.group(1)) if found else []
    if not amounts:
        return None
    wait = sum((timedelta(**{f"{unit}s": int(count)}) for count, unit in amounts), timedelta())
    return min(wait, LONGEST_WAIT)


def is_request(comment: dict[str, Any]) -> bool:
    """Whether the comment asks for a review, on a pull request and by someone who may."""
    return (
        (comment["body"] or "").strip() == ASK_COMMENT
        and comment["author_association"] in MEMBERS
        and "/pull/" in comment["html_url"]
    )


def free_from_comments(
    comments: list[dict[str, Any]], refused: set[int], skipped: dict[int, datetime]
) -> list[datetime]:
    """Returns the times the comments put the next turn off to.

    CodeRabbit's name the wait after a refusal. A person's or this script's request for a review
    counts as a turn just given, until CodeRabbit answers it. While the pull request it is on is
    among the refused ones, it counts for REVIEW_MINUTES: CodeRabbit may have refused again and
    named no wait, and asking every few minutes gets no review. A request CodeRabbit answered by
    skipping the review, at the time `skipped` gives for the pull request, used no turn. An
    outsider's request, or one on an issue, doesn't count.
    """
    times = []
    for comment in comments:
        login = (comment["user"] or {}).get("login")
        if login == CODERABBIT_LOGIN and (wait := announced_wait(comment["body"] or "")):
            # CodeRabbit writes the wait into the comment it keeps for the pull request, so the
            # wait counts from the comment's last change, not from when it was first written.
            times.append(datetime.fromisoformat(comment["updated_at"]) + wait)
        elif is_request(comment):
            number = int(comment["issue_url"].rpartition("/")[2])
            asked_at = datetime.fromisoformat(comment["created_at"])
            if number in skipped and skipped[number] >= asked_at:
                continue
            times.append(asked_at + timedelta(minutes=REVIEW_MINUTES if number in refused else START_MINUTES))
    return times


def free_from_checks(checks: list[Check], reviewed_at: datetime | None, now: datetime) -> datetime | None:
    """Returns when the turn CodeRabbit's check on a commit used is over, or None without one.

    A check that waits to start has no start time yet: its review counts from now. A skipped one
    used no turn, but it can stand in the place of a review's check, as when CodeRabbit is asked
    again for a commit it has reviewed. The turn then counts from that review, at reviewed_at.
    """
    check = coderabbit_check(checks)
    if check is None or check.title == REFUSED_TITLE:
        return None
    if check.conclusion == "skipped":
        return reviewed_at + timedelta(minutes=REVIEW_MINUTES) if reviewed_at else None
    if check.started_at is None:
        return None if check.status == "completed" else now + timedelta(minutes=REVIEW_MINUTES)
    return check.started_at + timedelta(minutes=REVIEW_MINUTES)


def review_is_due_since(repository: str, pull: Pull, now: datetime, call: GitHubCall) -> datetime | None:
    """Returns when CodeRabbit was last given cause to review the head, or None when unknown.

    That is when the pull request was marked ready or reopened, or when its head was pushed.
    GitHub keeps a time only for a forced push. For any other, the start of the head's first check
    stands for it; later checks and runs started again say nothing about the push. While every
    check still waits to start, the push was just now. A plain push to a commit another branch had
    checked before isn't seen: at worst CodeRabbit refuses a review, which then goes first in line.
    """
    events = read_pages(call, f"repos/{repository}/issues/{pull.number}/events?per_page=100")
    causes = {"ready_for_review", "reopened", "head_ref_force_pushed"}
    times = [datetime.fromisoformat(event["created_at"]) for event in events if event["event"] in causes]
    # GitHub runs no checks on a head that conflicts with main, so having none holds nothing.
    if pull.checks:
        times.append(min((check.started_at for check in pull.checks if check.started_at), default=now))
    return max(times, default=None)


def recent_pulls(repository: str, since: datetime, call: GitHubCall) -> Iterator[dict[str, Any]]:
    """Gives each pull request, open or closed, that changed since then."""
    page = 1
    while True:
        path = f"repos/{repository}/pulls?state=all&sort=updated&direction=desc&per_page=50&page={page}"
        listed = json.loads(call(["api", path]))
        recent = [pull for pull in listed if datetime.fromisoformat(pull["updated_at"]) >= since]
        yield from recent
        if not listed or len(recent) < len(listed):
            return
        page += 1


def turn_is_free_at(repository: str, pulls: list[Pull], now: datetime, call: GitHubCall) -> datetime:
    """Returns when the next review is included: now or earlier when the turn is free."""
    since = now - LOOK_BACK
    comments = read_pages(call, f"repos/{repository}/issues/comments?since={since:%Y-%m-%dT%H:%M:%SZ}&per_page=100")
    refused = {pull.number for pull in pulls if is_refused(pull)}
    times = [since]
    # When CodeRabbit skipped each pull request's head, also one that merged or left the line since.
    skipped: dict[int, datetime] = {}
    known = {pull.head: pull.checks for pull in pulls}
    for pull in recent_pulls(repository, since, call):
        # The head, and the commits CodeRabbit reviewed before a later push.
        reviews = read_pages(call, f"repos/{repository}/pulls/{pull['number']}/reviews?per_page=100")
        commits: dict[str, datetime | None] = {pull["head"]["sha"]: None}
        for review in reviews:
            # A person's review that isn't sent yet has no time.
            if not is_review(review):
                continue
            submitted_at = datetime.fromisoformat(review["submitted_at"])
            if submitted_at >= since:
                commits[review["commit_id"]] = submitted_at
        checks = {commit: known.get(commit) or read_checks(repository, commit, call) for commit in commits}
        found = [free_from_checks(checks[commit], reviewed_at, now) for commit, reviewed_at in commits.items()]
        times += [time for time in found if time]
        check = coderabbit_check(checks[pull["head"]["sha"]])
        if check and check.conclusion == "skipped" and check.started_at:
            skipped[pull["number"]] = check.started_at
    times += free_from_comments(comments, refused, skipped)
    for pull in pulls:
        check = coderabbit_check(pull.checks)
        if pull.draft or (check and check.conclusion != "skipped"):
            continue
        due_since = review_is_due_since(repository, pull, now, call)
        # A review skipped before that, such as while it was a draft, is no answer to it.
        if due_since and not (check and check.started_at and check.started_at >= due_since):
            times.append(due_since + timedelta(minutes=START_MINUTES))
    return max(times)


def conflict_reason(repository: str, number: int, call: GitHubCall) -> str:
    """Returns why the pull request may not merge cleanly into main, or "" when it does.

    GitHub works that out only when asked, and says "unknown" until it has: the next run asks again.
    """
    state = json.loads(call(["api", f"repos/{repository}/pulls/{number}"]))["mergeable_state"]
    return {"dirty": "it conflicts with main", "unknown": UNKNOWN_CONFLICT}.get(state, "")


def give_turn(repository: str, pull: Pull, call: GitHubCall) -> tuple[str, bool]:
    """Starts the review of the pull request, and returns what was done and if it has the turn."""
    now = json.loads(call(["api", f"repos/{repository}/pulls/{pull.number}"]))
    if now["head"]["sha"] != pull.head or now["draft"] != pull.draft or now["state"] != "open":
        return f"#{pull.number} changed while this ran, so the next look decides again.", False
    # The author may have taken it out of the line since it was read.
    labels = {label["name"] for label in now["labels"]}
    if HOLD_LABEL in labels or (pull.draft and IN_LINE_LABEL not in labels):
        return f"#{pull.number} left the line while this ran, so the next look decides again.", False
    url = f"https://github.com/{repository}/pull/{pull.number}"
    if pull.draft:
        call(["pr", "ready", url])
        done = f"#{pull.number} was marked ready: it has the turn."
    else:
        call(["api", "-X", "POST", f"repos/{repository}/issues/{pull.number}/comments", "-f", f"body={ASK_COMMENT}"])
        done = f"#{pull.number}: CodeRabbit was asked again for the review it refused."
    # The bots have been called from here on, so a call that fails is told and doesn't end this.
    failures = []
    if pull.draft:
        try:
            # A push that landed meanwhile must not reach the bots before its checks pass.
            head = json.loads(try_hard(call, ["api", f"repos/{repository}/pulls/{pull.number}"]))["head"]["sha"]
            if head != pull.head:
                # Tried once: after a lost answer, a second try could undo a person's own press.
                call(["pr", "ready", "--undo", url])
                return f"#{pull.number} is a draft again: {head[:7]} was pushed while it was marked ready.", False
        except TurnError as error:
            failures.append(f"Look whether a push landed meanwhile, and make it a draft again if one did. {error}")
    if NEXT_LABEL in pull.labels:
        try:
            # Tried once: after a lost answer, a second try could take off one put on since then.
            call(["api", "-X", "DELETE", f"repos/{repository}/issues/{pull.number}/labels/{NEXT_LABEL}"])
        except TurnError as error:
            failures.append(f"Look whether it still carries {NEXT_LABEL}, and take it off if so. {error}")
    return " ".join(["::warning::" + done, *failures]) if failures else done, True


def try_hard(call: GitHubCall, arguments: list[str]) -> str:
    """Makes a call up to CALL_TRIES times, and returns its answer.

    Raises:
        TurnError: every try failed.
    """
    for _ in range(CALL_TRIES - 1):
        with contextlib.suppress(TurnError):
            return call(arguments)
    return call(arguments)


def walk_line(
    repository: str, pulls: list[Pull], required_checks: list[str], call: GitHubCall
) -> tuple[list[str], Pull | None, bool]:
    """Returns what to say of each pull request in line, the next one, and if a conflict is open."""
    lines = []
    chosen = None
    unknown = False
    for pull in in_line(pulls):
        reason = waiting_reason(pull, required_checks) or conflict_reason(repository, pull.number, call)
        if reason:
            unknown = unknown or reason == UNKNOWN_CONFLICT
            lines.append(f"#{pull.number} is passed over: {reason}.")
            continue
        chosen = chosen or pull
        lines.append(f"#{pull.number} is {'next' if chosen is pull else 'in line'}.")
    return lines, chosen, unknown


def hand_out(repository: str, settings: Settings, now: datetime, call: GitHubCall, *, write: bool) -> Look:
    """Gives a free turn to the next pull request, and returns the line as it stands."""
    listed = read_pages(call, f"repos/{repository}/pulls?state=open&per_page=100")
    pulls = [
        read_pull(repository, pull, call)
        for pull in listed
        # An unfinished draft is neither in line nor under review, so it isn't read.
        if can_be_in_line(pull, repository)
        and (not pull["draft"] or any(label["name"] == IN_LINE_LABEL for label in pull["labels"]))
    ]
    soon = now + timedelta(minutes=SOON_MINUTES)
    lines, chosen, unknown = walk_line(repository, pulls, settings.required_checks, call)
    if chosen is None:
        return Look([*lines, "No pull request can take a turn now."], soon if unknown else None)
    free_at = turn_is_free_at(repository, pulls, now, call)
    if free_at > now:
        again_at = min(free_at, now + timedelta(minutes=LOOK_MINUTES))
        return Look([*lines, f"The next turn is free at {free_at:%H:%M} UTC."], again_at)
    if not write:
        return Look([*lines, f"The turn is free: #{chosen.number} would get it."])
    done, gave = give_turn(repository, chosen, call)
    # After a turn, by then CodeRabbit's check shows whether it took it or refused it.
    after_turn = now + timedelta(minutes=START_MINUTES + SOON_MINUTES)
    return Look([*lines, done], after_turn if gave else soon, gave)


def wait_for_turns(look: Callable[[datetime], Look], clock: Clock, report: Callable[[list[str]], None]) -> None:
    """Looks at the line again and again while a pull request in it waits for time alone.

    Raises:
        TurnError: the last look before the limit failed.
    """
    ends_at = clock.now() + WAIT_LIMIT
    told: list[str] = []
    gave = False
    while True:
        failure = None
        try:
            lines, again_at, gave = look(clock.now())
        except TurnError as error:
            failure = error
            # `gave` stays as it was: a look after a turn is still owed when it fails.
            lines, again_at = [f"This look failed: {error}"], clock.now() + timedelta(minutes=SOON_MINUTES)
        # A long wait finds the same line many times, and says it once.
        if lines != told:
            report(lines)
            told = lines
        if again_at is None:
            return
        if again_at > ends_at + (LATE_LIMIT if gave else timedelta()):
            if failure:
                raise failure
            report(["::warning::This run has waited as long as it may. The next run goes on with the line."])
            return
        clock.sleep(max((again_at - clock.now()).total_seconds(), 1))


# The rest is the self-check: a stand-in for GitHub with a few pull requests, and its cases.

NOW = datetime(2026, 12, 25, 12, 0, tzinfo=UTC)
CASE_REPOSITORY = "owner/repo"
ISSUE_PAGE = f"https://github.com/{CASE_REPOSITORY}/issues"
CASE_SETTINGS = Settings(["Fast checks"], turns=True)


def check_run(name: str, conclusion: str = "success", *, app: str = "github-actions", **more: str) -> dict[str, Any]:
    """A check run as GitHub's API gives it, started an hour and a half before NOW unless said."""
    return {
        "id": int(more.get("id", "1")),
        "name": name,
        "app": {"slug": app, "id": ACTIONS_APP_ID if app == "github-actions" else 1},
        "status": "completed" if conclusion else "in_progress",
        "conclusion": conclusion or None,
        "output": {"title": more.get("title", "Finished")},
        "started_at": more.get("started_at", "2026-12-25T10:30:00Z") or None,
    }


def rabbit_run(started_at: str, title: str = "Finished") -> dict[str, Any]:
    """CodeRabbit's own check run."""
    return check_run(CODERABBIT_CHECK, app=CODERABBIT_APP, started_at=started_at, title=title)


class StandIn:
    """Stands in for GitHub in the self-check, and keeps the writes it was asked for.

    A pull request is added with `add`. `moves_to` is the head a pull request gets when it is
    marked ready, as when a push lands at that moment. `relabels_to` are the labels the first pull
    request gets once the line has been read. `settings` is main's settings file. Once a write
    was made, the next `failures` calls whose text holds `failing` fail.
    """

    def __init__(self) -> None:
        self.pulls: list[dict[str, Any]] = []
        self.later: list[dict[str, Any]] = []
        self.runs: dict[str, list[dict[str, Any]]] = {}
        self.reviews: dict[int, list[dict[str, Any]]] = {}
        self.events: dict[int, list[dict[str, Any]]] = {}
        self.comments: list[dict[str, Any]] = []
        self.moves_to = ""
        self.relabels_to: tuple[str, ...] | None = None
        self.settings = 'required_checks = ["Fast checks"]\nturns = true\n'
        self.failing = ""
        self.failures = 0
        self.writes: list[str] = []

    def add(self, number: int, *labels: str, runs: list[dict[str, Any]] | None = None, **more: object) -> None:
        """Adds an open draft in line whose head passed its checks, changed as said."""
        head = f"head{number}"
        self.runs[head] = [check_run("Fast checks")] if runs is None else runs
        self.pulls.append(
            {
                "number": number,
                "state": "open",
                "draft": True,
                "labels": [{"name": name} for name in (labels or (IN_LINE_LABEL,))],
                "head": {"sha": head, "repo": {"full_name": CASE_REPOSITORY}},
                "base": {"ref": "main", "repo": {"default_branch": "main"}},
                "user": {"login": "author"},
                "author_association": "OWNER",
                "updated_at": "2026-12-25T11:59:00Z",
                "mergeable_state": "blocked",
                **more,
            }
        )

    def review(
        self, number: int, commit: str, submitted_at: str | None, login: str = CODERABBIT_LOGIN, **fields: str
    ) -> None:
        """Adds a review that comments, by CodeRabbit unless another login or fields are given."""
        told = {"commit_id": commit, "submitted_at": submitted_at, "state": "COMMENTED", "body": "Findings."}
        found = {**told, "user": {"login": login}, **fields}
        self.reviews.setdefault(number, []).append(found)

    def comment(self, login: str, body: str, written_at: str, number: int = 5, **fields: str) -> None:
        """Adds a comment to the pull request with the number, a member's unless fields differ."""
        times = {"created_at": written_at, "updated_at": written_at}
        url = f"https://api.github.com/repos/{CASE_REPOSITORY}/issues/{number}"
        page = f"https://github.com/{CASE_REPOSITORY}/pull/{number}#issuecomment-1"
        told = {"author_association": "MEMBER", "issue_url": url, "html_url": page, **times, **fields}
        self.comments.append({"user": {"login": login}, "body": body, **told})

    def __call__(self, arguments: list[str]) -> str:
        """Answers a read, and notes a write."""
        if self.writes and self.failures and self.failing in " ".join(arguments):
            self.failures -= 1
            raise TurnError("GitHub is down")
        if arguments[0] == "pr" or "-X" in arguments:
            self.writes.append(" ".join(arguments).replace(f"https://github.com/{CASE_REPOSITORY}/pull/", "#"))
            if self.moves_to and arguments[:2] == ["pr", "ready"]:
                self.pulls[0]["head"]["sha"] = self.moves_to
            return ""
        if arguments[-1].endswith(f"/contents/{SETTINGS_FILE}"):
            return self.settings
        path = arguments[-1].removeprefix(f"repos/{CASE_REPOSITORY}/").partition("?")[0]
        page = re.search(r"&page=(\d+)", arguments[-1])
        answer = self.answer(path.split("/"), int(page.group(1)) if page else 1)
        if since := re.search(r"since=([^&]+)", arguments[-1]):
            answer = [comment for comment in self.comments if comment["updated_at"] >= since.group(1)]
        return json.dumps([answer] if "--slurp" in arguments else answer)

    def answer(self, parts: list[str], page: int) -> object:
        """What GitHub gives for a path, split at its slashes. `later` is a list's second page."""
        match parts:
            case ["pulls"]:
                return self.pulls if page == 1 else self.later
            case ["pulls", number]:
                return next(pull for pull in self.pulls if pull["number"] == int(number))
            case ["pulls", number, "reviews"]:
                return self.reviews.get(int(number), [])
            case ["commits", commit, "check-runs"]:
                return {"check_runs": self.runs.get(commit, [])}
            case ["issues", "comments"]:
                # Read after the line is, and before the turn is given.
                if self.relabels_to is not None:
                    self.pulls[0]["labels"] = [{"name": name} for name in self.relabels_to]
                return self.comments
            case ["issues", number, "events"]:
                return self.events.get(int(number), [])
            case _:
                raise TurnError(f"The stand-in has no answer for {'/'.join(parts)}")


def outcome(hub: StandIn, *, write: bool = True) -> list[str]:
    """Hands out a turn in the stand-in, and returns the writes it made."""
    hand_out(CASE_REPOSITORY, CASE_SETTINGS, NOW, hub, write=write)
    return hub.writes


type Case = tuple[str, object, object]


def order_cases() -> list[Case]:
    """Who is next in line."""

    def next_of(*pulls: tuple[int, tuple[str, ...], dict[str, Any]], reviewed: int = 0) -> list[str]:
        hub = StandIn()
        for number, labels, more in pulls:
            hub.add(number, *labels, **more)
        if reviewed:
            hub.review(reviewed, "older", "2026-12-25T06:00:00Z")
        return outcome(hub)

    plain: tuple[int, tuple[str, ...], dict[str, Any]] = (5, (), {})
    refused = {"draft": False, "runs": [check_run("Fast checks"), rabbit_run("2026-12-25T10:00:00Z", REFUSED_TITLE)]}
    red = [check_run("Fast checks"), check_run("Unit tests", "failure")]
    # The newer run of a check has the higher id, wherever it stands in GitHub's list.
    skipped_then_passed = [check_run("Fast checks", id="8"), check_run("Fast checks", "skipped", id="7")]
    passed_then_skipped = [check_run("Fast checks", "skipped", id="8"), check_run("Fast checks", id="7")]
    passed_then_failed = [check_run("Fast checks", id="7"), check_run("Fast checks", "failure", id="8")]
    failed_then_passed = [
        check_run("Unit tests", id="8"),
        check_run("Unit tests", "failure", id="7"),
        check_run("Fast checks"),
    ]
    failed_then_skipped = [
        check_run("Unit tests", "skipped", id="8"),
        check_run("Unit tests", "failure", id="7"),
        check_run("Fast checks"),
    ]
    answered = StandIn()
    answered.add(7, **refused)
    answered.review(7, "head7", "2026-12-25T10:20:00Z")
    replied = StandIn()
    replied.add(7, **refused)
    replied.review(7, "head7", "2026-12-25T10:20:00Z", body="")
    approved = StandIn()
    approved.add(7, **refused)
    approved.review(7, "head7", "2026-12-25T10:20:00Z", state="APPROVED", body="")
    asked = [f"api -X POST repos/owner/repo/issues/7/comments -f body={ASK_COMMENT}"]
    return [
        ("the oldest finished draft goes first", next_of((8, (), {}), plain), ["pr ready #5"]),
        ("a second round goes before an older first one", next_of(plain, (8, (), {}), reviewed=8), ["pr ready #8"]),
        ("a refused review is asked for before a draft gets its turn", next_of(plain, (7, (), refused)), asked),
        (
            "review-next goes first, and comes off",
            next_of(plain, (9, (IN_LINE_LABEL, NEXT_LABEL), {}), (7, (), refused)),
            ["pr ready #9", "api -X DELETE repos/owner/repo/issues/9/labels/review-next"],
        ),
        ("a draft without the label isn't in line", next_of((4, ("fix",), {}), plain), ["pr ready #5"]),
        ("a held one is passed over", next_of((4, (IN_LINE_LABEL, HOLD_LABEL), {}), plain), ["pr ready #5"]),
        ("a pass after a skipped run counts", next_of((4, (), {"runs": skipped_then_passed}), plain), ["pr ready #4"]),
        ("a skipped run hides no pass", next_of((4, (), {"runs": passed_then_skipped}), plain), ["pr ready #4"]),
        ("a failure after a pass counts", next_of((4, (), {"runs": passed_then_failed}), plain), ["pr ready #5"]),
        ("a pass after a failure counts", next_of((4, (), {"runs": failed_then_passed}), plain), ["pr ready #4"]),
        ("a skipped run hides no failure", next_of((4, (), {"runs": failed_then_skipped}), plain), ["pr ready #5"]),
        ("a failed check passes one over", next_of((4, (), {"runs": red}), plain), ["pr ready #5"]),
        ("a missing check passes one over", next_of((4, (), {"runs": []}), plain), ["pr ready #5"]),
        (
            "a running check passes one over",
            next_of((4, (), {"runs": [check_run("Fast checks", "")]}), plain),
            ["pr ready #5"],
        ),
        (
            "another app's check of the same name doesn't count",
            next_of((4, (), {"runs": [check_run("Fast checks", app="other")]}), plain),
            ["pr ready #5"],
        ),
        ("a conflict passes one over", next_of((4, (), {"mergeable_state": "dirty"}), plain), ["pr ready #5"]),
        ("so does an unknown answer", next_of((4, (), {"mergeable_state": "unknown"}), plain), ["pr ready #5"]),
        (
            "one into another branch is left alone",
            next_of((4, (), {"base": {"ref": "release", "repo": {"default_branch": "main"}}}), plain),
            ["pr ready #5"],
        ),
        ("a fork's is left alone", next_of((4, (), {"head": {"sha": "head4", "repo": None}}), plain), ["pr ready #5"]),
        ("Dependabot's is left alone", next_of((4, (), {"user": {"login": DEPENDABOT}}), plain), ["pr ready #5"]),
        ("an outsider's is left alone", next_of((4, (), {"author_association": "NONE"}), plain), ["pr ready #5"]),
        ("a refused one reviewed since isn't in line", outcome(answered), []),
        ("nor is one approved since, with no words", outcome(approved), []),
        ("one CodeRabbit only answered in a thread stays in line", outcome(replied), asked),
        ("one ready for review already isn't in line", next_of((4, (), {"draft": False})), []),
        ("with nobody in line nothing happens", next_of(), []),
    ]


def waits(prepare: Callable[[StandIn], None]) -> bool:
    """Says whether pull request 5, in line, waits for its turn in the stand-in as prepared."""
    hub = StandIn()
    hub.add(5)
    prepare(hub)
    return not outcome(hub)


def turn_cases() -> list[Case]:
    """When the turn is free. Pull request 5 waits for it in each."""

    def under_review(started_at: str) -> Callable[[StandIn], None]:
        runs = [check_run("Fast checks"), rabbit_run(started_at)]
        return lambda hub: hub.add(3, "fix", draft=False, runs=runs)

    def queued(hub: StandIn) -> None:
        hub.add(3, "fix", draft=False, runs=[check_run(CODERABBIT_CHECK, "", app=CODERABBIT_APP, started_at="")])

    def on_a_later_page(hub: StandIn) -> None:
        under_review("2026-12-25T11:30:00Z")(hub)
        merged = hub.pulls.pop()
        hub.later = [{**merged, "state": "closed"}, {**merged, "updated_at": "2026-12-24T12:00:00Z"}]

    def earlier_commit(started_at: str) -> Callable[[StandIn], None]:
        def prepare(hub: StandIn) -> None:
            hub.runs["older"] = [rabbit_run(started_at)]
            hub.review(5, "older", "2026-12-25T11:20:00Z")

        return prepare

    def said(login: str, body: str, written_at: str, **fields: str) -> Callable[[StandIn], None]:
        return lambda hub: hub.comment(login, body, written_at, 5, **fields)

    def asked(**fields: str) -> Callable[[StandIn], None]:
        return said("author", ASK_COMMENT, "2026-12-25T11:57:00Z", **fields)

    refusal = "Your next included review will be available in 57 minutes."
    note = "> **Next included review available in 1 hour and 20 minutes.**"
    return [
        ("a review an hour ago has freed the turn", waits(under_review("2026-12-25T11:00:00Z")), False),
        ("a review 59 minutes ago holds it", waits(under_review("2026-12-25T11:01:00Z")), True),
        ("a review that waits to start holds it", waits(queued), True),
        ("a check that ended without starting doesn't", waits(under_review("")), False),
        ("a review of a merged one further down the list holds it", waits(on_a_later_page), True),
        ("a review of an earlier commit holds it", waits(earlier_commit("2026-12-25T11:15:00Z")), True),
        ("CodeRabbit's wait holds it", waits(said(CODERABBIT_LOGIN, refusal, "2026-12-25T11:10:00Z")), True),
        (
            "CodeRabbit's wait that is over doesn't",
            waits(said(CODERABBIT_LOGIN, refusal, "2026-12-25T11:03:00Z")),
            False,
        ),
        (
            "a wait of hours and minutes is read whole",
            waits(said(CODERABBIT_LOGIN, note, "2026-12-25T10:45:00Z")),
            True,
        ),
        (
            "another person's words about a wait don't count",
            waits(said("author", refusal, "2026-12-25T11:59:00Z")),
            False,
        ),
        ("a review just asked for holds it", waits(asked()), True),
        ("one a collaborator asked for holds it", waits(asked(author_association="COLLABORATOR")), True),
        ("one an outsider asked for doesn't", waits(asked(author_association="NONE")), False),
        ("nor does a past contributor's", waits(asked(author_association="CONTRIBUTOR")), False),
        ("one asked for on an issue doesn't", waits(asked(html_url=f"{ISSUE_PAGE}/5#issuecomment-1")), False),
        ("one asked for long ago doesn't", waits(said("author", ASK_COMMENT, "2026-12-25T11:50:00Z")), False),
    ]


def pushed(at_time: str) -> Callable[[StandIn], None]:
    """A push to a ready pull request, with a check that started later too."""
    later = "2026-12-25T11:59:00Z" if at_time else ""
    runs = [check_run("Later", started_at=later), check_run("Fast checks", started_at=at_time)]
    return lambda hub: hub.add(3, "fix", draft=False, runs=runs)


def forced(hub: StandIn) -> None:
    """A forced push back to a commit whose checks ran long before."""
    pushed("2026-12-25T10:00:00Z")(hub)
    hub.events[3] = [{"event": "head_ref_force_pushed", "created_at": "2026-12-25T11:57:00Z"}]


def unsent_review(hub: StandIn) -> None:
    """A person's review they haven't sent yet, on a pull request that holds nothing."""
    pushed("2026-12-25T11:50:00Z")(hub)
    hub.review(3, "head3", None, "author")


def marked_after_skip(hub: StandIn) -> None:
    """A pull request marked ready after CodeRabbit skipped it as a draft."""
    run = check_run(CODERABBIT_CHECK, "skipped", app=CODERABBIT_APP, started_at="2026-12-25T11:50:00Z")
    hub.add(3, "fix", draft=False, runs=[run])
    hub.events[3] = [{"event": "ready_for_review", "created_at": "2026-12-25T11:57:00Z"}]


def asked_and_skipped(at_time: str, *, merged: bool = False) -> Callable[[StandIn], None]:
    """A review asked for at that time, on a commit whose review CodeRabbit skipped at 11:57."""

    def prepare(hub: StandIn) -> None:
        run = check_run(CODERABBIT_CHECK, "skipped", app=CODERABBIT_APP, started_at="2026-12-25T11:57:00Z")
        hub.add(3, "fix", draft=False, runs=[run])
        hub.comment("author", ASK_COMMENT, at_time, 3)
        if merged:
            pull = hub.pulls.pop()
            # The list ends at one that hasn't changed for long.
            hub.later = [{**pull, "state": "closed"}, {**pull, "updated_at": "2026-12-24T12:00:00Z"}]

    return prepare


def start_cases() -> list[Case]:
    """When a review that was just given cause to start, or never ran, holds the turn."""

    def marked(at_time: str, event: str = "ready_for_review") -> Callable[[StandIn], None]:
        def prepare(hub: StandIn) -> None:
            hub.add(3, "fix", draft=False)
            hub.events[3] = [{"event": event, "created_at": at_time}, {"event": "labeled"}]

        return prepare

    def skipped(reviewed_at: str = "", body: str = "Findings.") -> Callable[[StandIn], None]:
        def prepare(hub: StandIn) -> None:
            run = check_run(CODERABBIT_CHECK, "skipped", app=CODERABBIT_APP, started_at="2026-12-25T11:57:00Z")
            hub.add(3, "fix", draft=False, runs=[run])
            if reviewed_at:
                hub.review(3, "head3", reviewed_at, body=body)

        return prepare

    def refused_and_asked(at_time: str) -> Callable[[StandIn], None]:
        def prepare(hub: StandIn) -> None:
            runs = [check_run("Fast checks"), rabbit_run("2026-12-25T10:00:00Z", REFUSED_TITLE)]
            hub.add(3, "fix", draft=False, runs=runs)
            hub.comment("author", ASK_COMMENT, at_time, 3)

        return prepare

    return [
        ("one just marked ready holds it", waits(marked("2026-12-25T11:57:00Z")), True),
        ("one CodeRabbit never started on frees it", waits(marked("2026-12-25T11:50:00Z")), False),
        ("one just reopened holds it", waits(marked("2026-12-25T11:57:00Z", "reopened")), True),
        ("a forced push to a commit checked before holds it", waits(forced), True),
        ("a push to a ready one holds it", waits(pushed("2026-12-25T11:57:00Z")), True),
        ("a push whose checks wait to start holds it", waits(pushed("")), True),
        ("a push it never started on frees it", waits(pushed("2026-12-25T11:50:00Z")), False),
        ("one without any check doesn't hold it", waits(lambda hub: hub.add(3, "fix", draft=False, runs=[])), False),
        ("a skipped review doesn't hold it", waits(skipped()), False),
        ("one skipped before it was marked ready does", waits(marked_after_skip), True),
        ("one skipped after a review does", waits(skipped("2026-12-25T11:15:00Z")), True),
        ("one skipped after an answer in a thread doesn't", waits(skipped("2026-12-25T11:15:00Z", "")), False),
        ("a person's review that isn't sent yet doesn't", waits(unsent_review), False),
        ("a refused one asked for within the hour holds it", waits(refused_and_asked("2026-12-25T11:01:00Z")), True),
        ("one asked for and then skipped frees it", waits(asked_and_skipped("2026-12-25T11:56:00Z")), False),
        ("so does one that merged since", waits(asked_and_skipped("2026-12-25T11:56:00Z", merged=True)), False),
        ("one skipped before it was asked for holds it", waits(asked_and_skipped("2026-12-25T11:58:00Z")), True),
        ("one asked for an hour ago is asked for again", waits(refused_and_asked("2026-12-25T11:00:00Z")), False),
    ]


def other_cases() -> list[Case]:
    """The settings, a push that lands meanwhile, and a dry run."""

    def settings_of(text: str) -> object:
        try:
            return read_settings(text)
        except TurnError:
            return "refused"

    def moved() -> list[str]:
        hub = StandIn()
        hub.add(5)
        hub.moves_to = "newer"
        return outcome(hub)

    def relabeled(*labels: str, ready: bool = False) -> list[str]:
        hub = StandIn()
        if ready:
            runs = [check_run("Fast checks"), rabbit_run("2026-12-25T10:00:00Z", REFUSED_TITLE)]
            hub.add(5, draft=False, runs=runs)
        else:
            hub.add(5)
        hub.relabels_to = labels
        return outcome(hub)

    def looked() -> list[str]:
        hub = StandIn()
        hub.add(5)
        return outcome(hub, write=False)

    def hanging() -> str:
        try:
            return run_gh(["5"], program="sleep", seconds=0.05)
        except TurnError as error:
            return str(error)

    checks = 'required_checks = ["Fast checks"]\n'
    return [
        ("turns are off unless set", settings_of(checks), Settings(["Fast checks"], turns=False)),
        ("turns can be set", settings_of(checks + "turns = true"), CASE_SETTINGS),
        ("turns that aren't true or false are refused", settings_of(checks + 'turns = "yes"'), "refused"),
        ("settings without checks are refused", settings_of("turns = true"), "refused"),
        ("broken settings are refused", settings_of("turns ="), "refused"),
        ("a push while it is marked ready undoes it", moved(), ["pr ready #5", "pr ready --undo #5"]),
        ("a hold added meanwhile stops the turn", relabeled(IN_LINE_LABEL, HOLD_LABEL), []),
        ("a hold added to a refused one stops it too", relabeled(HOLD_LABEL, ready=True), []),
        ("a draft whose label came off meanwhile gets no turn", relabeled("fix"), []),
        ("another label added meanwhile changes nothing", relabeled(IN_LINE_LABEL, "fix"), ["pr ready #5"]),
        ("a dry run changes nothing", looked(), []),
        ("a call that hangs is given up", hanging(), "gh 5 took longer than 0.05 seconds"),
    ]


def waited(
    hub: StandIn, *changes: tuple[int, Callable[[StandIn], None]], failing: Collection[int] = ()
) -> tuple[object, ...]:
    """Runs a waiting run on the stand-in, without the wait.

    Each change happens once that many minutes have passed. The looks `failing` numbers fail.
    Returns the writes, the minutes the run took, and how it ended.
    """
    time_now = NOW
    left = list(changes)
    looks = 0
    said: list[str] = []

    def sleep(seconds: float) -> None:
        nonlocal time_now
        time_now += timedelta(seconds=seconds)
        while left and time_now >= NOW + timedelta(minutes=left[0][0]):
            left.pop(0)[1](hub)

    def look(now: datetime) -> Look:
        nonlocal looks
        looks += 1
        if looks in failing:
            raise TurnError("GitHub is down")
        return look_again(CASE_REPOSITORY, now, hub)

    ended = "done"
    try:
        wait_for_turns(look, Clock(lambda: time_now, sleep), said.extend)
    except TurnError:
        ended = "failed"
    if any(line.startswith("::warning::") for line in said):
        ended = "limit"
    return hub.writes, round((time_now - NOW).total_seconds() / 60), ended


def line_of(*numbers: int, reviewed_at: str = "") -> StandIn:
    """Drafts in line, and a ready pull request whose review started at reviewed_at."""
    hub = StandIn()
    for number in numbers:
        hub.add(number)
    if reviewed_at:
        hub.add(1, draft=False, runs=[check_run("Fast checks"), rabbit_run(reviewed_at)])
    return hub


def taken(number: int, started_at: str, title: str = "Finished") -> Callable[[StandIn], None]:
    """CodeRabbit answers the turn: the pull request is ready, and its check started then."""

    def change(hub: StandIn) -> None:
        pull = next(pull for pull in hub.pulls if pull["number"] == number)
        pull.update(draft=False, updated_at=started_at)
        hub.runs[f"head{number}"] = [check_run("Fast checks"), rabbit_run(started_at, title)]

    return change


def held(hub: StandIn) -> None:
    """Puts `hold` on the first pull request."""
    hub.pulls[0]["labels"] = [{"name": IN_LINE_LABEL}, {"name": HOLD_LABEL}]


def after_turn_cases() -> list[Case]:
    """What happens once a review has started, also when calls fail."""

    def given(failing: str = "", failures: int = 0, moves_to: str = "", *, refused: bool = False) -> tuple[object, ...]:
        """Returns the writes, whether the turn counts as given, and what the run warns of."""
        hub = StandIn()
        runs = [check_run("Fast checks")]
        if refused:
            runs.append(rabbit_run("2026-12-25T10:00:00Z", REFUSED_TITLE))
        hub.add(5, IN_LINE_LABEL, NEXT_LABEL, draft=not refused, runs=runs)
        hub.failing, hub.failures, hub.moves_to = failing, failures, moves_to
        lines, _, gave = hand_out(CASE_REPOSITORY, CASE_SETTINGS, NOW, hub, write=True)
        told = lines[-1] if lines[-1].startswith("::warning::") else ""
        return hub.writes, gave, [about for about in ("a push landed", NEXT_LABEL) if about in told]

    ready = "pr ready #5"
    undo = "pr ready --undo #5"
    asked = f"api -X POST repos/owner/repo/issues/5/comments -f body={ASK_COMMENT}"
    label_off = f"api -X DELETE repos/owner/repo/issues/5/labels/{NEXT_LABEL}"
    some = CALL_TRIES - 1
    return [
        ("review-next comes off", given(), ([ready, label_off], True, [])),
        (
            "one that may still be on is warned about, and not tried twice",
            given("DELETE", 1),
            ([ready], True, [NEXT_LABEL]),
        ),
        ("asking again takes it off too", given(refused=True), ([asked, label_off], True, [])),
        ("a push is seen at a later try", given("pulls/5", some, "newer"), ([ready, undo], False, [])),
        (
            "a push that can't be looked for is warned about",
            given("pulls/5", CALL_TRIES),
            ([ready, label_off], True, ["a push landed"]),
        ),
        (
            "a draft that may not have come back is warned about, and not tried twice",
            given("--undo", 1, "newer"),
            ([ready, label_off], True, ["a push landed"]),
        ),
    ]


def wait_cases() -> list[Case]:
    """What a run that waits does as time passes."""
    unknown = StandIn()
    unknown.add(5, mergeable_state="unknown")
    red = StandIn()
    red.add(5, runs=[check_run("Fast checks", "failure")])
    busy = line_of(5)
    busy.comment(CODERABBIT_LOGIN, "Next included review available in 9 hours", "2026-12-25T12:00:00Z")
    long = waited(busy, (241, taken(5, "2026-12-25T16:01:00Z")))
    # A review that started 35 minutes before NOW: the next turn is free 25 minutes on.
    before = "2026-12-25T11:25:00Z"
    asked = f"api -X POST repos/owner/repo/issues/5/comments -f body={ASK_COMMENT}"

    def turned_off(hub: StandIn) -> None:
        hub.settings = 'required_checks = ["Fast checks"]\n'

    def stricter(hub: StandIn) -> None:
        hub.settings = 'required_checks = ["Fast checks", "Unit tests"]\nturns = true\n'

    def conflicting(hub: StandIn) -> None:
        hub.pulls[0]["mergeable_state"] = "dirty"

    one = waited(line_of(5, reviewed_at=before), (26, taken(5, "2026-12-25T12:26:00Z")))
    two = waited(
        line_of(5, 6, reviewed_at=before),
        (26, taken(5, "2026-12-25T12:26:00Z")),
        (87, taken(6, "2026-12-25T13:27:00Z")),
    )
    refused = waited(
        line_of(5), (1, taken(5, "2026-12-25T12:01:00Z", REFUSED_TITLE)), (7, taken(5, "2026-12-25T12:07:00Z"))
    )
    leaving = line_of(5, 6)
    leaving.relabels_to = ("fix",)
    left = waited(leaving, (2, taken(6, "2026-12-25T12:02:00Z")))
    outage = waited(line_of(5), (181, taken(5, "2026-12-25T15:01:00Z")), failing=range(1, 181))
    ended = waited(line_of(5), failing=range(1, 1000))

    def late_line() -> StandIn:
        """Gives the turn four minutes before the limit, so its second look comes after it."""
        hub = line_of(5)
        hub.comment(CODERABBIT_LOGIN, "Next included review available in 4 hours", "2026-12-25T12:56:00Z")
        return hub

    late_outage = waited(late_line(), failing=range(32, 1000))
    late = waited(
        late_line(),
        (297, taken(5, "2026-12-25T16:57:00Z", REFUSED_TITLE)),
        (304, lambda hub: hub.comment("author", ASK_COMMENT, "2026-12-25T17:03:00Z")),
        failing=(32,),
    )

    down = waited(line_of(5), (3, taken(5, "2026-12-25T12:03:00Z")), failing=(1, 2))
    return [
        # The turn comes at minute 25, and the look 6 minutes later finds no one in line.
        ("a draft gets its turn once the time comes", one, (["pr ready #5"], 31, "done")),
        ("the next in line gets the turn after that one", two, (["pr ready #5", "pr ready #6"], 92, "done")),
        ("a turn CodeRabbit refused is asked for again", refused, (["pr ready #5", asked], 12, "done")),
        ("a hold added meanwhile stops it", waited(line_of(5, reviewed_at=before), (12, held)), ([], 20, "done")),
        (
            "turns turned off meanwhile end it",
            waited(line_of(5, reviewed_at=before), (12, turned_off)),
            ([], 20, "done"),
        ),
        ("a check required meanwhile counts", waited(line_of(5, reviewed_at=before), (12, stricter)), ([], 20, "done")),
        ("no one in line ends the run at once", waited(line_of()), ([], 0, "done")),
        ("a failed check is nothing to wait for", waited(red), ([], 0, "done")),
        ("an unknown conflict is looked at again soon", waited(unknown, (1, conflicting)), ([], 1, "done")),
        ("a wait of many hours is believed for four", long, (["pr ready #5"], 246, "done")),
        ("a look that failed is tried again", down, (["pr ready #5"], 8, "done")),
        ("an outage of three hours only delays the turn", outage, (["pr ready #5"], 186, "done")),
        ("an outage until the limit ends the run as failed", ended, ([], 300, "failed")),
        ("one after a late turn does too, half an hour later", late_outage, (["pr ready #5"], 330, "failed")),
        ("one that leaves the line passes the turn on soon", left, (["pr ready #6"], 7, "done")),
        (
            "a turn at the limit gets its second look, also after a failed one",
            late,
            (["pr ready #5", asked], 309, "limit"),
        ),
    ]


def self_check() -> int:
    """Runs the script's own cases and returns the exit status."""
    cases = [*order_cases(), *turn_cases(), *start_cases(), *wait_cases(), *after_turn_cases(), *other_cases()]
    failed = [f"{name}: expected {expected}, got {found}" for name, found, expected in cases if found != expected]
    for line in failed:
        print(f"::error::self-check: {line}", file=sys.stderr)
    print(f"review-turns self-check: {len(cases) - len(failed)} of {len(cases)} cases passed")
    return 1 if failed else 0


def read_environment() -> tuple[str, Settings]:
    """Returns the repository to work on and its settings.

    Raises:
        TurnError: the repository isn't named, or its settings can't be read.
    """
    repository = os.environ.get("GITHUB_REPOSITORY", "")
    if not re.fullmatch(r"[\w.-]+/[\w.-]+", repository):
        raise TurnError(f"GITHUB_REPOSITORY must be owner/name, not {repository!r}")
    try:
        return repository, read_settings(SETTINGS_FILE.read_text(encoding="utf-8"))
    except OSError as error:
        raise TurnError(f"{SETTINGS_FILE} can't be read: {error}") from error


def report(lines: list[str]) -> None:
    """Prints the lines at once, and adds them to the run's summary."""
    print("\n".join(lines), flush=True)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with Path(summary).open("a", encoding="utf-8") as output:
            output.write("".join(f"- {line.removeprefix('::warning::')}\n" for line in lines))


def read_main_settings(repository: str, call: GitHubCall) -> Settings:
    """Reads the settings as main has them now, since a run that waits outlives its checkout.

    Raises:
        TurnError: they can't be read.
    """
    path = f"repos/{repository}/contents/{SETTINGS_FILE}"
    return read_settings(call(["api", "-H", "Accept: application/vnd.github.raw+json", path]))


def look_again(repository: str, now: datetime, call: GitHubCall) -> Look:
    """Looks at the line under main's settings, and gives a free turn unless they turn that off."""
    settings = read_main_settings(repository, call)
    return hand_out(repository, settings, now, call, write=True) if settings.turns else Look([TURNS_OFF])


def main() -> int:
    """Hands out the turn, or runs the self-check, and returns the exit status."""
    arguments = sys.argv[1:]
    if arguments == ["--self-check"]:
        return self_check()
    if arguments not in ([], ["--dry-run"], ["--wait"]):
        told = " ".join(arguments)
        print(f"::error::review-turns.py takes --wait, --dry-run or --self-check, not {told}", file=sys.stderr)
        return 1
    dry_run = arguments == ["--dry-run"]
    try:
        repository, settings = read_environment()

        if not settings.turns and not dry_run:
            report([TURNS_OFF])
        elif arguments == ["--wait"]:
            wait_for_turns(
                lambda now: look_again(repository, now, run_gh), Clock(lambda: datetime.now(UTC), time.sleep), report
            )
        else:
            report(hand_out(repository, settings, datetime.now(UTC), run_gh, write=not dry_run).lines)
    except TurnError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
