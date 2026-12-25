#!/usr/bin/env python3
#
#  merge-queue-passes.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Keeps what a merge queue run already proved when GitHub has no runner for one of its jobs.

GitHub gives up on a job that no runner took within 15 minutes. The queue then drops the pull
request, and its next run starts every job again, so with Macs scarce a merge needs all of them
free in the same quarter of an hour. This script does two things about that:

- `reuse` lists the jobs of one called workflow that already passed on exactly the same files, so
  the next run skips them. "The same files" is the same git tree: an earlier run counts only when
  it was a merge queue run of the same workflow, in this repository, whose commit has the tree of
  the commit checked out here. The workflow file is part of that tree, so the jobs were the same
  too. A pass counts for MAX_PASS_AGE, since the runner images change without any commit. When
  anything can't be read, nothing is reused and every job runs.
- `return` says whether a failed merge queue run failed only for want of a runner, so its pull
  request can go back into the queue. That holds when every job that didn't pass either never got
  a runner or is a gate named with --gate, which only reports the others, and every other
  workflow's merge queue run on the commit passed. It then waits until the queue has let the pull
  request go. It gives up on a pull request with MAX_FAILED_RUNS failed queue runs in a day. It
  puts nothing back itself: the workflow does, by the rules a pull request joins the queue by.

`reuse` writes `passed-jobs` to GITHUB_OUTPUT: a JSON list of the job names, without the calling
job's name, such as ["Tests on macOS"]. `return` writes `pull-request`: the number to put back,
or nothing. Both add a line to GITHUB_STEP_SUMMARY when it is set. Python 3.12, nothing else.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/merge-queue-passes.py, so change it only in
engineering-standards.

Usage: merge-queue-passes.py reuse --caller <name>   the job that calls the workflow, by its name;
                                                     reads GITHUB_WORKFLOW_REF
       merge-queue-passes.py return --run <id> [--gate <job name>]...
       merge-queue-passes.py --self-check            runs the script's own cases, and exits
Environment: GITHUB_REPOSITORY (owner/name), and GITHUB_TOKEN with actions: read and, for
`return`, pull-requests: read.
"""

import argparse
import datetime
import json
import os
import pathlib
import re
import subprocess
import sys
import time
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
# How often, and how many seconds apart, `return` looks whether the queue let the entry go.
QUEUE_LOOKS = 12
QUEUE_LOOK_SECONDS = 15
PAGE_SIZE = 100
# A job or run that didn't pass is one with any other conclusion, a missing one included.
PASSED = frozenset({"success", "skipped", "neutral"})
# A merge group's branch names the pull request it was made for, last in the group.
MERGE_GROUP_BRANCH = re.compile(r"gh-readonly-queue/.+/pr-(\d+)-[0-9a-f]{40}")
WORKFLOW_FILE = re.compile(r"[^/]+/[^/]+/\.github/workflows/([^/@]+)@.+")
QUEUE_ENTRY_QUERY = """query($owner: String!, $name: String!, $number: Int!) {
  repository(owner: $owner, name: $name) {
    pullRequest(number: $number) { mergeQueueEntry { id } }
  }
}"""

type Json = dict[str, Any]
type Reader = Callable[[str], Json]


class LookupFailedError(Exception):
    """GitHub couldn't be read, or its answer isn't of the expected form."""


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
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=10) as response:  # noqa: S310 - checked above
            answer = json.load(response)
    except (OSError, ValueError) as error:
        raise LookupFailedError(f"{path}: {error}") from error
    if not isinstance(answer, dict):
        raise LookupFailedError(f"{path}: the answer isn't a JSON object")
    return answer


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


def runs_on(tree: str, runs: list[Json]) -> list[object]:
    """Returns the ids of the runs whose commit has the tree."""
    return [run.get("id") for run in runs if (run.get("head_commit") or {}).get("tree_id") == tree]


def passed_jobs(
    read: Reader, repo: str, run_ids: list[object], caller: str, out_of_time: Callable[[], bool]
) -> list[str]:
    """Returns the caller's jobs that passed in one of the runs, by name, sorted.

    A skipped job is no pass of its own: the run it was skipped for is among the runs too. Once
    `out_of_time` says so, the runs not read yet are left out.
    """
    prefix = f"{caller} / "
    names: set[str] = set()
    for run_id in run_ids:
        if out_of_time():
            print("::warning::Out of time, so the older merge queue runs weren't read.")
            break
        names |= {
            str(job["name"]).removeprefix(prefix)
            for job in jobs_of(read, repo, run_id)
            if job.get("conclusion") == "success" and str(job.get("name")).startswith(prefix)
        }
    return sorted(names)


def got_no_runner(job: Json) -> bool:
    """Returns whether GitHub gave up on the job before any runner took it."""
    return job.get("conclusion") == "cancelled" and not job.get("runner_id") and not job.get("steps")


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


def is_queued(repo: str, number: int) -> bool:
    """Returns whether the pull request is in the merge queue now.

    Raises:
        LookupFailedError: GitHub couldn't say.
    """
    owner, name = repo.split("/")
    variables = {"owner": owner, "name": name, "number": number}
    answer = api_call("/graphql", {"query": QUEUE_ENTRY_QUERY, "variables": variables})
    try:
        return answer["data"]["repository"]["pullRequest"]["mergeQueueEntry"] is not None
    except (KeyError, TypeError) as error:
        raise LookupFailedError(f"The merge queue entry of #{number} couldn't be read") from error


def left_the_queue(queued: Callable[[], bool], wait: Callable[[], None]) -> bool:
    """Returns whether the pull request left the queue while this looked."""
    for look in range(QUEUE_LOOKS):
        if look:
            wait()
        if not queued():
            return True
    return False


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


def reuse(caller: str) -> int:
    """Writes the caller's jobs that already passed on this tree; returns the exit status."""
    passed: list[str] = []
    deadline = time.monotonic() + LOOKUP_BUDGET
    try:
        repo = os.environ["GITHUB_REPOSITORY"]
        tree = subprocess.run(
            ["git", "rev-parse", "HEAD^{tree}"], check=True, capture_output=True, text=True
        ).stdout.strip()
        start = datetime.datetime.now(datetime.UTC) - MAX_PASS_AGE
        runs = queue_runs_since(api_call, repo, own_workflow_file(), start)
        passed = passed_jobs(api_call, repo, runs_on(tree, runs), caller, lambda: time.monotonic() > deadline)
    except (KeyError, subprocess.CalledProcessError, LookupFailedError) as error:
        print(f"::warning::Couldn't read the earlier merge queue runs, so every job runs: {error}")
    write_line("GITHUB_OUTPUT", f"passed-jobs={json.dumps(passed)}")
    listed = ", ".join(passed) if passed else "none"
    note(f"{caller}: jobs that already passed in the merge queue on exactly these files: {listed}.")
    return 0


def find_return(run_id: int, gates: frozenset[str]) -> int | None:
    """Returns the pull request to put back into the queue after the failed run, if any.

    Raises:
        LookupFailedError: GitHub couldn't be read.
    """
    repo = os.environ["GITHUB_REPOSITORY"]
    run = api_call(f"/repos/{repo}/actions/runs/{run_id}")
    if not is_queue_run(run, repo):
        raise LookupFailedError(f"Run {run_id} isn't a merge queue run of {repo}")
    number = pull_request_of(run)
    query = urllib.parse.urlencode({"event": "merge_group", "head_sha": run.get("head_sha")})
    on_commit = read_list(api_call, f"/repos/{repo}/actions/runs?{query}", "workflow_runs")
    start = datetime.datetime.now(datetime.UTC) - datetime.timedelta(days=1)
    recent = queue_runs_since(api_call, repo, str(run.get("path")).rpartition("/")[2], start)
    failed_runs = sum(past.get("conclusion") == "failure" and pull_request_of(past) == number for past in recent)
    others = [other for other in on_commit if other.get("id") != run_id]
    reason = why_not_return(jobs_of(api_call, repo, run_id), others, failed_runs, gates)
    if not reason and not left_the_queue(lambda: is_queued(repo, number), lambda: time.sleep(QUEUE_LOOK_SECONDS)):
        reason = "it is still in the queue"
    if reason:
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
GATE = "Apple / Gate"
MAC_PASSED = {"name": "Apple / Mac", "conclusion": "success", "runner_id": 7, "steps": [{}]}
MAC_LACKED = {"name": "Apple / Mac", "conclusion": "cancelled", "runner_id": 0, "steps": []}
PHONE_FAILED = {"name": "Apple / Phone", "conclusion": "failure", "runner_id": 8, "steps": [{}]}
PHONE_STOPPED = {"name": "Apple / Phone", "conclusion": "cancelled", "runner_id": 8, "steps": [{}]}
PHONE_SKIPPED = {"name": "Apple / Phone", "conclusion": "skipped", "runner_id": 0, "steps": []}
LINUX_PASSED = {"name": "Linux / Tests", "conclusion": "success", "runner_id": 9, "steps": [{}]}
GATE_FAILED = {"name": GATE, "conclusion": "failure", "runner_id": 9, "steps": [{}]}


def sample_run(run_id: int, **changes: object) -> Json:
    """Returns a merge queue run on the tree under test, with the changes made to it."""
    run: Json = {
        "id": run_id,
        "event": "merge_group",
        "head_repository": {"full_name": REPO},
        "head_branch": f"gh-readonly-queue/main/pr-12-{'b' * 40}",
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
            return {"workflow_runs": runs[start : start + PAGE_SIZE]}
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
        run_ids = runs_on(TREE, queue_runs_since(read, REPO, "checks.yml", now))
        found = passed_jobs(read, REPO, run_ids, "Apple", lambda: False)
        if found != expected:
            failures.append(f"reuse, {name}: {found}")
    if passed_jobs(sample_reader([], {1: [MAC_PASSED]}), REPO, [1], "Apple", lambda: True):
        failures.append("reuse, out of time: read a run")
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


def queue_failures() -> list[str]:
    """Returns the cases of the queue's branch, the wait and a bad answer that went wrong."""
    failures = []
    if pull_request_of(sample_run(1)) != 12:
        failures.append("the pull request's number")
    for label, broken in (
        ("a branch that is no merge group's", lambda: pull_request_of(sample_run(1, head_branch="main"))),
        ("an answer with no list", lambda: read_list(lambda _path: {}, "/runs", "jobs")),
    ):
        try:
            broken()
        except LookupFailedError:
            continue
        failures.append(label)
    waits: list[int] = []
    answers = iter([True, True, False])
    if not left_the_queue(lambda: next(answers), lambda: waits.append(1)) or len(waits) != 2:
        failures.append("an entry that leaves on the third look")
    if left_the_queue(lambda: True, lambda: None):
        failures.append("an entry that stays")
    return failures


def self_check() -> int:
    """Runs the script's own cases; returns the exit status."""
    failures = [*reuse_failures(), *return_failures(), *queue_failures()]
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
