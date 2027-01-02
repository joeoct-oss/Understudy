#!/usr/bin/env python3
#
#  merge-queue-passes.py
#  engineering-standards
#
#  Created by Yousef Mohamed.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Keeps what a merge queue run already proved when GitHub has no runner for one of its jobs.

GitHub gives up on a job that no runner took within 15 minutes. The queue then drops the pull
request, and its next run starts every job again, so with Macs scarce a merge needs all of them
free in the same quarter of an hour. This script does two things about that:

- `reuse` lists the jobs of one called workflow that already passed on exactly the same files, so
  the next run skips them. "The same files" is the same git tree on top of the same base commit:
  an earlier run counts only when it was a merge queue run of the same workflow, in this
  repository, whose commit has the tree of the commit checked out here and whose branch names the
  same base. The workflow file is part of that tree, so the jobs were the same too, and a job that
  decides how to run from what changed since the base decided the same. A pass counts for
  MAX_PASS_AGE, since the runner images change without any commit. When anything can't be read,
  nothing is reused and every job runs.
- `return` says whether a failed merge queue run failed only for want of a runner, so its pull
  request can go back into the queue. That holds when every job that didn't pass either never got
  a runner or is a gate named with --gate, which only reports the others, and every other
  workflow's merge queue run on the commit passed. It waits until the queue has let the pull
  request go and those other runs have finished, then reads them. A run that was started again
  meanwhile decides nothing, since its own end does. A pull request with a newer queue run is
  left to that run, and one with MAX_FAILED_RUNS failed queue runs in a day is given up on. It
  puts nothing back itself: the workflow does, by the rules a pull request joins the queue by.

`reuse` writes `passed-jobs` to GITHUB_OUTPUT: a JSON list of the job names, without the calling
job's name, such as ["Tests on macOS"]. `return` writes `pull-request`: the number to put back,
or nothing. Both add a line to GITHUB_STEP_SUMMARY when it is set. Python 3.12, nothing else.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/merge-queue-passes.py, so change it only in
engineering-standards.

Usage: merge-queue-passes.py reuse --caller <name>   the job that calls the workflow, by its name;
                                                     reads GITHUB_WORKFLOW_REF and GITHUB_REF_NAME
       merge-queue-passes.py return --run <id> [--gate <job name>]...
       merge-queue-passes.py --self-check            runs the script's own cases, and exits
Environment: GITHUB_REPOSITORY (owner/name), and GITHUB_TOKEN with actions: read and, for
`return`, pull-requests: read.
"""

import argparse
import contextlib
import datetime
import http.client
import io
import json
import os
import pathlib
import re
import subprocess
import sys
import time
import unittest.mock
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from typing import Any

# How long a pass can be reused.
MAX_PASS_AGE = datetime.timedelta(days=3)
# How many failed queue runs in a day a pull request may have and still be put back.
MAX_FAILED_RUNS = 30
# How long `reuse` may spend reading earlier runs, in seconds, so a slow API can't hold the queue.
LOOKUP_BUDGET = 60
# How often, and how many seconds apart, `return` looks whether the queue let the entry go and the
# commit's other runs finished.
QUEUE_LOOKS = 12
QUEUE_LOOK_SECONDS = 15
# How often `return` asks GitHub again after a failed answer, and how many seconds apart.
RETRIES = 2
RETRY_SECONDS = 10
PAGE_SIZE = 100
# A job or run that didn't pass is one with any other conclusion, a missing one included.
PASSED = frozenset({"success", "skipped", "neutral"})
# A merge group's branch names the pull request it was made for, last in the group, and the commit
# it was built on.
MERGE_GROUP_BRANCH = re.compile(r"gh-readonly-queue/.+/pr-(\d+)-([0-9a-f]{40})")
WORKFLOW_FILE = re.compile(r"[^/]+/[^/]+/\.github/workflows/([^/@]+)@.+")
QUEUE_ENTRY_QUERY = """query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) { mergeQueueEntry { id } }
  }
}"""

type Json = dict[str, Any]
type Reader = Callable[[str], Json]
type Poster = Callable[[str, Json], Json]


class LookupFailedError(Exception):
    """GitHub couldn't be read, or its answer isn't of the expected form."""


class OutOfTimeError(LookupFailedError):
    """The time for reading is up."""


def api_call(path: str, body: Json | None = None) -> Json:
    """Returns GitHub's JSON answer to a GET of the path, or to a POST of the body.

    Raises:
        LookupFailedError: the call failed, or the answer isn't a JSON object.
    """
    api = os.environ.get("GITHUB_API_URL", "https://api.github.com")
    if not api.startswith("https://"):
        raise LookupFailedError(f"GITHUB_API_URL isn't HTTPS: {api}")
    request = urllib.request.Request(  # noqa: S310 - the scheme is checked above
        f"{api}{path}",
        data=None if body is None else json.dumps(body).encode(),
        headers={
            "Authorization": f"Bearer {os.environ.get('GITHUB_TOKEN', '')}",
            "Accept": "application/vnd.github+json",
            "Content-Type": "application/json",
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=10) as response:  # noqa: S310 - checked above
            answer = json.load(response)
    except (OSError, ValueError, http.client.HTTPException) as error:
        raise LookupFailedError(f"{path}: {error}") from error
    if not isinstance(answer, dict):
        raise LookupFailedError(f"{path}: the answer isn't a JSON object")
    return answer


def with_retries(call: Callable[..., Json], wait: Callable[[], None]) -> Callable[..., Json]:
    """Returns the call, made again after a wait when GitHub couldn't be read.

    Nothing starts `return` a second time, so one failed answer would leave a pull request out of
    the queue. Every call it makes only reads, the query for the queue's entry too.
    """

    def patient(path: str, body: Json | None = None) -> Json:
        for _ in range(RETRIES):
            try:
                return call(path, body)
            except LookupFailedError:
                wait()
        return call(path, body)

    return patient


def read_list(read: Reader, path: str, key: str) -> list[Json]:
    """Returns every item of a paged list, whose pages hold it under the key.

    Raises:
        LookupFailedError: a page couldn't be read, or holds no such list.
    """
    items: list[Json] = []
    joiner = "&" if "?" in path else "?"
    page = 1
    while True:
        found = read(f"{path}{joiner}per_page={PAGE_SIZE}&page={page}").get(key)
        if not isinstance(found, list) or not all(isinstance(item, dict) for item in found):
            raise LookupFailedError(f"{path}: no list of {key}")
        items += found
        if len(found) < PAGE_SIZE:
            return items
        page += 1


def while_in_time(read: Reader, out_of_time: Callable[[], bool]) -> Reader:
    """Returns the reader, refusing every call once `out_of_time` says so.

    Every page is a call of its own, so a long list of slow pages stops between two of them.
    """

    def read_in_time(path: str) -> Json:
        if out_of_time():
            raise OutOfTimeError("The time for reading earlier merge queue runs is up")
        return read(path)

    return read_in_time


def is_queue_run(run: Json, repo: str) -> bool:
    """Returns whether the workflow run tested a merge group of this repository's queue."""
    return (
        run.get("event") == "merge_group"
        and (run.get("head_repository") or {}).get("full_name") == repo
        and MERGE_GROUP_BRANCH.fullmatch(str(run.get("head_branch"))) is not None
    )


def queue_runs_since(read: Reader, repo: str, workflow: str, start: datetime.datetime) -> list[Json]:
    """Returns the workflow's merge queue runs created since the start, newest first."""
    query = urllib.parse.urlencode({"event": "merge_group", "created": f">={start:%Y-%m-%dT%H:%M:%SZ}"})
    path = f"/repos/{repo}/actions/workflows/{urllib.parse.quote(workflow)}/runs?{query}"
    return [run for run in read_list(read, path, "workflow_runs") if is_queue_run(run, repo)]


def jobs_of(read: Reader, repo: str, run_id: object) -> list[Json]:
    """Returns the jobs of the run's latest attempt."""
    return read_list(read, f"/repos/{repo}/actions/runs/{run_id}/jobs?filter=latest", "jobs")


def runs_on(tree: str, base: str, runs: list[Json]) -> list[object]:
    """Returns the ids of the runs whose commit has the tree and was built on the base."""
    return [
        run.get("id")
        for run in runs
        if (run.get("head_commit") or {}).get("tree_id") == tree and base_of(run.get("head_branch")) == base
    ]


def passed_jobs(read: Reader, repo: str, run_ids: list[object], caller: str) -> list[str]:
    """Returns the caller's jobs that passed in one of the runs, by name, sorted.

    A skipped job is no pass of its own: the run it was skipped for is among the runs too. When
    the time for reading is up, the runs not read to the end are left out.
    """
    prefix = f"{caller} / "
    names: set[str] = set()
    for run_id in run_ids:
        try:
            jobs = jobs_of(read, repo, run_id)
        except OutOfTimeError:
            print("::warning::Out of time, so the older merge queue runs weren't read.")
            break
        names |= {
            str(job["name"]).removeprefix(prefix)
            for job in jobs
            if job.get("conclusion") == "success" and str(job.get("name")).startswith(prefix)
        }
    return sorted(names)


def got_no_runner(job: Json) -> bool:
    """Returns whether GitHub gave up on the job before any runner took it."""
    return job.get("conclusion") == "cancelled" and not job.get("runner_id") and not job.get("steps")


def base_of(branch: object) -> str:
    """Returns the commit the merge group's branch was built on.

    Raises:
        LookupFailedError: the branch isn't a merge group's.
    """
    match = MERGE_GROUP_BRANCH.fullmatch(str(branch))
    if match is None:
        raise LookupFailedError(f"The branch {branch!r} isn't a merge group's")
    return match.group(2)


def why_not_return(jobs: list[Json], other_runs: list[Json], failed_runs: int, gates: frozenset[str]) -> str:
    """Returns why the run's pull request must not go back into the queue, or "" when it may."""
    unpassed = [job for job in jobs if job.get("conclusion") not in PASSED]
    if not any(got_no_runner(job) for job in unpassed):
        return "no job lacked a runner"
    failed = [str(job.get("name")) for job in unpassed if not got_no_runner(job) and job.get("name") not in gates]
    if failed:
        return f"{', '.join(failed)} didn't pass"
    others = [str(run.get("name")) for run in other_runs if run.get("conclusion") not in PASSED]
    if others:
        return f"{', '.join(others)} didn't pass"
    if failed_runs >= MAX_FAILED_RUNS:
        return f"it has {failed_runs} failed queue runs in a day"
    return ""


def pull_request_of(run: Json) -> int:
    """Returns the number of the pull request the merge queue run was made for.

    Raises:
        LookupFailedError: the run's branch isn't a merge group's.
    """
    match = MERGE_GROUP_BRANCH.fullmatch(str(run.get("head_branch")))
    if match is None:
        raise LookupFailedError(f"The run's branch {run.get('head_branch')!r} isn't a merge group's")
    return int(match.group(1))


def is_queued(post: Poster, repo: str, number: int) -> bool:
    """Returns whether the pull request is in the merge queue now.

    Raises:
        LookupFailedError: GitHub couldn't say.
    """
    owner, name = repo.split("/")
    variables = {"owner": owner, "name": name, "number": number}
    answer = post("/graphql", {"query": QUEUE_ENTRY_QUERY, "variables": variables})
    try:
        return answer["data"]["repository"]["pullRequest"]["mergeQueueEntry"] is not None
    except (KeyError, TypeError) as error:
        raise LookupFailedError(f"The merge queue entry of #{number} couldn't be read") from error


def settles(busy: Callable[[], bool], wait: Callable[[], None]) -> bool:
    """Returns whether `busy` turned false while this looked."""
    for look in range(QUEUE_LOOKS):
        if look:
            wait()
        if not busy():
            return True
    return False


def newest_run(number: int, runs: list[Json]) -> object:
    """Returns the id of the pull request's newest run, or None when it has none."""
    own = [run for run in runs if pull_request_of(run) == number]
    return max(own, key=lambda run: int(run["id"]))["id"] if own else None


def write_line(variable: str, line: str) -> None:
    """Adds the line to the file the environment variable names, if it is set."""
    if path := os.environ.get(variable):
        with pathlib.Path(path).open("a", encoding="utf-8") as output:
            output.write(f"{line}\n")


def note(message: str) -> None:
    """Prints the message and adds it to the run's summary."""
    print(message)
    write_line("GITHUB_STEP_SUMMARY", f"- {message}")


def own_workflow_file() -> str:
    """Returns the file name of the workflow this runs in, such as checks.yml.

    Raises:
        LookupFailedError: GITHUB_WORKFLOW_REF names no workflow file.
    """
    match = WORKFLOW_FILE.fullmatch(os.environ.get("GITHUB_WORKFLOW_REF", ""))
    if match is None:
        raise LookupFailedError("GITHUB_WORKFLOW_REF names no workflow file")
    return match.group(1)


def find_passes(read: Reader, clock: Callable[[], float], tree: str, caller: str) -> list[str]:
    """Returns the caller's jobs that already passed on the tree, within LOOKUP_BUDGET by the clock.

    Raises:
        KeyError: a variable the runner sets is missing.
        LookupFailedError: the earlier runs couldn't be read in time.
    """
    deadline = clock() + LOOKUP_BUDGET
    read_in_time = while_in_time(read, lambda: clock() > deadline)
    repo = os.environ["GITHUB_REPOSITORY"]
    base = base_of(os.environ["GITHUB_REF_NAME"])
    start = datetime.datetime.now(datetime.UTC) - MAX_PASS_AGE
    runs = queue_runs_since(read_in_time, repo, own_workflow_file(), start)
    return passed_jobs(read_in_time, repo, runs_on(tree, base, runs), caller)


def reuse(caller: str) -> int:
    """Writes the caller's jobs that already passed on this tree; returns the exit status."""
    passed: list[str] = []
    try:
        tree = subprocess.run(
            ["git", "rev-parse", "HEAD^{tree}"], check=True, capture_output=True, text=True
        ).stdout.strip()
        passed = find_passes(api_call, time.monotonic, tree, caller)
    except (KeyError, subprocess.CalledProcessError, LookupFailedError) as error:
        print(f"::warning::Couldn't read the earlier merge queue runs, so every job runs: {error}")
    write_line("GITHUB_OUTPUT", f"passed-jobs={json.dumps(passed)}")
    listed = ", ".join(passed) if passed else "none"
    note(f"{caller}: jobs that already passed in the merge queue on exactly these files: {listed}.")
    return 0


def other_runs_on(read: Reader, repo: str, run: Json) -> list[Json]:
    """Returns the other merge queue runs on the run's commit, as they are now."""
    query = urllib.parse.urlencode({"event": "merge_group", "head_sha": run.get("head_sha")})
    runs = read_list(read, f"/repos/{repo}/actions/runs?{query}", "workflow_runs")
    return [other for other in runs if other.get("id") != run.get("id")]


def decide_return(
    read: Reader, run: Json, queued: Callable[[], bool], wait: Callable[[], None], gates: frozenset[str]
) -> str:
    """Returns why the run's pull request must not go back into the queue, or "" when it may.

    `queued` says whether the pull request is in the queue now, and `wait` waits between two looks.

    Raises:
        LookupFailedError: GitHub couldn't be read.
    """
    repo = str(run["head_repository"]["full_name"])
    number = pull_request_of(run)

    def busy() -> bool:
        running = any(other.get("status") != "completed" for other in other_runs_on(read, repo, run))
        return running or queued()

    jobs = jobs_of(read, repo, run.get("id"))
    # What this run's own jobs say comes first, so a real failure waits for nothing.
    if reason := why_not_return(jobs, [], 0, gates):
        return reason
    if not settles(busy, wait):
        return "it is still in the queue, or another workflow still runs"
    # The jobs were read before the wait. They still stand only if nobody ran the run again since.
    if read(f"/repos/{repo}/actions/runs/{run.get('id')}").get("run_attempt") != run.get("run_attempt"):
        return "its run was started again"
    start = datetime.datetime.now(datetime.UTC) - datetime.timedelta(days=1)
    recent = queue_runs_since(read, repo, str(run.get("path")).rpartition("/")[2], start)
    if newest_run(number, recent) != run.get("id"):
        return "it has a newer queue run"
    failed_runs = sum(past.get("conclusion") == "failure" and pull_request_of(past) == number for past in recent)
    return why_not_return(jobs, other_runs_on(read, repo, run), failed_runs, gates)


def find_return(run_id: int, gates: frozenset[str]) -> int | None:
    """Returns the pull request to put back into the queue after the failed run, if any.

    Raises:
        LookupFailedError: GitHub couldn't be read.
    """
    repo = os.environ["GITHUB_REPOSITORY"]
    call = with_retries(api_call, lambda: time.sleep(RETRY_SECONDS))
    run = call(f"/repos/{repo}/actions/runs/{run_id}")
    if not is_queue_run(run, repo):
        raise LookupFailedError(f"Run {run_id} isn't a merge queue run of {repo}")
    number = pull_request_of(run)
    if reason := decide_return(
        call, run, lambda: is_queued(call, repo, number), lambda: time.sleep(QUEUE_LOOK_SECONDS), gates
    ):
        note(f"#{number}: not put back into the merge queue ({reason}).")
        return None
    note(f"#{number}: its merge queue run failed only because GitHub had no runner for a job, so it goes back.")
    return number


def give_back(run_id: int, gates: frozenset[str]) -> int:
    """Writes the pull request to put back into the queue, if any; returns the exit status."""
    try:
        number = find_return(run_id, gates)
    except (KeyError, LookupFailedError) as error:
        print(f"::error::Couldn't decide whether the pull request goes back: {error}", file=sys.stderr)
        return 1
    write_line("GITHUB_OUTPUT", f"pull-request={number or ''}")
    return 0


# The self-check's stand-ins: a repository, the tree under test, and its jobs.
REPO = "owner/name"
TREE = "a" * 40
BASE = "b" * 40
GATE = "Apple / Gate"
OTHER_BASE = f"gh-readonly-queue/main/pr-12-{'d' * 40}"
MAC_PASSED = {"name": "Apple / Mac", "conclusion": "success", "runner_id": 7, "steps": [{}]}
MAC_LACKED = {"name": "Apple / Mac", "conclusion": "cancelled", "runner_id": 0, "steps": []}
PHONE_FAILED = {"name": "Apple / Phone", "conclusion": "failure", "runner_id": 8, "steps": [{}]}
PHONE_STOPPED = {"name": "Apple / Phone", "conclusion": "cancelled", "runner_id": 8, "steps": [{}]}
PHONE_SKIPPED = {"name": "Apple / Phone", "conclusion": "skipped", "runner_id": 0, "steps": []}
LINUX_PASSED = {"name": "Linux / Tests", "conclusion": "success", "runner_id": 9, "steps": [{}]}
# What the runner sets in the merge queue run that looks for earlier passes.
QUEUE_RUN = {
    "GITHUB_REPOSITORY": REPO,
    "GITHUB_REF_NAME": f"gh-readonly-queue/main/pr-12-{BASE}",
    "GITHUB_WORKFLOW_REF": f"{REPO}/.github/workflows/checks.yml@refs/heads/main",
}
GATE_FAILED = {"name": GATE, "conclusion": "failure", "runner_id": 9, "steps": [{}]}


def sample_run(run_id: int, **changes: object) -> Json:
    """Returns a merge queue run on the tree under test, with the changes made to it."""
    run: Json = {
        "id": run_id,
        "event": "merge_group",
        "head_repository": {"full_name": REPO},
        "head_branch": f"gh-readonly-queue/main/pr-12-{BASE}",
        "head_commit": {"tree_id": TREE},
    }
    return run | changes


def sample_reader(runs: list[Json], jobs: dict[int, list[Json]]) -> Reader:
    """Returns a stand-in for the API that serves the runs and each run's jobs, in pages."""

    def read(path: str) -> Json:
        address = urllib.parse.urlsplit(path)
        query = urllib.parse.parse_qs(address.query)
        start = (int(query["page"][0]) - 1) * PAGE_SIZE
        if match := re.fullmatch(rf"/repos/{REPO}/actions/runs/(\d+)/jobs", address.path):
            return {"jobs": jobs[int(match.group(1))][start : start + PAGE_SIZE]}
        if address.path == f"/repos/{REPO}/actions/workflows/checks.yml/runs" and query["event"] == ["merge_group"]:
            since = query["created"][0].removeprefix(">=")
            made = [run for run in runs if run.get("created_at", since) >= since]
            return {"workflow_runs": made[start : start + PAGE_SIZE]}
        raise LookupFailedError(f"No stand-in for {path}")

    return read


def reuse_failures() -> list[str]:
    """Returns the `reuse` cases that gave another list of jobs than they must."""
    many = [LINUX_PASSED] * PAGE_SIZE
    cases: list[tuple[str, list[Json], dict[int, list[Json]], list[str]]] = [
        ("no earlier run", [], {}, []),
        ("a pass on the same tree", [sample_run(1)], {1: [MAC_PASSED, GATE_FAILED]}, ["Mac"]),
        ("a job with no runner", [sample_run(1)], {1: [MAC_LACKED]}, []),
        ("a failed job", [sample_run(1)], {1: [PHONE_FAILED]}, []),
        ("another workflow's job", [sample_run(1)], {1: [LINUX_PASSED]}, []),
        ("a pass on another tree", [sample_run(1, head_commit={"tree_id": "c" * 40})], {1: [MAC_PASSED]}, []),
        ("a pass on another base", [sample_run(1, head_branch=OTHER_BASE)], {1: [MAC_PASSED]}, []),
        ("a run with no commit", [sample_run(1, head_commit=None)], {1: [MAC_PASSED]}, []),
        ("a run of a pull request", [sample_run(1, event="pull_request")], {1: [MAC_PASSED]}, []),
        ("a fork's run", [sample_run(1, head_repository={"full_name": "x/y"})], {1: [MAC_PASSED]}, []),
        ("another branch's run", [sample_run(1, head_branch="main")], {1: [MAC_PASSED]}, []),
        ("a pass kept twice", [sample_run(2), sample_run(1)], {2: [PHONE_SKIPPED], 1: [MAC_PASSED]}, ["Mac"]),
        ("a pass on the second page", [sample_run(1)], {1: [*many, MAC_PASSED]}, ["Mac"]),
    ]
    failures = []
    now = datetime.datetime.now(datetime.UTC)
    for name, runs, jobs, expected in cases:
        read = sample_reader(runs, jobs)
        run_ids = runs_on(TREE, BASE, queue_runs_since(read, REPO, "checks.yml", now))
        found = passed_jobs(read, REPO, run_ids, "Apple")
        if found != expected:
            failures.append(f"reuse, {name}: {found}")
    return [*failures, *time_failures(), *age_failures()]


def time_failures() -> list[str]:
    """Returns the cases of `reuse` with slow pages that went wrong.

    Each page takes some seconds, and the list of runs fills two pages, so the third page is the
    first run's jobs. The second run's jobs fill two pages of their own.
    """
    # The time a page takes, and the jobs found, or None when the list of runs can't be read.
    cases: list[tuple[str, int, list[str] | None]] = [
        ("every page in time", LOOKUP_BUDGET // 5, ["Mac", "Phone"]),
        ("out of time in the second run's pages", LOOKUP_BUDGET // 4 + 1, ["Mac"]),
        ("out of time in the list of runs", LOOKUP_BUDGET + 1, None),
    ]
    second = [LINUX_PASSED] * PAGE_SIZE + [{"name": "Apple / Phone", "conclusion": "success"}]
    others = [sample_run(3, head_branch=OTHER_BASE)] * (PAGE_SIZE - 1)
    read = sample_reader([sample_run(1), *others, sample_run(2)], {1: [MAC_PASSED], 2: second})
    failures = []
    for name, page_seconds, expected in cases:
        clock = SampleClock()

        def slow_read(path: str, clock: SampleClock = clock, page_seconds: int = page_seconds) -> Json:
            clock.now += page_seconds
            return read(path)

        found = None
        # The warning it prints would show on the run of every self-check.
        with (
            unittest.mock.patch.dict(os.environ, QUEUE_RUN),
            contextlib.redirect_stdout(io.StringIO()),
            contextlib.suppress(OutOfTimeError),
        ):
            found = find_passes(slow_read, lambda clock=clock: clock.now, TREE, "Apple")
        if found != expected:
            failures.append(f"reuse, {name}: {found}")
    return failures


def age_failures() -> list[str]:
    """Returns the cases of `reuse` that count or drop a pass on the wrong side of three days."""
    failures = []
    now = datetime.datetime.now(datetime.UTC)
    for name, age, expected in (
        ("a pass just under three days old", datetime.timedelta(days=3, hours=-1), ["Mac"]),
        ("a pass just over three days old", datetime.timedelta(days=3, hours=1), []),
    ):
        run = sample_run(1, created_at=f"{now - age:%Y-%m-%dT%H:%M:%SZ}")
        with unittest.mock.patch.dict(os.environ, QUEUE_RUN):
            found = find_passes(sample_reader([run], {1: [MAC_PASSED]}), lambda: 0, TREE, "Apple")
        if found != expected:
            failures.append(f"reuse, {name}: {found}")
    return failures


def return_failures() -> list[str]:
    """Returns the `return` cases that decided the other way than they must."""
    green, red = {"name": "CodeQL", "conclusion": "success"}, {"name": "CodeQL", "conclusion": "failure"}
    running = {"name": "CodeQL", "conclusion": None}
    cases: list[tuple[str, list[Json], list[Json], int, bool]] = [
        ("only a runner was missing", [MAC_LACKED, LINUX_PASSED, GATE_FAILED], [green], 1, True),
        ("beside a skipped job", [MAC_LACKED, PHONE_SKIPPED, GATE_FAILED], [], 1, True),
        ("a job failed too", [MAC_LACKED, PHONE_FAILED, GATE_FAILED], [green], 1, False),
        ("a started job was stopped", [MAC_LACKED, PHONE_STOPPED, GATE_FAILED], [green], 1, False),
        ("every job got a runner", [PHONE_FAILED, GATE_FAILED], [green], 1, False),
        ("only the gate failed", [MAC_PASSED, GATE_FAILED], [green], 1, False),
        ("another workflow failed", [MAC_LACKED, GATE_FAILED], [red], 1, False),
        ("another workflow still runs", [MAC_LACKED, GATE_FAILED], [running], 1, False),
        ("the last failed run allowed", [MAC_LACKED, GATE_FAILED], [], MAX_FAILED_RUNS - 1, True),
        ("too many failed runs", [MAC_LACKED, GATE_FAILED], [], MAX_FAILED_RUNS, False),
    ]
    failures = []
    for name, jobs, others, failed_runs, returns in cases:
        reason = why_not_return(jobs, others, failed_runs, frozenset({GATE}))
        if (not reason) != returns:
            failures.append(f"return, {name}: {reason or 'goes back'}")
    return failures


class SampleClock:
    """A stand-in for the time that passes only while `return` waits."""

    def __init__(self) -> None:
        """Starts at zero."""
        self.now = 0

    def wait(self) -> None:
        """Lets the time between two looks pass."""
        self.now += QUEUE_LOOK_SECONDS


def decision_failures() -> list[str]:
    """Returns the cases of the whole decision that went the other way than they must."""
    failed = {"conclusion": "failure", "path": ".github/workflows/checks.yml", "run_attempt": 1}
    run = sample_run(1, **failed)
    lacked, stopped = [MAC_LACKED, GATE_FAILED], [MAC_LACKED, PHONE_STOPPED]
    cases: list[tuple[str, list[Json], list[Json], int, str, str]] = [
        ("goes back once the others finished", lacked, [run], 1, "success", ""),
        ("run again during the wait", lacked, [run], 2, "success", "its run was started again"),
        ("a newer queue run", lacked, [sample_run(2), run], 1, "success", "it has a newer queue run"),
        ("another workflow failed in the wait", lacked, [run], 1, "failure", "CodeQL didn't pass"),
        ("failed too often", lacked, [run] * MAX_FAILED_RUNS, 1, "success", "it has 30 failed queue runs in a day"),
        ("a real failure", stopped, [run], 1, "success", "Apple / Phone didn't pass"),
    ]
    failures = []
    for name, jobs, runs, attempt, conclusion, expected in cases:
        clock = SampleClock()
        read = decision_reader(clock, sample_reader(runs, {1: jobs}), run | {"run_attempt": attempt}, conclusion)
        reason = decide_return(read, run, lambda: False, clock.wait, frozenset({GATE}))
        if reason != expected:
            failures.append(f"decision, {name}: {reason or 'goes back'}")
        if name == "a real failure" and clock.now:
            failures.append("decision, a real failure: waited")
    clock = SampleClock()
    read = decision_reader(clock, sample_reader([run], {1: lacked}), run, "success")
    if not decide_return(read, run, lambda: True, clock.wait, frozenset({GATE})):
        failures.append("decision, still in the queue: goes back")
    return failures


def decision_reader(clock: SampleClock, read: Reader, later: Json, conclusion: str) -> Reader:
    """Returns the reader with the run as it is after the wait, and CodeQL, which ends in it."""

    def read_decision(path: str) -> Json:
        address = urllib.parse.urlsplit(path)
        if address.path == f"/repos/{REPO}/actions/runs/{later['id']}":
            return later if clock.now else later | {"run_attempt": 1}
        if address.path == f"/repos/{REPO}/actions/runs":
            ended = {"status": "completed", "conclusion": conclusion}
            running = {"status": "in_progress", "conclusion": None}
            return {"workflow_runs": [later, {"id": 9, "name": "CodeQL"} | (ended if clock.now else running)]}
        return read(path)

    return read_decision


def answer_failures() -> list[str]:
    """Returns the bad answers from GitHub that don't end as a failed lookup."""
    failures = []
    for label, sent in (
        ("an answer cut off", http.client.IncompleteRead(b"{")),
        ("no connection", OSError("refused")),
        ("an answer that isn't JSON", io.BytesIO(b"<html>")),
        ("an answer that is a list", io.BytesIO(b"[]")),
    ):
        # With an error among the effects, the call raises it.
        with unittest.mock.patch.object(urllib.request, "urlopen", side_effect=[sent]):
            try:
                api_call("/sample")
            except LookupFailedError:
                continue
            except (OSError, ValueError, http.client.HTTPException):
                pass
        failures.append(label)
    return failures


def retry_failures() -> list[str]:
    """Returns the cases of a read that fails a few times that went wrong."""
    failures = []
    for failed, expected in ((0, ({"id": 1}, 0)), (RETRIES, ({"id": 1}, RETRIES)), (RETRIES + 1, (None, RETRIES))):
        answers = unittest.mock.Mock(side_effect=[*[LookupFailedError("busy")] * failed, {"id": 1}])
        waits: list[int] = []
        try:
            found = with_retries(answers, lambda waits=waits: waits.append(1))("/sample")
        except LookupFailedError:
            found = None
        if (found, len(waits)) != expected:
            failures.append(f"a read that fails {failed} times")
    return failures


def queue_failures() -> list[str]:
    """Returns the cases of the queue's branch, the wait and a bad answer that went wrong."""
    failures = []
    if pull_request_of(sample_run(1)) != 12:
        failures.append("the pull request's number")
    for label, broken in (
        ("a branch that is no merge group's", lambda: pull_request_of(sample_run(1, head_branch="main"))),
        ("an answer with no list", lambda: read_list(lambda _path: {}, "/runs", "jobs")),
        ("an answer with no pull request", lambda: is_queued(lambda _path, _body: {"data": None}, REPO, 12)),
    ):
        try:
            broken()
        except LookupFailedError:
            continue
        failures.append(label)
    # The entry leaves only as the time between the looks passes, so looking without waiting fails.
    clock = SampleClock()
    if not settles(lambda: clock.now < QUEUE_LOOK_SECONDS * (QUEUE_LOOKS - 1), clock.wait):
        failures.append("an entry that leaves just before the last look")
    if settles(lambda: True, lambda: None):
        failures.append("an entry that stays")
    for entry, queued in (({"id": "MQE_1"}, True), (None, False)):
        answer = {"data": {"repository": {"pullRequest": {"mergeQueueEntry": entry}}}}
        if is_queued(lambda _path, _body, answer=answer: answer, REPO, 12) != queued:
            failures.append(f"the queue entry {entry}")
    another = sample_run(3, head_branch=f"gh-readonly-queue/main/pr-13-{BASE}")
    if newest_run(12, [sample_run(1), another, sample_run(2)]) != 2:
        failures.append("the pull request's newest run")
    return failures


def self_check() -> int:
    """Runs the script's own cases; returns the exit status."""
    failures = [
        *reuse_failures(),
        *return_failures(),
        *decision_failures(),
        *answer_failures(),
        *retry_failures(),
        *queue_failures(),
    ]
    for failure in failures:
        print(f"Self-check failed: {failure}", file=sys.stderr)
    if not failures:
        print("Every case passed.")
    return 1 if failures else 0


def main() -> int:
    """Runs the command the arguments name; returns the exit status."""
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    parser = argparse.ArgumentParser(description="Keeps what a merge queue run already proved.")
    commands = parser.add_subparsers(dest="command", required=True)
    reuse_parser = commands.add_parser("reuse", help="list the jobs that already passed on these files")
    reuse_parser.add_argument("--caller", required=True, help="the name of the job that calls the workflow")
    return_parser = commands.add_parser("return", help="decide whether a pull request goes back into the queue")
    return_parser.add_argument("--run", required=True, type=int, help="the failed merge queue run's id")
    return_parser.add_argument("--gate", action="append", default=[], help="a job that only reports others")
    arguments = parser.parse_args()
    if arguments.command == "reuse":
        return reuse(arguments.caller)
    return give_back(arguments.run, frozenset(arguments.gate))


if __name__ == "__main__":
    sys.exit(main())
