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
- A job GitHub never found a runner for proves nothing either way, so a run with only such jobs
  changes no issue. It still fails, and its summary names them.
- A run that is no longer the workflow's newest finished one on its branch changes no issue: when an
  older run's report is run again, it can't close the issue of a newer failure, or open one again
  after a newer pass. A newer run counts even when it changed no issue itself, since a missing Mac
  was its only trouble or its mutants never finished: the next full run then sets the issue right.
- A job named with --gate only reports the others, so it is left out, and so is the job this
  script runs in, which isn't finished yet.

With --findings it reports what a run found instead, such as the mutants no test noticed: the file
holds the issue's text, and an empty one says there is nothing to report. The issue is opened, or
its text replaced with no comment, since the same findings can stand for weeks, and it is closed
once there are none. The rule about the newest finished run holds here too.

Only an issue the workflow's own token opened counts, so nobody else's issue with the same title
is commented on or closed.

This is written as a shared file: it names no repository, workflow or job of its own.

Usage: report-scheduled-run.py --title <issue title> [--gate <job name>]...
       report-scheduled-run.py --title <issue title> --findings <file>
       report-scheduled-run.py --self-check   runs the script's own cases, and exits
Environment: GITHUB_REPOSITORY (owner/name), GITHUB_RUN_ID, GITHUB_SERVER_URL, and GITHUB_TOKEN
with issues: write and actions: read. GITHUB_STEP_SUMMARY is optional.
"""

import argparse
import json
import os
import pathlib
import sys
import urllib.parse
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

PAGE_SIZE = 100
# The login of the issues a workflow's own token opens.
OPENED_BY = "github-actions[bot]"

type Json = dict[str, Any]
type Caller = Callable[[str, str, Json | None], Any]


class ReportError(Exception):
    """GitHub couldn't be read or written, or its answer isn't of the expected form."""


@dataclass(frozen=True)
class Outcome:
    """What the finished jobs say: the ones that failed, and the ones that never got a runner."""

    failed: list[Json]
    without_runner: list[Json]


def call_api(method: str, path: str, body: Json | None) -> Any:  # noqa: ANN401 - any JSON value
    """Returns GitHub's JSON answer.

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
        },
    )
    try:
        with urllib.request.urlopen(request, timeout=20) as response:  # noqa: S310 - checked above
            return json.load(response)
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


def is_superseded(call: Caller, repo: str, run_id: str) -> bool:
    """Whether a newer run of the same workflow on the same branch has passed or failed since.

    Raises:
        ReportError: the runs couldn't be read, or an answer isn't of the expected form.
    """
    run = call("GET", f"/repos/{repo}/actions/runs/{run_id}", None)
    try:
        query = urllib.parse.urlencode({"branch": run["head_branch"], "status": "completed", "per_page": PAGE_SIZE})
        path = f"/repos/{repo}/actions/workflows/{run['workflow_id']}/runs?{query}"
        # Newest first, so a page that holds no newer run, or isn't full, is the last one to read.
        page = 1
        while True:
            runs = call("GET", f"{path}&page={page}", None)["workflow_runs"]
            newer = [later for later in runs if later["run_number"] > run["run_number"]]
            if any(later["conclusion"] in ("success", "failure") for later in newer):
                return True
            if not newer or len(runs) < PAGE_SIZE:
                return False
            page += 1
    except (KeyError, TypeError) as error:
        raise ReportError(f"run {run_id}: the answer isn't of the expected form") from error


def read_outcome(jobs: list[Json], gates: frozenset[str]) -> Outcome:
    """Returns what the run's finished jobs say."""
    failed, without_runner = [], []
    for job in jobs:
        conclusion = job.get("conclusion")
        if job.get("name") in gates or conclusion in (None, "success", "skipped", "neutral"):
            continue
        if conclusion == "cancelled" and not job.get("runner_id") and not job.get("steps"):
            without_runner.append(job)
        else:
            failed.append(job)
    return Outcome(failed, without_runner)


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


def update_issue(call: Caller, repo: str, title: str, outcome: Outcome, run_url: str) -> str:
    """Opens, comments on or closes the issue as the outcome asks; returns what was done."""
    if not outcome.failed and outcome.without_runner:
        names = ", ".join(str(job.get("name")) for job in outcome.without_runner)
        return f"No issue changed: GitHub had no runner for {names}, so this run proves nothing."
    number = open_issue(call, repo, title)
    comments = f"/repos/{repo}/issues/{number}/comments"
    if outcome.failed:
        text = failure_text(outcome.failed, run_url)
        if number is None:
            made = call("POST", f"/repos/{repo}/issues", {"title": title, "body": text})
            return f"Opened issue #{made['number']}."
        call("POST", comments, {"body": text})
        return f"Added this run to issue #{number}."
    if number is None:
        return "Every job passed."
    call("POST", comments, {"body": f"Every job passed in [the scheduled run]({run_url})."})
    call("PATCH", f"/repos/{repo}/issues/{number}", {"state": "closed", "state_reason": "completed"})
    return f"Every job passed, so issue #{number} is closed."


def update_findings(call: Caller, repo: str, title: str, findings: str, run_url: str) -> str:
    """Opens, rewrites or closes the issue that holds the findings; returns what was done."""
    number = open_issue(call, repo, title)
    if findings.strip():
        if number is None:
            made = call("POST", f"/repos/{repo}/issues", {"title": title, "body": findings})
            return f"Opened issue #{made['number']}."
        call("PATCH", f"/repos/{repo}/issues/{number}", {"body": findings})
        return f"Issue #{number} holds this run's findings."
    if number is None:
        return "Nothing was found."
    comment = {"body": f"[The scheduled run]({run_url}) found nothing."}
    call("POST", f"/repos/{repo}/issues/{number}/comments", comment)
    call("PATCH", f"/repos/{repo}/issues/{number}", {"state": "closed", "state_reason": "completed"})
    return f"Nothing was found, so issue #{number} is closed."


def report(title: str, gates: frozenset[str], findings: pathlib.Path | None) -> int:
    """Reads this run, or its findings, and updates the issue; returns the exit status."""
    try:
        repo, run_id = os.environ["GITHUB_REPOSITORY"], os.environ["GITHUB_RUN_ID"]
        run_url = f"{os.environ['GITHUB_SERVER_URL']}/{repo}/actions/runs/{run_id}"
        if is_superseded(call_api, repo, run_id):
            done = "No issue changed: a newer run of this workflow has finished since."
        elif findings is not None:
            done = update_findings(call_api, repo, title, findings.read_text(encoding="utf-8"), run_url)
        else:
            jobs = read_pages(call_api, f"/repos/{repo}/actions/runs/{run_id}/jobs?filter=latest", "jobs")
            done = update_issue(call_api, repo, title, read_outcome(jobs, gates), run_url)
    except (KeyError, OSError, ReportError) as error:
        print(f"::error::The scheduled run couldn't be reported: {error}", file=sys.stderr)
        return 1
    print(done)
    if summary := os.environ.get("GITHUB_STEP_SUMMARY"):
        with pathlib.Path(summary).open("a", encoding="utf-8") as output:
            output.write(f"{done}\n")
    return 0


# The self-check's stand-ins.
TITLE = "Nightly checks fail"
OWN_ISSUE = {"number": 5, "title": TITLE}
PASSED = {"name": "Tests", "conclusion": "success", "runner_id": 1, "steps": [{}]}
FAILED = {"name": "Mac", "conclusion": "failure", "runner_id": 1, "steps": [{}], "html_url": "https://x/1"}
TIMED_OUT = {"name": "Mac", "conclusion": "timed_out", "runner_id": 1, "steps": [{}], "html_url": "https://x/1"}
STOPPED = {"name": "Mac", "conclusion": "cancelled", "runner_id": 1, "steps": [{}], "html_url": "https://x/1"}
NO_RUNNER = {"name": "Phone", "conclusion": "cancelled", "runner_id": 0, "steps": []}
GATE = {"name": "Gate", "conclusion": "failure", "runner_id": 1, "steps": [{}]}
REPORTING = {"name": "Report", "conclusion": None, "runner_id": 1, "steps": [{}]}

OPENS = ["POST /repos/owner/name/issues"]
COMMENTS = ["POST /repos/owner/name/issues/5/comments"]
REWRITES = ["PATCH /repos/owner/name/issues/5"]
CLOSES = [*COMMENTS, *REWRITES]


def writes_for(found: list[Json] | str, issues: list[Json]) -> list[str]:
    """Returns the writes the jobs or findings lead to, as "METHOD path", beside the open issues."""
    writes: list[str] = []

    def call(method: str, path: str, _body: Json | None) -> Any:  # noqa: ANN401 - any JSON value
        if method == "GET":
            return issues
        writes.append(f"{method} {path}")
        return {"number": 9}

    if isinstance(found, str):
        update_findings(call, "owner/name", TITLE, found, "https://x")
    else:
        update_issue(call, "owner/name", TITLE, read_outcome(found, frozenset({"Gate"})), "https://x")
    return writes


def superseded_by(*later: tuple[int, str]) -> bool:
    """Whether run number 7 counts as superseded beside these finished runs."""

    def call(_method: str, path: str, _body: Json | None) -> Any:  # noqa: ANN401 - any JSON value
        if path.endswith("/runs/70"):
            return {"workflow_id": 3, "head_branch": "main", "run_number": 7}
        first = (int(path.rpartition("&page=")[2]) - 1) * PAGE_SIZE
        page = later[first : first + PAGE_SIZE]
        return {"workflow_runs": [{"run_number": number, "conclusion": ended} for number, ended in page]}

    return is_superseded(call, "owner/name", "70")


def self_check() -> int:
    """Runs the script's own cases; returns the exit status."""
    other_title = {"number": 5, "title": "Another"}
    pull_request = OWN_ISSUE | {"pull_request": {}}
    cases: list[tuple[str, list[Json] | str, list[Json], list[str]]] = [
        ("every job passed", [PASSED, REPORTING], [], []),
        ("every job passed, issue open", [PASSED, REPORTING], [OWN_ISSUE], CLOSES),
        ("a job failed", [PASSED, FAILED, GATE], [], OPENS),
        ("a job failed again", [FAILED, GATE], [OWN_ISSUE], COMMENTS),
        ("a job timed out", [TIMED_OUT, GATE], [], OPENS),
        ("a started job was stopped", [STOPPED, GATE], [], OPENS),
        ("only a runner was missing", [PASSED, NO_RUNNER, GATE], [], []),
        ("only a runner was missing, issue open", [NO_RUNNER, GATE], [OWN_ISSUE], []),
        ("a failure beside a missing runner", [FAILED, NO_RUNNER, GATE], [], OPENS),
        ("another issue open", [FAILED], [other_title], OPENS),
        ("a pull request with the title", [FAILED], [pull_request], OPENS),
        ("findings", "A survivor", [], OPENS),
        ("findings, issue open", "A survivor", [OWN_ISSUE], REWRITES),
        ("no findings", "\n", [], []),
        ("no findings, issue open", "", [OWN_ISSUE], CLOSES),
    ]
    failures = [name for name, found, issues, expected in cases if writes_for(found, issues) != expected]
    cancelled = [(number, "cancelled") for number in range(8 + PAGE_SIZE, 8, -1)]
    superseded_cases = [
        ("no other run finished", superseded_by(), False),
        ("a report run again on the newest run", superseded_by((7, "failure"), (6, "success")), False),
        ("a newer run passed", superseded_by((8, "success"), (7, "failure")), True),
        ("a newer run failed", superseded_by((8, "failure"), (7, "success")), True),
        ("a newer run was cancelled", superseded_by((8, "cancelled")), False),
        ("a newer run failed before a page of cancelled ones", superseded_by(*cancelled, (8, "failure")), True),
        ("a page of newer runs was cancelled", superseded_by(*cancelled, (7, "success")), False),
    ]
    failures += [name for name, found, expected in superseded_cases if found is not expected]
    if "[Mac](https://x/1): failure" not in failure_text([FAILED], "https://x/run"):
        failures.append("the text names the failed job with its link")
    for failure in failures:
        print(f"Self-check failed: {failure}", file=sys.stderr)
    if not failures:
        print("Every case passed.")
    return 1 if failures else 0


def main() -> int:
    """Reports the run, or runs the self-check; returns the exit status."""
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    parser = argparse.ArgumentParser(description="Keeps one issue open while a scheduled run fails.")
    parser.add_argument("--title", required=True, help="the issue's title")
    parser.add_argument("--gate", action="append", default=[], help="a job that only reports others")
    parser.add_argument("--findings", type=pathlib.Path, help="a file with the issue's text, empty for none")
    arguments = parser.parse_args()
    return report(arguments.title, frozenset(arguments.gate), arguments.findings)


if __name__ == "__main__":
    sys.exit(main())
