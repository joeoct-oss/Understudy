#!/usr/bin/env python3
#
#  mark-conflicts.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Puts the `conflict` label on each open pull request that conflicts with main.

A conflict usually appears when another pull request merges, so nothing on the pull request itself
changes, no check runs, and it waits unseen (Yousef, 2026-12-25). A repository's workflow runs this
script on every push to main and on every push to a pull request:

- An open pull request into the default branch that GitHub can't merge gets the label. One that
  can be merged again loses it.
- GitHub works out whether a branch merges only when asked, and answers "unknown" until it has. So
  the script asks again every POLL_SECONDS, up to READS times. A pull request still unknown then
  keeps the label it has or hasn't, and the summary names it: the next push asks again.
- Only the label is set. Nothing is commented, closed or pushed.

It runs no code from a pull request. It calls the GitHub CLI, which reads GH_TOKEN: the run's own
token, with leave to write pull requests, is enough, and a label it sets starts no workflow.
Python 3.12 and the GitHub CLI, both on the runner.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/mark-conflicts.py, so change it only in engineering-standards.

Usage: mark-conflicts.py               reads GH_TOKEN and GITHUB_REPOSITORY (owner/name)
       mark-conflicts.py --self-check  runs its own cases and exits
"""

import contextlib
import io
import json
import os
import shutil
import subprocess
import sys
import time
from collections.abc import Callable
from typing import Any, NamedTuple

LABEL = "conflict"
GITHUB_CLI = shutil.which("gh") or "gh"
# How often GitHub is asked while it still works out an answer, and how long between two asks.
READS = 6
POLL_SECONDS = 10
# GitHub's words for a pull request that can't be merged, and for one it hasn't worked out yet.
CONFLICTING = "CONFLICTING"
UNKNOWN = "UNKNOWN"
# What gh adds to its message when what it asked for doesn't exist.
GONE = "(HTTP 404)"
QUERY = """
query($owner: String!, $name: String!, $after: String) {
  repository(owner: $owner, name: $name) {
    defaultBranchRef { name }
    pullRequests(states: OPEN, first: 50, after: $after) {
      pageInfo { hasNextPage endCursor }
      nodes { number baseRefName mergeable labels(first: 100) { nodes { name } } }
    }
  }
}
"""
# Runs the GitHub CLI with the arguments given and returns what it printed.
type GitHubCall = Callable[[list[str]], str]


class ConflictError(Exception):
    """A call that failed or an answer that can't be read, with a reason a person can act on."""


class PullRequest(NamedTuple):
    """An open pull request into the default branch, as GitHub sees it now."""

    number: int
    mergeable: str
    labelled: bool


def run_gh(arguments: list[str]) -> str:
    """Runs the GitHub CLI and returns what it printed.

    Raises:
        ConflictError: the call failed.
    """
    # The arguments are this script's own: fixed API paths, its query and numbers GitHub gave.
    result = subprocess.run([GITHUB_CLI, *arguments], capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise ConflictError(f"gh {arguments[0]} {arguments[1]} failed: {result.stderr.strip()}")
    return result.stdout


def open_pull_requests(repository: str, call: GitHubCall) -> list[PullRequest]:
    """Returns the open pull requests into the default branch.

    Raises:
        ConflictError: the read failed, or its answer isn't what GitHub documents.
    """
    owner, _, name = repository.partition("/")
    found: list[PullRequest] = []
    after = None
    while True:
        arguments = ["api", "graphql", "-f", f"query={QUERY}", "-f", f"owner={owner}", "-f", f"name={name}"]
        if after is not None:
            arguments += ["-f", f"after={after}"]
        try:
            answer: dict[str, Any] = json.loads(call(arguments))["data"]["repository"]
            main = answer["defaultBranchRef"]["name"]
            page = answer["pullRequests"]
            found += [
                PullRequest(
                    pull["number"],
                    pull["mergeable"],
                    any(label["name"] == LABEL for label in pull["labels"]["nodes"]),
                )
                for pull in page["nodes"]
                if pull["baseRefName"] == main
            ]
            if not page["pageInfo"]["hasNextPage"]:
                return found
            after = page["pageInfo"]["endCursor"]
        except (KeyError, TypeError, ValueError) as error:
            raise ConflictError(f"GitHub's answer can't be read: {error!r}") from error


def settled_pull_requests(repository: str, call: GitHubCall, pause: Callable[[float], None]) -> list[PullRequest]:
    """Returns the open pull requests once GitHub knows about each, or after the last read."""
    pulls = open_pull_requests(repository, call)
    for _ in range(READS - 1):
        if all(pull.mergeable != UNKNOWN for pull in pulls):
            break
        pause(POLL_SECONDS)
        pulls = open_pull_requests(repository, call)
    return pulls


def remove_label(path: str, call: GitHubCall) -> None:
    """Takes the label off; one that another run took off meanwhile is fine.

    Raises:
        ConflictError: the write failed.
    """
    try:
        call(["api", "-X", "DELETE", path, "--silent"])
    except ConflictError as error:
        if GONE not in str(error):
            raise


def mark(repository: str, call: GitHubCall, pause: Callable[[float], None]) -> list[str]:
    """Sets the label on each open pull request, and returns a line for each change or unknown.

    Raises:
        ConflictError: a read or a write failed.
    """
    lines: list[str] = []
    for pull in settled_pull_requests(repository, call, pause):
        labels = f"repos/{repository}/issues/{pull.number}/labels"
        if pull.mergeable == UNKNOWN:
            lines.append(f"#{pull.number}: GitHub doesn't know yet whether it conflicts, so its label stays as it is.")
        elif pull.mergeable == CONFLICTING and not pull.labelled:
            call(["api", "-X", "POST", labels, "-f", f"labels[]={LABEL}", "--silent"])
            lines.append(f"#{pull.number}: conflicts with main, so it has the {LABEL} label.")
        elif pull.mergeable != CONFLICTING and pull.labelled:
            remove_label(f"{labels}/{LABEL}", call)
            lines.append(f"#{pull.number}: merges cleanly again, so the {LABEL} label is off.")
    return lines or ["Every open pull request's label is right already."]


# The self-check's stand-in for GitHub and its cases.


class CaseGitHub:
    """A stand-in for the GitHub CLI: it gives each reading in turn, and keeps each write.

    A reading maps a pull request's number to its base, what GitHub says of it and its labels. The
    last reading repeats. `size` is how many pull requests one page holds,
    and `failure` is how gh says that a write failed, if it does.
    """

    def __init__(self, *readings: dict[int, tuple[str, str, list[str]]], size: int = 50, failure: str = "") -> None:
        self.readings = list(readings)
        self.failure = failure
        self.size = size
        self.writes: list[str] = []

    def call(self, arguments: list[str]) -> str:
        """Answers one call as GitHub would."""
        if arguments[1] != "graphql":
            self.writes.append(f"{arguments[2]} {arguments[3].removeprefix('repos/owner/name/issues/')}")
            if self.failure:
                raise ConflictError(f"gh api failed: {self.failure}")
            return ""
        after = next((word.removeprefix("after=") for word in arguments if word.startswith("after=")), "0")
        end = int(after) + self.size
        more = end < len(self.readings[0])
        nodes = [
            {
                "number": number,
                "baseRefName": base,
                "mergeable": state,
                "labels": {"nodes": [{"name": label} for label in labels]},
            }
            for number, (base, state, labels) in list(self.readings[0].items())[int(after) : end]
        ]
        if not more and len(self.readings) > 1:
            self.readings.pop(0)
        page = {"pageInfo": {"hasNextPage": more, "endCursor": str(end)}, "nodes": nodes}
        return json.dumps({"data": {"repository": {"defaultBranchRef": {"name": "main"}, "pullRequests": page}}})


def self_check() -> int:
    """Runs the script's own cases and returns 1 when one fails."""
    clean = "MERGEABLE"
    conflicting = {5: ("main", CONFLICTING, ["fix"])}
    unknown = {5: ("main", UNKNOWN, ["fix"])}
    two = {5: ("main", clean, []), 6: ("main", CONFLICTING, [])}
    # Each case: its name, what GitHub says, the writes it expects and how many waits.
    cases = [
        ("one that conflicts gets the label", CaseGitHub(conflicting), ["POST 5/labels"], 0),
        ("one labelled already gets no second one", CaseGitHub({5: ("main", CONFLICTING, [LABEL])}), [], 0),
        ("one that merges again loses it", CaseGitHub({5: ("main", clean, [LABEL])}), [f"DELETE 5/labels/{LABEL}"], 0),
        ("one that merges and has none is left", CaseGitHub({5: ("main", clean, [])}), [], 0),
        ("one into another branch is left", CaseGitHub({5: ("release/1", CONFLICTING, [])}), [], 0),
        ("GitHub is asked again until it knows", CaseGitHub(unknown, unknown, conflicting), ["POST 5/labels"], 2),
        ("one that stays unknown keeps its label", CaseGitHub({5: ("main", UNKNOWN, [LABEL])}), [], READS - 1),
        ("one on a later page is read too", CaseGitHub(two, size=1), ["POST 6/labels"], 0),
    ]
    problems: list[str] = []
    for name, github, expected, waits in cases:
        waited: list[float] = []
        mark("owner/name", github.call, waited.append)
        if github.writes != expected or len(waited) != waits:
            problems.append(f"{name}: wrote {github.writes} after {len(waited)} waits")
    try:
        mark("owner/name", lambda _: json.dumps({"data": {"repository": None}}), lambda _: None)
        problems.append("an answer that can't be read fails the run")
    except ConflictError:
        pass
    for status, gone in ((GONE, True), ("(HTTP 502)", False)):
        github = CaseGitHub({5: ("main", clean, [LABEL])}, failure=status)
        try:
            went_on = bool(mark("owner/name", github.call, lambda _: None))
        except ConflictError:
            went_on = False
        if went_on != gone:
            problems.append(f"a removal that ends in {status}: went on is {went_on}")
    with contextlib.redirect_stdout(io.StringIO()) as printed:
        report(["a line"], "")
    if "a line" not in printed.getvalue():
        problems.append("each line is printed")
    for problem in problems:
        print(f"::error::self-check: {problem}", file=sys.stderr)
    if problems:
        return 1
    print("mark-conflicts self-check: passed")
    return 0


def report(lines: list[str], summary: str) -> None:
    """Prints the lines, and adds them to the run summary at that path where there is one."""
    print("\n".join(lines))
    if summary:
        with open(summary, "a", encoding="utf-8") as file:
            file.write("\n".join(f"- {line}" for line in lines) + "\n")


def main() -> int:
    """Marks the repository's pull requests, or runs the self-check."""
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    if sys.argv[1:]:
        print("Usage: mark-conflicts.py [--self-check]", file=sys.stderr)
        return 2
    repository = os.environ.get("GITHUB_REPOSITORY", "")
    if repository.count("/") != 1:
        print("::error::GITHUB_REPOSITORY must be owner/name", file=sys.stderr)
        return 1
    try:
        report(mark(repository, run_gh, time.sleep), os.environ.get("GITHUB_STEP_SUMMARY", ""))
    except ConflictError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
