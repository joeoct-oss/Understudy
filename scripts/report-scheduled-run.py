#!/usr/bin/env python3
#
#  report-scheduled-run.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Keeps one issue open while a scheduled run fails, since nobody watches a run at night.

It runs as the last job of the scheduled workflow and reads that run's other jobs:
- A job that failed or timed out, or was stopped after it started, opens the issue named by
  --title, or adds a comment to it when it is open already. The text names each such job with a
  link to it.
- When every job passed, an open issue gets a comment and is closed.
- A job GitHub never found a runner for proves nothing either way, so a run whose other jobs passed
  is lost: it still fails, and its summary names them, but it opens no issue the first time.
  Neither does a run in which no job ran, such as one whose jobs were all skipped.
- With --again-with, a lost run starts that workflow with its own id and attempt. The workflow
  waits and then runs this script with --start-again, which starts the jobs that didn't pass again
  and keeps the ones that did, unless one of the lost ones was tried since or the run is going
  again: then that later attempt reports itself. The run gets MAX_TRIES tries at most. Starting
  only the job that runs this script again is no try.
- Once its tries are used up, a lost run opens the issue, or adds a comment to it, when
  LOST_RUNS_TO_REPORT runs in a row were lost: by then nothing has checked the branch for days.
- A run changes no issue once a newer run of its workflow on its branch has ended and proved
  something, so starting an old run again can't close the issue of a newer failure or open one for
  a night that was fixed since. Any attempt of the newer run counts, since an earlier attempt may
  have changed the issue. A newer run that is still going, or only lacked runners, doesn't
  silence it.
- When this script couldn't reach GitHub, start its job again in the same run: the run's list
  still holds the other jobs' results.
- A job named with --gate only reports the others, so it is left out. Name the job this script
  runs in too: its pass says nothing about the run.

With --findings it reports what a run found instead, such as the mutants no test noticed: the file
holds the issue's text, and an empty one says there is nothing to report. It must be in the folder
the script runs in, so no other file can reach an issue by mistake. The issue is opened, or its
text replaced with no comment, since the same findings can stand for weeks, and it is closed once
there are none. The rule about a newer run holds here too, whatever that run found.

Only an issue the workflow's own token opened counts, so nobody else's issue with the same title
is commented on or closed.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/report-scheduled-run.py, so change it only in
engineering-standards. It needs Python 3.12 alone.

Usage: report-scheduled-run.py --title <issue title> [--gate <job name>]... [--again-with <file>]
       report-scheduled-run.py --title <issue title> --findings <file> [--gate <job name>]...
       report-scheduled-run.py --start-again <run id> --attempt <number>
       report-scheduled-run.py --self-check   runs the script's own cases, and exits
Environment: GITHUB_REPOSITORY (owner/name) and GITHUB_TOKEN with actions: read and issues: write,
or actions: write for --again-with and --start-again. All but --start-again also read
GITHUB_RUN_ID, GITHUB_RUN_ATTEMPT, GITHUB_REF_NAME and GITHUB_SERVER_URL, which Actions sets.
GITHUB_STEP_SUMMARY is optional.
"""

import argparse
import contextlib
import json
import os
import pathlib
import sys
import tempfile
import urllib.parse
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

PAGE_SIZE = 100
# The login of the issues a workflow's own token opens.
OPENED_BY = "github-actions[bot]"
# A lost run is started again until it has run this often: the first time and twice more.
MAX_TRIES = 3
# One lost run is GitHub short of machines for a day; two in a row leave the branch unchecked.
LOST_RUNS_TO_REPORT = 2
# The most runs the count of lost ones reads back, each with a call for its jobs.
RUNS_TO_COUNT = 14

type Json = dict[str, Any]
type Caller = Callable[[str, str, Json | None], Any]


class ReportError(Exception):
    """GitHub couldn't be read or written, or its answer isn't of the expected form."""


@dataclass(frozen=True)
class Run:
    """The run this script reports, its issue's title, and the jobs that only report others."""

    repo: str
    number: str
    attempt: int
    branch: str
    url: str
    title: str
    gates: frozenset[str]


@dataclass(frozen=True)
class Outcome:
    """What the finished jobs say: which failed, which never got a runner, and if any passed."""

    failed: list[Json]
    without_runner: list[Json]
    any_passed: bool

    @property
    def proves_something(self) -> bool:
        """Says whether a job failed, or the jobs ran and every one passed."""
        return bool(self.failed) or (self.any_passed and not self.without_runner)

    @property
    def is_lost(self) -> bool:
        """Says whether a missing runner is all that stopped it from proving something."""
        return bool(self.without_runner) and not self.failed

    @property
    def missing(self) -> str:
        """Returns the names of the jobs GitHub had no runner for."""
        return ", ".join(str(job.get("name")) for job in self.without_runner)


def call_api(method: str, path: str, body: Json | None) -> Any:  # noqa: ANN401 - any JSON value
    """Returns GitHub's JSON answer, or None for an answer with no text.

    Raises:
        ReportError: the call failed or its answer isn't JSON.
    """
    api = os.environ.get("GITHUB_API_URL", "https://api.github.com")
    if not api.startswith("https://"):
        raise ReportError(f"GITHUB_API_URL isn't HTTPS: {api}")
    request = urllib.request.Request(  # noqa: S310 - the scheme is checked above
        f"{api}{path}",
        method=method,
        data=None if body is None else json.dumps(body).encode(),
        headers={
            "Authorization": f"Bearer {os.environ.get('GITHUB_TOKEN', '')}",
            "Accept": "application/vnd.github+json",
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=20) as response:  # noqa: S310 - checked above
            answer = response.read()
        return json.loads(answer) if answer else None
    except (OSError, ValueError) as error:
        raise ReportError(f"{method} {path}: {error}") from error


def read_pages(call: Caller, path: str, key: str | None) -> list[Json]:
    """Returns every item of a paged list, held under the key or, with no key, the answer itself.

    Raises:
        ReportError: a page couldn't be read, or isn't such a list.
    """
    items: list[Json] = []
    page = 1
    while True:
        answer = call("GET", f"{path}&per_page={PAGE_SIZE}&page={page}", None)
        if key is not None:
            answer = answer.get(key) if isinstance(answer, dict) else None
        if not isinstance(answer, list):
            raise ReportError(f"{path}: the answer holds no list")
        items += answer
        if len(answer) < PAGE_SIZE:
            return items
        page += 1


def had_no_runner(job: Json) -> bool:
    """Says whether GitHub gave up on the job because it found no runner for it."""
    return job.get("conclusion") == "cancelled" and not job.get("runner_id") and not job.get("steps")


def read_outcome(jobs: list[Json], gates: frozenset[str]) -> Outcome:
    """Returns what the run's finished jobs say."""
    failed, without_runner = [], []
    any_passed = False
    for job in jobs:
        conclusion = job.get("conclusion")
        if job.get("name") in gates or conclusion in (None, "skipped", "neutral"):
            continue
        if conclusion == "success":
            any_passed = True
        elif had_no_runner(job):
            without_runner.append(job)
        else:
            failed.append(job)
    return Outcome(failed, without_runner, any_passed)


def failure_text(failed: list[Json], run_url: str) -> str:
    """Returns the issue's or comment's text for a run whose jobs failed."""
    lines = [f"- [{job.get('name')}]({job.get('html_url')}): {job.get('conclusion')}" for job in failed]
    listed = "\n".join(lines)
    return (
        f"These jobs didn't pass in [the scheduled run]({run_url}):\n\n{listed}\n\n"
        "The next scheduled run that passes closes this issue."
    )


def open_issue(call: Caller, repo: str, title: str) -> int | None:
    """Returns the number of the open issue an earlier run made, or None."""
    query = urllib.parse.urlencode({"state": "open", "creator": OPENED_BY})
    for issue in read_pages(call, f"/repos/{repo}/issues?{query}", None):
        if issue.get("title") == title and "pull_request" not in issue:
            return int(issue["number"])
    return None


def lost_text(outcome: Outcome, lost: int, run_url: str) -> str:
    """Returns the issue's or comment's text for the last of several lost runs in a row."""
    listed = "\n".join(f"- {job.get('name')}" for job in outcome.without_runner)
    return (
        f"GitHub had no machine for these jobs in [the scheduled run]({run_url}), on every try:\n\n{listed}\n\n"
        f"That makes {lost} scheduled runs in a row that proved nothing. Start the workflow by hand at a "
        "quieter hour to check the branch sooner. The next run that passes closes this issue."
    )


def open_or_comment(call: Caller, run: Run, text: str) -> str:
    """Opens the issue with the text, or adds the text to the open one; returns what was done."""
    number = open_issue(call, run.repo, run.title)
    if number is None:
        made = call("POST", f"/repos/{run.repo}/issues", {"title": run.title, "body": text})
        return f"Opened issue #{made['number']}."
    call("POST", f"/repos/{run.repo}/issues/{number}/comments", {"body": text})
    return f"Added this run to issue #{number}."


def close_issue(call: Caller, repo: str, number: int, reason: str) -> None:
    """Closes the issue with a comment that says why."""
    call("POST", f"/repos/{repo}/issues/{number}/comments", {"body": reason})
    call("PATCH", f"/repos/{repo}/issues/{number}", {"state": "closed", "state_reason": "completed"})


def update_issue(call: Caller, run: Run, outcome: Outcome) -> str:
    """Updates the issue after a run that proved something; returns what was done."""
    if outcome.failed:
        return open_or_comment(call, run, failure_text(outcome.failed, run.url))
    number = open_issue(call, run.repo, run.title)
    if number is None:
        return "Every job passed."
    close_issue(call, run.repo, number, f"Every job passed in [the scheduled run]({run.url}).")
    return f"Every job passed, so issue #{number} is closed."


def update_findings(call: Caller, run: Run, findings: str) -> str:
    """Opens, rewrites or closes the issue that holds the findings; returns what was done."""
    number = open_issue(call, run.repo, run.title)
    if findings.strip():
        if number is None:
            made = call("POST", f"/repos/{run.repo}/issues", {"title": run.title, "body": findings})
            return f"Opened issue #{made['number']}."
        call("PATCH", f"/repos/{run.repo}/issues/{number}", {"body": findings})
        return f"Issue #{number} holds this run's findings."
    if number is None:
        return "Nothing was found."
    close_issue(call, run.repo, number, f"[The scheduled run]({run.url}) found nothing.")
    return f"Nothing was found, so issue #{number} is closed."


def read_run(call: Caller, run: Run) -> Outcome:
    """Returns what the jobs of the run's latest attempt say, those kept from an earlier one too."""
    jobs = read_pages(call, f"/repos/{run.repo}/actions/runs/{run.number}/jobs?filter=latest", "jobs")
    return read_outcome(jobs, run.gates)


def jobs_by_attempt(call: Caller, repo: str, number: str) -> dict[int, list[Json]]:
    """Returns the jobs of each attempt of the run, those it only kept from the one before too."""
    attempts: dict[int, list[Json]] = {}
    for job in read_pages(call, f"/repos/{repo}/actions/runs/{number}/jobs?filter=all", "jobs"):
        attempts.setdefault(job.get("run_attempt", 1), []).append(job)
    return attempts


def lost_jobs(jobs: list[Json]) -> set[tuple[str, str]]:
    """Returns the name of each job GitHub had no runner for, with when it gave up on it.

    An attempt lists a job it only kept with a new id and a new start. When the job ended stays the
    same, so that tells a kept job from one that was tried again.
    """
    return {(str(job.get("name")), str(job.get("completed_at"))) for job in jobs if had_no_runner(job)}


def times_tried(call: Caller, run: Run) -> int:
    """Returns how many of the run's attempts looked for a runner and found none for a job.

    A job that only reports the others doesn't count, so starting it alone is no try.
    """
    tries, seen = 0, set[tuple[str, str]]()
    for _, jobs in sorted(jobs_by_attempt(call, run.repo, run.number).items()):
        lost = lost_jobs([job for job in jobs if job.get("name") not in run.gates])
        tries += bool(lost - seen)
        seen |= lost
    return tries


def read_attempts(call: Caller, run: Run, number: str) -> list[Outcome]:
    """Returns what each attempt of another run of the workflow says."""
    return [read_outcome(jobs, run.gates) for jobs in jobs_by_attempt(call, run.repo, number).values()]


def other_runs(call: Caller, run: Run, *, newer: bool) -> list[str]:
    """Returns the ended runs of the workflow on the branch on one side of this one, newest first.

    Raises:
        ReportError: the runs couldn't be read, or the answer isn't of the expected form.
    """
    this = call("GET", f"/repos/{run.repo}/actions/runs/{run.number}", None)
    try:
        side = f"{'>=' if newer else '<='}{this['created_at']}"
        query = urllib.parse.urlencode({"branch": this["head_branch"], "status": "completed", "created": side})
        path = f"/repos/{run.repo}/actions/workflows/{this['workflow_id']}/runs?{query}"
        ended = sorted(read_pages(call, path, "workflow_runs"), key=lambda other: -other["run_number"])
        return [
            str(other["id"])
            for other in ended
            if other["run_number"] != this["run_number"] and (other["run_number"] > this["run_number"]) == newer
        ]
    except (KeyError, TypeError) as error:
        raise ReportError(f"the workflow's runs: {error!r}") from error


def is_superseded(call: Caller, run: Run) -> bool:
    """Says whether a newer run of the workflow on the branch has ended and proved something."""
    return any(
        outcome.proves_something
        for number in other_runs(call, run, newer=True)
        for outcome in read_attempts(call, run, number)
    )


def lost_in_a_row(call: Caller, run: Run) -> int:
    """Returns how many runs were lost since one proved something, this one included."""
    lost = 1
    for number in other_runs(call, run, newer=False)[: RUNS_TO_COUNT - 1]:
        attempts = read_attempts(call, run, number)
        if any(outcome.proves_something for outcome in attempts):
            break
        # A run in which no job ran is no lost night, and doesn't end the row either.
        lost += any(outcome.is_lost for outcome in attempts)
    return lost


def settle_lost_run(call: Caller, run: Run, outcome: Outcome, again: str) -> str:
    """Has a lost run started again, or reports it once too many were lost; returns which."""
    reason = f"GitHub had no runner for {outcome.missing}, so this run proves nothing."
    if again and times_tried(call, run) < MAX_TRIES:
        inputs = {"run-id": run.number, "attempt": str(run.attempt)}
        call("POST", f"/repos/{run.repo}/actions/workflows/{again}/dispatches", {"ref": run.branch, "inputs": inputs})
        return f"{reason} {again} starts those jobs again later."
    lost = lost_in_a_row(call, run)
    if lost < LOST_RUNS_TO_REPORT:
        return f"{reason} No issue changed: {LOST_RUNS_TO_REPORT} such runs in a row open one."
    return f"{reason} {open_or_comment(call, run, lost_text(outcome, lost, run.url))}"


def settle_run(call: Caller, run: Run, again: str) -> str:
    """Updates the issue as the run's jobs ask, or has them started again; returns what was done."""
    outcome = read_run(call, run)
    if is_superseded(call, run):
        return "No issue changed: a newer run of this workflow speaks for the branch."
    if outcome.is_lost:
        return settle_lost_run(call, run, outcome, again)
    if not outcome.proves_something:
        return "No issue changed: no job ran, so this run proves nothing."
    return update_issue(call, run, outcome)


def settle_findings(call: Caller, run: Run, findings: str) -> str:
    """Updates the issue that holds the run's findings; returns what was done."""
    if is_superseded(call, run):
        return "No issue changed: a newer run of this workflow speaks for the branch."
    return update_findings(call, run, findings)


def start_again(call: Caller, repo: str, number: str, attempt: int) -> str:
    """Starts the run's jobs that didn't pass again, unless someone has; returns what was done.

    A later attempt alone doesn't tell, since starting only the run's report again makes one too.
    The jobs the given attempt lost do: each must still be lost, from that same try.

    Raises:
        ReportError: the run couldn't be read or started.
    """
    run = call("GET", f"/repos/{repo}/actions/runs/{number}", None)
    if not isinstance(run, dict) or "status" not in run:
        raise ReportError(f"run {number}: the answer isn't of the expected form")
    if run["status"] != "completed":
        return f"Run {number} is going again, and reports itself once it ends."
    attempts = jobs_by_attempt(call, repo, number)
    lost = lost_jobs(attempts.get(attempt, []))
    if not lost or lost != lost_jobs(attempts[max(attempts)]):
        return f"Run {number} was started again already."
    call("POST", f"/repos/{repo}/actions/runs/{number}/rerun-failed-jobs", None)
    return f"Started the jobs of run {number} that didn't pass again."


def this_run(title: str, gates: frozenset[str]) -> Run:
    """Returns the run this script runs in, from the environment."""
    repo, number = os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_RUN_ID"]
    return Run(
        repo=repo,
        number=number,
        attempt=int(os.environ["GITHUB_RUN_ATTEMPT"]),
        branch=os.environ["GITHUB_REF_NAME"],
        url=f"{os.environ['GITHUB_SERVER_URL']}/{repo}/actions/runs/{number}",
        title=title,
        gates=gates,
    )


def findings_text(path: pathlib.Path) -> str:
    """Returns what the findings file holds.

    Raises:
        ReportError: the file isn't in the working folder. What it holds goes into an issue, so a
            wrong path could publish a file nobody meant to.
    """
    working = pathlib.Path.cwd().resolve()
    file = path.resolve()
    if not file.is_relative_to(working):
        raise ReportError(f"{path} is not in the working folder {working}")
    return file.read_text(encoding="utf-8")


def act(arguments: argparse.Namespace) -> str:
    """Does what the command line asks for; returns what was done."""
    if arguments.start_again:
        return start_again(call_api, os.environ["GITHUB_REPOSITORY"], arguments.start_again, arguments.attempt)
    run = this_run(arguments.title, frozenset(arguments.gate))
    if arguments.findings:
        return settle_findings(call_api, run, findings_text(arguments.findings))
    return settle_run(call_api, run, arguments.again_with)


def report(arguments: argparse.Namespace) -> int:
    """Does what the command line asks for and says so; returns the exit status."""
    try:
        done = act(arguments)
    except (KeyError, OSError, ValueError, ReportError) as error:
        print(f"::error::The scheduled run couldn't be reported: {error}", file=sys.stderr)
        return 1
    print(done)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with pathlib.Path(summary).open("a", encoding="utf-8") as output:
            output.write(f"{done}\n")
    return 0


# The self-check's stand-ins.
TITLE = "Nightly checks fail"
OWN_ISSUE = {"number": 5, "title": TITLE, "user": {"login": OPENED_BY}}
PASSED = {"name": "Tests", "conclusion": "success", "runner_id": 1, "steps": [{}]}
FAILED = {"name": "Mac", "conclusion": "failure", "runner_id": 1, "steps": [{}], "html_url": "https://x/1"}
TIMED_OUT = FAILED | {"conclusion": "timed_out"}
STOPPED = FAILED | {"conclusion": "cancelled"}
NO_RUNNER = {"name": "Phone", "conclusion": "cancelled", "runner_id": 0, "steps": []}
SKIPPED = {"name": "Mac", "conclusion": "skipped", "runner_id": 0, "steps": []}
GATE = {"name": "Gate", "conclusion": "failure", "runner_id": 1, "steps": [{}]}
REPORTING = {"name": "Report", "conclusion": None, "runner_id": 1, "steps": [{}]}
REPORTED = REPORTING | {"conclusion": "success"}
GATES = frozenset({"Gate", "Report"})
AGAIN = "start-again.yml"
# Run 4 is the one under test in every case.
CREATED = "2026-12-04T02:30:00Z"

OPENS = ["POST /repos/owner/name/issues"]
COMMENTS = ["POST /repos/owner/name/issues/5/comments"]
REWRITES = ["PATCH /repos/owner/name/issues/5"]
CLOSES = [*COMMENTS, *REWRITES]
STARTS_AGAIN = [f"POST /repos/owner/name/actions/workflows/{AGAIN}/dispatches"]
RERUNS = ["POST /repos/owner/name/actions/runs/4/rerun-failed-jobs"]

type Runs = dict[int, list[Json]]


class StandIn:
    """Stands in for GitHub: it holds runs by number with their jobs, and notes each write."""

    def __init__(self, runs: Runs, issues: list[Json] | None = None, run: Json | None = None) -> None:
        """Holds the ended runs, run 4's jobs among them, the open issues and run 4's fields."""
        self.runs = runs
        self.run = run or {"workflow_id": 3, "head_branch": "main", "run_number": 4, "created_at": CREATED}
        self.issues = issues or []
        self.writes: list[str] = []
        self.bodies: list[Json] = []

    def __call__(self, method: str, path: str, body: Json | None) -> Any:  # noqa: ANN401 - any JSON value
        """Answers one call as GitHub does."""
        if method != "GET":
            self.writes.append(f"{method} {path}")
            self.bodies.append(body or {})
            return {"number": 9}
        if "/issues?" in path:
            creator = urllib.parse.parse_qs(path.partition("?")[2]).get("creator")
            return [issue for issue in self.issues if creator in (None, [issue["user"]["login"]])]
        if "/jobs?" in path:
            jobs = self.runs.get(int(path.split("/runs/")[1].split("/", maxsplit=1)[0]), [])
            latest = last_attempt(jobs) if "filter=latest" in path else None
            return {"jobs": [job for job in jobs if latest in (None, job.get("run_attempt", 1))]}
        if path.endswith("/runs/4"):
            return self.run
        return {"workflow_runs": self.listed(path)}

    def listed(self, path: str) -> list[Json]:
        """Returns the page of ended runs the query asks for, newest first."""
        query = urllib.parse.parse_qs(path.partition("?")[2])
        side = query["created"][0][:2]
        if query["status"] != ["completed"] or query["branch"] != ["main"] or side not in (">=", "<="):
            raise ReportError(f"{path} also lists runs that are still going, or another branch's")
        # The run itself is listed on both sides, as GitHub lists it.
        numbers = [number for number in self.runs if number == 4 or (number > 4) == (side == ">=")]
        start = (int(query["page"][0]) - 1) * PAGE_SIZE
        return [
            {"id": number, "run_number": number} for number in sorted(numbers, reverse=True)[start : start + PAGE_SIZE]
        ]


def last_attempt(jobs: list[Json]) -> int:
    """Returns the number of the latest attempt the jobs are of."""
    return max((job.get("run_attempt", 1) for job in jobs), default=1)


def tried(times: int, reported_again: int = 0) -> list[Json]:
    """Returns a lost run's jobs as GitHub lists them after so many tries.

    Args:
        times: how many times its jobs were started.
        reported_again: how many times the job that reports them was then started alone. Each of
            those attempts lists the other jobs anew, and only when they ended tells them from a
            new try.
    """
    return [
        job | {"run_attempt": attempt, "completed_at": f"2026-12-04T0{min(attempt, times)}:00:00Z"}
        for attempt in range(1, times + reported_again + 1)
        for job in (PASSED, NO_RUNNER, GATE)
    ]


def run_four(attempt: int = 1) -> Run:
    """Returns the run under test at the given attempt."""
    return Run("owner/name", "4", attempt, "main", "https://x/run", TITLE, GATES)


def writes_for(jobs: list[Json], issues: list[Json], other_runs: Runs, again: str) -> list[str]:
    """Returns the writes run 4 leads to when it has these jobs beside the other runs and issues."""
    call = StandIn({4: jobs} | other_runs, issues)
    settle_run(call, run_four(last_attempt(jobs)), again)
    return call.writes


def check_jobs() -> list[str]:
    """Returns the cases on a run's own jobs that don't hold."""
    other_title = OWN_ISSUE | {"title": "Another"}
    anothers = OWN_ISSUE | {"user": {"login": "someone"}}
    pull_request = OWN_ISSUE | {"pull_request": {}}
    cases: list[tuple[str, list[Json], list[Json], list[str]]] = [
        ("every job passed", [PASSED, REPORTING], [], []),
        ("every job passed, issue open", [PASSED, REPORTING], [OWN_ISSUE], CLOSES),
        ("a job failed", [PASSED, FAILED, GATE], [], OPENS),
        ("a job failed again", [FAILED, GATE], [OWN_ISSUE], COMMENTS),
        ("a job timed out", [TIMED_OUT, GATE], [], OPENS),
        ("a started job was stopped", [STOPPED, GATE], [], OPENS),
        ("only a runner was missing", [PASSED, NO_RUNNER, GATE], [], []),
        ("only a runner was missing, issue open", [NO_RUNNER, GATE], [OWN_ISSUE], []),
        ("every job was skipped, issue open", [SKIPPED, REPORTING], [OWN_ISSUE], []),
        ("a failure beside a missing runner", [FAILED, NO_RUNNER, GATE], [], OPENS),
        ("another issue open", [FAILED], [other_title], OPENS),
        ("a pull request with the title", [FAILED], [pull_request], OPENS),
        ("someone else's issue with the title", [FAILED], [anothers], OPENS),
        ("every job passed, someone else's issue open", [PASSED, REPORTING], [anothers], []),
    ]
    failures = [name for name, jobs, issues, expected in cases if writes_for(jobs, issues, {}, "") != expected]
    if "[Mac](https://x/1): failure" not in failure_text([FAILED], "https://x/run"):
        failures.append("the text names the failed job with its link")
    return failures


def check_lost_runs() -> list[str]:
    """Returns the cases on runs GitHub had no runner for that don't hold."""
    lost, last = tried(1), tried(3)
    same_name = [*tried(2), *(NO_RUNNER | {"run_attempt": 2, "completed_at": f"{hour}:30"} for hour in range(3))]
    lost_report = NO_RUNNER | {"name": "Report"}
    lost_reports = [
        *tried(1, 3),
        *(lost_report | {"run_attempt": attempt, "completed_at": f"{attempt}:30"} for attempt in (1, 2, 3)),
    ]
    cases: list[tuple[str, list[Json], Runs, str, list[str]]] = [
        ("a lost run is started again", lost, {}, AGAIN, STARTS_AGAIN),
        ("so is its second try, whatever was lost before it", tried(2), {3: lost}, AGAIN, STARTS_AGAIN),
        ("its third try isn't", last, {3: [PASSED]}, AGAIN, []),
        ("starting the report alone again uses up no try", tried(1, 3), {3: lost}, AGAIN, STARTS_AGAIN),
        ("nor does it give one", tried(3, 1), {3: [PASSED]}, AGAIN, []),
        ("two lost jobs of one name are one try", same_name, {3: lost}, AGAIN, STARTS_AGAIN),
        ("a report that found no runner itself is no try", lost_reports, {3: lost}, AGAIN, STARTS_AGAIN),
        ("a run with a failed job isn't", [FAILED, NO_RUNNER, GATE], {}, AGAIN, OPENS),
        ("a run that passed isn't", [PASSED, REPORTING], {}, AGAIN, []),
        ("a lost run behind a newer one that proved something isn't", lost, {5: [PASSED]}, AGAIN, []),
        ("two lost runs in a row are reported", last, {3: lost, 2: [PASSED]}, AGAIN, OPENS),
        ("they are without a workflow to start them again", lost, {3: lost}, "", OPENS),
        ("a run that proved something ends the row", last, {3: [PASSED], 2: lost}, AGAIN, []),
        ("a run that failed ends it too", last, {3: [FAILED, NO_RUNNER], 2: lost}, AGAIN, []),
        ("a run in which nothing ran doesn't", last, {3: [SKIPPED, REPORTED], 2: lost}, AGAIN, OPENS),
        ("nor does it count as lost", last, {3: [SKIPPED, REPORTED], 2: [PASSED]}, AGAIN, []),
        ("a run whose later try passed isn't lost", last, {3: [*lost, PASSED | {"run_attempt": 2}]}, AGAIN, []),
    ]
    failures = [
        name for name, jobs, others, again, expected in cases if writes_for(jobs, [], others, again) != expected
    ]
    if writes_for(last, [OWN_ISSUE], {3: lost}, AGAIN) != COMMENTS:
        failures.append("lost runs are added to the open issue")
    if writes_for([*lost, PASSED | {"run_attempt": 2}], [OWN_ISSUE], {}, AGAIN) != CLOSES:
        failures.append("a run is what its latest try says")
    call = StandIn({4: tried(2)})
    settle_run(call, run_four(2), AGAIN)
    if call.bodies != [{"ref": "main", "inputs": {"run-id": "4", "attempt": "2"}}]:
        failures.append("the workflow gets the run, its attempt and its branch")
    text = lost_text(read_outcome(lost, GATES), 2, "https://x/run")
    if "- Phone\n" not in text or "2 scheduled runs in a row" not in text or "Gate" in text:
        failures.append("the text names the jobs without a runner and counts the runs")
    return failures


def check_newer_runs() -> list[str]:
    """Returns the cases on a newer run of the workflow that don't hold."""
    cases: list[tuple[str, Runs, bool]] = [
        ("the newest run speaks", {3: [PASSED], 4: [FAILED, GATE]}, False),
        ("a run speaks while a newer one is still going", {}, False),
        ("an older run doesn't once a newer one passed", {4: [FAILED, GATE], 5: [PASSED]}, True),
        ("an older run doesn't once a newer one failed", {5: [FAILED, NO_RUNNER, GATE]}, True),
        ("a newer run that only lacked a runner changes nothing", {5: [PASSED, NO_RUNNER, GATE]}, False),
        ("a newer run that skipped every job changes nothing", {5: [SKIPPED, REPORTED]}, False),
        ("nor does one with no job", {5: []}, False),
        ("a run that proved something counts behind one that didn't", {6: [NO_RUNNER, GATE], 5: [PASSED]}, True),
        (
            "so does one behind a full page of them",
            {5: [FAILED]} | {number: [] for number in range(6, 6 + PAGE_SIZE)},
            True,
        ),
        ("an earlier attempt of a newer run counts", {5: [FAILED, NO_RUNNER | {"run_attempt": 2}]}, True),
        (
            "a pass in one attempt doesn't hide the runner missing in it",
            {5: [PASSED, NO_RUNNER, SKIPPED | {"run_attempt": 2}]},
            False,
        ),
    ]
    return [name for name, runs, expected in cases if is_superseded(StandIn(runs), run_four()) != expected]


def check_findings() -> list[str]:
    """Returns the cases on a run's findings that don't hold."""
    cases: list[tuple[str, str, list[Json], Runs, list[str]]] = [
        ("findings", "A survivor", [], {}, OPENS),
        ("findings, issue open", "A survivor", [OWN_ISSUE], {}, REWRITES),
        ("no findings", "\n", [], {}, []),
        ("no findings, issue open", "", [OWN_ISSUE], {}, CLOSES),
        ("findings behind a newer run", "A survivor", [OWN_ISSUE], {5: [PASSED]}, []),
    ]
    failures = []
    for name, findings, issues, runs, expected in cases:
        call = StandIn(runs, issues)
        settle_findings(call, run_four(), findings)
        if call.writes != expected:
            failures.append(name)
    return failures + check_findings_file()


def check_findings_file() -> list[str]:
    """Returns the cases on where a run's findings are read from that don't hold."""
    failures = []
    with tempfile.TemporaryDirectory() as scratch:
        folder = pathlib.Path(scratch).resolve() / "checkout"
        folder.mkdir()
        (folder / "findings.md").write_text("A survivor", encoding="utf-8")
        (folder.parent / "secret").write_text("Not a finding", encoding="utf-8")
        with contextlib.chdir(folder):
            if findings_text(pathlib.Path("findings.md")) != "A survivor":
                failures.append("the findings are read from the working folder")
            for path in ("../secret", str(folder.parent / "secret")):
                try:
                    findings_text(pathlib.Path(path))
                except ReportError:
                    continue
                failures.append(f"a file outside the working folder is refused, such as {path}")
    return failures


def check_start_again() -> list[str]:
    """Returns the cases on starting a run's jobs again that don't hold."""
    done, going = {"status": "completed"}, {"status": "in_progress"}
    passed_since = [*tried(1), PASSED | {"name": "Phone", "run_attempt": 2}]
    # Of two lost jobs someone started one again, which failed, so only the other is still lost.
    watch = NO_RUNNER | {"name": "Watch", "completed_at": "2026-12-04T01:00:00Z"}
    half_since = [*tried(1), watch, FAILED | {"name": "Phone", "run_attempt": 2}, watch | {"run_attempt": 2}]
    cases: list[tuple[str, Json, list[Json], int, list[str] | None]] = [
        ("a lost run starts again", done, tried(1), 1, RERUNS),
        ("so does one lost on its second try", done, tried(2), 2, RERUNS),
        ("so does one whose report alone was started since", done, tried(1, 2), 1, RERUNS),
        ("one whose lost jobs were tried since is left alone", done, tried(2), 1, []),
        ("so is one whose lost job has passed since", done, passed_since, 1, []),
        ("and one of whose lost jobs one ran since", done, half_since, 1, []),
        ("an attempt that lost no job has none to start", done, passed_since, 2, []),
        ("and one that is going again", going, tried(1), 1, []),
        ("an answer without the status is an error", {"run_attempt": 1}, tried(1), 1, None),
    ]
    failures = []
    for name, answer, jobs, attempt, expected in cases:
        call = StandIn({4: jobs}, run=answer)
        try:
            start_again(call, "owner/name", "4", attempt)
            seen: list[str] | None = call.writes
        except ReportError:
            seen = None
        if seen != expected:
            failures.append(name)
    return failures


def self_check() -> int:
    """Runs the script's own cases; returns the exit status."""
    failures = [*check_jobs(), *check_lost_runs(), *check_newer_runs(), *check_findings(), *check_start_again()]
    for failure in failures:
        print(f"Self-check failed: {failure}", file=sys.stderr)
    if not failures:
        print("Every case passed.")
    return 1 if failures else 0


def main() -> int:
    """Reports the run, starts one again, or runs the self-check; returns the exit status."""
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    parser = argparse.ArgumentParser(description="Keeps one issue open while a scheduled run fails.")
    parser.add_argument("--title", help="the issue's title")
    parser.add_argument("--gate", action="append", default=[], help="a job that only reports others")
    parser.add_argument("--findings", type=pathlib.Path, help="the file with the issue's text, empty for nothing found")
    parser.add_argument("--again-with", default="", help="the workflow file that starts a lost run again")
    parser.add_argument("--start-again", metavar="RUN_ID", help="start this run's jobs that didn't pass again")
    parser.add_argument("--attempt", type=int, help="with --start-again, the attempt that was lost")
    arguments = parser.parse_args()
    if bool(arguments.title) == bool(arguments.start_again):
        parser.error("give either --title or --start-again")
    if arguments.start_again and arguments.attempt is None:
        parser.error("--start-again needs --attempt")
    return report(arguments)


if __name__ == "__main__":
    sys.exit(main())
