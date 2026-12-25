#!/usr/bin/env python3
#
#  sync-labels.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Makes a repository's labels match the shared list and the repository's own list.

Every repository uses one set of labels (plan engineering-standards#103). Two files say which
labels a repository has, and this script is the one place that reads them:

- The shared list, engineering-standards' labels/shared-labels.toml, which each repository holds
  unchanged at .github/labels.toml. Each `[[label]]` has a `name`, a `color` and a `description`.
  A label with a `group` goes only to the repositories that take that group; every other label
  goes to every repository. `was` lists the names the label had before, so a renamed label keeps
  the issues and pull requests it is on.
- The repository's own list, .github/labels-own.toml, which may be missing. `groups` names the
  shared groups the repository takes, and its `[[label]]` entries are the labels only it needs.
  It can't change a shared label.
- `retired`, in either list, names labels that are given up for good. A retired label is deleted
  once no open issue or pull request carries it, so closed ones lose it, which can't be undone.

A name is lowercase letters, digits and hyphens, with at most one prefix before a colon, such as
`fix`, `needs-decision` or `area:core`. A colour is six lowercase hex digits. A description is
one line of at most 100 characters, GitHub's limit.

- `--check` reads the two lists and fails on a problem in them. Where the repository sets type
  labels from titles, with set-pr-type-label.sh beside check-pr-rules.py, it also fails when a
  type label that script's `--type-labels` prints is missing, so a pull request's title never
  names a label the repository lacks. It needs no network.
- `--apply` then makes the repository match, in this order: a label still under an old name is
  renamed; when the new name is there too, every issue and pull request on the old name gets
  the new one and the old one is deleted, so the new label is never deleted to make way. The
  old one is deleted only once a second reading finds nothing new on it; while more keeps
  coming it stays and the run fails. What already carries the new name is passed over, so a
  move that was cut short goes on from where it stopped. A
  missing label is created, and one with another colour, description or letter case is updated.
  A label on neither list is deleted when nothing carries it, which is read again just before
  the delete. One that something carries is left alone and fails the run: list it, name it in
  the `was` of the label that replaces it, or retire it.
  A label with a comma in its name fails the run before anything changes, since GitHub's search
  reads the comma as two labels and can't say what carries it.
  A run that fails opens one issue in the repository, "Labels don't match their lists", with what
  is wrong, or brings the open one up to date, since a failed run on main tells nobody. The next
  run that passes closes it.
- `--dry-run` prints what `--apply` would do and changes nothing.

The script takes no path: it reads the shared list from .github/labels.toml, or from its home,
labels/shared-labels.toml, in engineering-standards itself, and the scripts above from scripts/,
or from workflows/ there.

`--apply` and `--dry-run` read REPOSITORY, the owner/repo, and call the GitHub CLI, which reads
GH_TOKEN. Applying needs a token that can write issues and pull requests. The run summary lists
each change. Python 3.12 and the GitHub CLI, both on the runner.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/sync-labels.py, so change it only in engineering-standards.

Usage: sync-labels.py --check
       REPOSITORY=<owner>/<repo> GH_TOKEN=<token> sync-labels.py --apply
       REPOSITORY=<owner>/<repo> GH_TOKEN=<token> sync-labels.py --dry-run
       sync-labels.py --self-check
Run it from the repository's root.
"""

import argparse
import contextlib
import io
import json
import os
import re
import shutil
import subprocess
import sys
import time
import tomllib
import urllib.parse
from collections.abc import Callable
from dataclasses import dataclass
from pathlib import Path
from unittest.mock import patch

# The shared list: a repository's copy, or its home in engineering-standards itself.
SHARED_FILES = (Path(".github/labels.toml"), Path("labels/shared-labels.toml"))
OWN_FILE = Path(".github/labels-own.toml")
# Where the type label script and the pull request rules script sit: in a repository, or at
# their home in engineering-standards itself.
SCRIPT_FOLDERS = (Path("scripts"), Path("workflows"))
TYPE_LABEL_SCRIPT = "set-pr-type-label.sh"
RULES_SCRIPT = "check-pr-rules.py"
GH_EXECUTABLE = shutil.which("gh") or "gh"
# A name: lowercase words joined by hyphens, with at most one prefix before a colon.
NAME = re.compile(r"^[a-z0-9]+(-[a-z0-9]+)*(:[a-z0-9]+(-[a-z0-9]+)*)?$")
COLOR = re.compile(r"^[0-9a-f]{6}$")
# GitHub's limits.
MAX_NAME = 50
MAX_DESCRIPTION = 100
LABEL_KEYS = {"name", "color", "description", "was", "group"}
OWN_LABEL_KEYS = LABEL_KEYS - {"group"}
PAGE_SIZE = 100
# The pause after each write, so a long move stays under GitHub's write limit.
WRITE_PAUSE_SECONDS = 0.5
# How many times a move reads what carries the old label before it gives up.
MOVE_ROUNDS = 3
# The self-check's stand-in for GitHub takes issues with this number or a higher one as closed.
CLOSED_FROM = 100
# The one issue a failed --apply opens, its label and who opens it: the workflow's own token.
ISSUE_TITLE = "Labels don't match their lists"
ISSUE_LABEL = "ci"
ISSUE_AUTHOR = "github-actions[bot]"
# A call to the GitHub API: the method, the path and the fields, answered with the text it gave.
type Api = Callable[[str, str, dict[str, str] | None], str]


@dataclass(frozen=True)
class Label:
    """A label a list asks for: its name, colour, description, old names and group."""

    name: str
    color: str
    description: str
    was: tuple[str, ...] = ()
    group: str = ""


@dataclass(frozen=True)
class Existing:
    """A label the repository has now."""

    name: str
    color: str
    description: str


@dataclass(frozen=True)
class Step:
    """One change: `action` on the existing label `target`, for the wanted `label` if it has one."""

    action: str
    target: str
    label: Label | None = None

    def text(self) -> str:
        """Returns the step as one line a person reads."""
        wanted = self.label.name if self.label else ""
        lines = {
            "rename": f"Rename `{self.target}` to `{wanted}`",
            "move": f"Move everything on `{self.target}` to `{wanted}`, then delete `{self.target}`",
            "create": f"Create `{wanted}`",
            "update": f"Update `{self.target}` to the listed name, colour and description",
            "delete": f"Delete `{self.target}`, which is on neither list and no longer in use",
        }
        return lines[self.action]


def entry_problems(entry: dict[str, object], keys: set[str], where: str) -> list[str]:
    """Returns what is wrong with one `[[label]]` entry of the list named by `where`."""
    name = entry.get("name")
    if not isinstance(name, str) or not NAME.fullmatch(name) or len(name) > MAX_NAME:
        return [f"{where}: {name!r} is not a label name: lowercase words joined by hyphens, with one prefix at most"]
    problems = [f"{where}: {name} has the unknown key {key}" for key in sorted(set(entry) - keys)]
    color = entry.get("color")
    if not isinstance(color, str) or not COLOR.fullmatch(color):
        problems.append(f"{where}: {name} needs a color of six lowercase hex digits")
    description = entry.get("description")
    if not isinstance(description, str) or not description.strip() or "\n" in description:
        problems.append(f"{where}: {name} needs a description of one line")
    elif len(description) > MAX_DESCRIPTION:
        problems.append(f"{where}: {name}'s description is over {MAX_DESCRIPTION} characters")
    was = entry.get("was", [])
    if not isinstance(was, list) or not all(isinstance(old, str) and old for old in was):
        problems.append(f"{where}: {name}'s was must be a list of names")
    if not isinstance(entry.get("group", ""), str):
        problems.append(f"{where}: {name}'s group must be one name")
    return problems


def read_entries(data: dict[str, object], keys: set[str], where: str) -> tuple[list[Label], list[str]]:
    """Returns the labels one list holds, and what is wrong with its entries."""
    entries = data.get("label", [])
    if not isinstance(entries, list):
        return [], [f"{where}: label must be a list of [[label]] entries"]
    labels: list[Label] = []
    problems: list[str] = []
    for entry in entries:
        found = entry_problems(entry, keys, where) if isinstance(entry, dict) else [f"{where}: an entry is not a table"]
        problems += found
        if not found:
            labels.append(
                Label(
                    name=str(entry["name"]),
                    color=str(entry["color"]),
                    description=str(entry["description"]),
                    was=tuple(entry.get("was", [])),
                    group=str(entry.get("group", "")),
                )
            )
    return labels, problems


def taken_groups(own: dict[str, object], shared: list[Label]) -> tuple[set[str], list[str]]:
    """Returns the shared groups the own list takes, and a problem for each unknown one."""
    groups = own.get("groups", [])
    if not isinstance(groups, list) or not all(isinstance(group, str) for group in groups):
        return set(), ["the own list: groups must be a list of group names"]
    known = {label.group for label in shared if label.group}
    unknown = sorted(set(groups) - known)
    return set(groups), [f"the own list: no shared label has the group {group}" for group in unknown]


def clash_problems(wanted: list[Label]) -> list[str]:
    """Returns a problem for each name listed twice and each old name that can't be told apart."""
    problems: list[str] = []
    names: set[str] = set()
    for label in wanted:
        if label.name in names:
            problems.append(f"{label.name} is listed twice")
        names.add(label.name)
    old_names: set[str] = set()
    for label in wanted:
        for old in label.was:
            if old.lower() in names:
                problems.append(f"{label.name}'s old name {old} is a listed label")
            if old.lower() in old_names:
                problems.append(f"the old name {old} is given to two labels")
            old_names.add(old.lower())
    return problems


def retired_problems(names: object, wanted: list[Label], where: str) -> list[str]:
    """Returns what is wrong with one list's `retired` names, given the labels the lists hold."""
    if not isinstance(names, list) or not all(isinstance(name, str) and name for name in names):
        return [f"{where}: retired must be a list of names"]
    listed = {name.casefold() for label in wanted for name in (label.name, *label.was)}
    return [f"{where}: {name} is retired and listed" for name in names if name.casefold() in listed]


def retired_labels(shared_text: str, own_text: str) -> frozenset[str]:
    """Returns the names the two lists retire, in lowercase, once `wanted_labels` passed them."""
    lists = (tomllib.loads(shared_text), tomllib.loads(own_text))
    return frozenset(name.casefold() for data in lists for name in data.get("retired", []))


def wanted_labels(shared_text: str, own_text: str) -> tuple[list[Label], list[str]]:
    """Returns the labels the repository should have, and every problem in the two lists."""
    try:
        shared_data = tomllib.loads(shared_text)
        own_data = tomllib.loads(own_text)
    except tomllib.TOMLDecodeError as error:
        return [], [f"a list is not TOML: {error}"]
    shared, problems = read_entries(shared_data, LABEL_KEYS, "the shared list")
    own, own_problems = read_entries(own_data, OWN_LABEL_KEYS, "the own list")
    groups, group_problems = taken_groups(own_data, shared)
    unknown = sorted(set(own_data) - {"groups", "label", "retired"}) + sorted(set(shared_data) - {"label", "retired"})
    problems += own_problems + group_problems + [f"a list has the unknown key {key}" for key in unknown]
    problems += retired_problems(shared_data.get("retired", []), shared + own, "the shared list")
    problems += retired_problems(own_data.get("retired", []), shared + own, "the own list")
    wanted = [label for label in shared if not label.group or label.group in groups] + own
    return wanted, problems + clash_problems(shared + own)


def old_name_steps(label: Label, present: dict[str, Existing]) -> list[Step]:
    """Returns the steps that bring a label's old names to it, and updates `present` to match.

    A label that is already there is never deleted to make way, even while nothing carries it:
    something may take it between the plan and the change.
    """
    steps: list[Step] = []
    for old in label.was:
        old_label = present.pop(old.lower(), None)
        if old_label is None:
            continue
        if label.name in present:
            steps.append(Step("move", old_label.name, label))
            continue
        steps.append(Step("rename", old_label.name, label))
        present[label.name] = Existing(label.name, label.color, label.description)
    return steps


def plan(wanted: list[Label], existing: list[Existing], used: Callable[[str], bool]) -> tuple[list[Step], list[str]]:
    """Returns the steps that make `existing` match `wanted`, and the labels that block the run.

    `used` says whether any issue or pull request carries the existing label of that name.
    """
    present = {label.name.lower(): label for label in existing}
    steps: list[Step] = []
    for label in wanted:
        listed = Existing(label.name, label.color, label.description)
        current = present.get(label.name)
        if current is not None and Existing(current.name, current.color.lower(), current.description) != listed:
            # Before the old names move to it, so a move never names a label in another letter case.
            steps.append(Step("update", current.name, label))
            present[label.name] = listed
        steps += old_name_steps(label, present)
        if present.pop(label.name, None) is None:
            steps.append(Step("create", label.name, label))
    blocked: list[str] = []
    for leftover in present.values():
        if used(leftover.name):
            blocked.append(
                f"{leftover.name} is on neither list but issues or pull requests carry it: list it, "
                "name it in the was of the label that replaces it, or retire it"
            )
        else:
            steps.append(Step("delete", leftover.name))
    return steps, blocked


def gh_api(
    method: str,
    path: str,
    fields: dict[str, str] | None = None,
    *,
    run: Callable[..., subprocess.CompletedProcess[str]] = subprocess.run,
    pause: Callable[[float], None] = time.sleep,
) -> str:
    """Calls the GitHub API through `gh api` with the fields and returns what it printed.

    It pauses after a write that went through. `run` and `pause` stand in for the command and the
    wait in the self-check.
    """
    command = [GH_EXECUTABLE, "api", "-X", method, path]
    for key, value in (fields or {}).items():
        command += ["-f", f"{key}={value}"]
    result = run(command, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        raise RuntimeError(f"gh api {method} {path} failed: {result.stderr.strip()}")
    if method != "GET":
        pause(WRITE_PAUSE_SECONDS)
    return result.stdout


def label_path(repository: str, name: str) -> str:
    """Returns the API path of one label."""
    return f"repos/{repository}/labels/{urllib.parse.quote(name, safe='')}"


def existing_labels(repository: str, api: Api) -> list[Existing]:
    """Returns every label the repository has."""
    labels: list[Existing] = []
    page = 1
    while True:
        fields = {"per_page": str(PAGE_SIZE), "page": str(page)}
        batch = json.loads(api("GET", f"repos/{repository}/labels", fields))
        labels += [Existing(item["name"], item["color"], item["description"] or "") for item in batch]
        if len(batch) < PAGE_SIZE:
            return labels
        page += 1


def carriers(repository: str, name: str, api: Api, *, without: str = "", state: str = "all") -> list[int]:
    """Returns the numbers of the issues and pull requests in `state` that carry a label.

    Those that also carry the label `without` names are left out. GitHub's label filter can keep
    returning items a label was taken off, so an item counts only when its own labels name it.
    The name must hold no comma: GitHub's search reads one as two labels.
    """
    numbers: list[int] = []
    page = 1
    wanted = name.casefold()
    skipped = without.casefold()
    while True:
        fields = {"labels": name, "state": state, "per_page": str(PAGE_SIZE), "page": str(page)}
        batch = json.loads(api("GET", f"repos/{repository}/issues", fields))
        for item in batch:
            held = {label["name"].casefold() for label in item["labels"]}
            if wanted in held and skipped not in held:
                numbers.append(item["number"])
        if len(batch) < PAGE_SIZE:
            return numbers
        page += 1


def late_carriers(read: Callable[[], list[int]], give: Callable[[int], None]) -> list[int]:
    """Gives the new label to all that `read` finds, and returns those found after the last round.

    `read` returns what carries the old label now. It is read again after each round, since
    someone can put the old label on an issue while the round runs, and deleting the old label
    would then take it off an issue that never got the new one. An empty answer says the last
    reading found nothing new, so everything read carries the new label.
    """
    done: set[int] = set()
    for _ in range(MOVE_ROUNDS):
        fresh = [number for number in read() if number not in done]
        if not fresh:
            return []
        for number in fresh:
            give(number)
            done.add(number)
    return [number for number in read() if number not in done]


def move_carriers(repository: str, old_name: str, new_name: str, api: Api) -> None:
    """Puts the new label on all that carries the old one, and fails while more keeps coming.

    What already carries the new label is passed over, so a move that was cut short goes on from
    where it stopped.
    """

    def give(number: int) -> None:
        api("POST", f"repos/{repository}/issues/{number}/labels", {"labels[]": new_name})

    late = late_carriers(lambda: carriers(repository, old_name, api, without=new_name), give)
    if late:
        raise RuntimeError(
            f"{old_name} kept landing on new issues or pull requests during its move to {new_name}, "
            f"last on {late[0]}: it is left in place, so run this again"
        )


def apply_step(repository: str, step: Step, api: Api) -> None:
    """Makes one change in the repository."""
    label = step.label
    if step.action == "delete" or label is None:
        api("DELETE", label_path(repository, step.target), None)
        return
    listed = {"color": label.color, "description": label.description}
    if step.action == "create":
        api("POST", f"repos/{repository}/labels", {"name": label.name, **listed})
    elif step.action == "move":
        move_carriers(repository, step.target, label.name, api)
        api("DELETE", label_path(repository, step.target), None)
    else:
        api("PATCH", label_path(repository, step.target), {"new_name": label.name, **listed})


def report(lines: list[str]) -> None:
    """Prints the lines, and adds them to the run summary where there is one."""
    print("\n".join(lines))
    summary = os.environ.get("GITHUB_STEP_SUMMARY")
    if summary:
        with open(summary, "a", encoding="utf-8") as file:
            file.write("\n".join(f"- {line}" for line in lines) + "\n")


def comma_problems(existing: list[Existing]) -> list[str]:
    """Returns a problem for each existing label whose name holds a comma.

    GitHub's search reads a comma as two labels, so what carries such a label can't be looked up.
    """
    return [
        f"{label.name} has a comma in its name, so what carries it can't be looked up: rename or delete it by hand"
        for label in existing
        if "," in label.name
    ]


def sync(
    repository: str, wanted: list[Label], retired: frozenset[str] = frozenset(), *, write: bool, api: Api = gh_api
) -> list[str]:
    """Makes the repository's labels match `wanted`, or only says how with `write` False.

    Returns what it couldn't do, one line for each label.
    A label `retired` names is in use only while something open carries it.
    """
    existing = existing_labels(repository, api)
    unreadable = comma_problems(existing)
    if unreadable:
        return unreadable

    def used(name: str) -> bool:
        return bool(carriers(repository, name, api, state="open" if name.casefold() in retired else "all"))

    steps, blocked = plan(wanted, existing, used)
    for step in steps:
        # Someone can put the label to use between the plan and this step, so it is read again.
        if write and step.action == "delete" and used(step.target):
            blocked.append(
                f"{step.target} is on neither list and was put on an issue or pull request during "
                "this run, so it is kept: list it, or name it in the was of the label that replaces it"
            )
            continue
        if write:
            apply_step(repository, step, api)
        report([step.text() + ("" if write else " (dry run)")])
    if not steps:
        report([f"All {len(wanted)} labels already match the lists."])
    return blocked


def open_issue(issues: str, api: Api) -> int | None:
    """Returns the number of the open issue that tells about a failed run, or None."""
    page = 1
    while True:
        fields = {"state": "open", "creator": ISSUE_AUTHOR, "per_page": str(PAGE_SIZE), "page": str(page)}
        listed = json.loads(api("GET", issues, fields))
        for issue in listed:
            if issue["title"] == ISSUE_TITLE:
                return issue["number"]
        if len(listed) < PAGE_SIZE:
            return None
        page += 1


def update_issue(repository: str, problems: list[str], run_link: str, api: Api = gh_api) -> None:
    """Opens or updates the issue that says what is wrong, and closes it when nothing is."""
    issues = f"repos/{repository}/issues"
    number = open_issue(issues, api)
    if not problems:
        if number is not None:
            api("PATCH", f"{issues}/{number}", {"state": "closed", "state_reason": "completed"})
        return
    lines = ["The Labels workflow couldn't make the labels match their lists:", ""]
    lines += [f"- {line}" for line in problems]
    lines += ["", f"From [this run]({run_link}). The next run that passes closes this issue."]
    body = "\n".join(lines)
    if number is None:
        fields = {"title": ISSUE_TITLE, "body": body}
        # GitHub makes a label an issue names when there is none, and only the lists may do that.
        if any(label.name == ISSUE_LABEL for label in existing_labels(repository, api)):
            fields["labels[]"] = ISSUE_LABEL
        api("POST", issues, fields)
    else:
        api("PATCH", f"{issues}/{number}", {"body": body})


@dataclass
class FakeRepository:
    """Stands in for the GitHub API in the self-check, and keeps the writes it was asked for.

    `readings` holds, for a label, what each reading of its carriers finds: issue numbers and the
    labels each issue has. The last reading repeats. Issues from CLOSED_FROM on are closed.
    `failure_open` says whether issue 9 already tells about an earlier run that failed.
    """

    labels: list[Existing]
    readings: dict[str, list[dict[int, list[str]]]]
    writes: list[str]
    failure_open: bool = False

    def __call__(self, method: str, path: str, fields: dict[str, str] | None = None) -> str:
        """Answers a read from what it holds, and notes a write."""
        if method != "GET":
            self.writes.append(f"{method} {path.removeprefix('repos/owner/repo/')}")
            return ""
        if path.endswith("/labels"):
            return json.dumps(
                [{"name": label.name, "color": label.color, "description": label.description} for label in self.labels]
            )
        if "creator" in (fields or {}):
            return json.dumps([{"number": 9, "title": ISSUE_TITLE}] if self.failure_open else [])
        left = self.readings.get((fields or {})["labels"], [])
        found = left.pop(0) if len(left) > 1 else (left[0] if left else {})
        if (fields or {})["state"] == "open":
            found = {number: names for number, names in found.items() if number < CLOSED_FROM}
        return json.dumps(
            [{"number": number, "labels": [{"name": name} for name in names]} for number, names in found.items()]
        )


def missing_type_labels(wanted: list[Label]) -> list[str]:
    """Returns a problem for each type label a title can name that no list holds.

    Only where the repository sets type labels from titles: the rules script prints them.
    """
    folder = next((path for path in SCRIPT_FOLDERS if (path / TYPE_LABEL_SCRIPT).is_file()), None)
    if folder is None:
        return []
    rules_script = folder / RULES_SCRIPT
    command = [sys.executable, "-I", str(rules_script), "--type-labels"]
    result = subprocess.run(command, capture_output=True, text=True, check=False)
    if result.returncode != 0:
        return [f"{rules_script} --type-labels failed: {result.stderr.strip()}"]
    names = {label.name for label in wanted}
    return [
        f"{rules_script} sets the type label {name}, which no list holds"
        for name in result.stdout.split()
        if name not in names
    ]


def write_pauses(method: str, code: int) -> object:
    """Calls the API with a command that ends with `code`: the waits it made, or that it failed."""
    waits: list[float] = []

    def run(command: list[str], **_: object) -> subprocess.CompletedProcess[str]:
        return subprocess.CompletedProcess(command, code, "", "refused")

    try:
        gh_api(method, "repos/owner/repo/labels", run=run, pause=waits.append)
    except RuntimeError:
        return "failed", waits
    return waits


def issue_writes(problems: list[str], *open_titles: str, label: str = ISSUE_LABEL) -> list[str]:
    """The writes that telling about the problems makes, with these issues open and this label."""
    writes: list[str] = []

    def api(method: str, path: str, fields: dict[str, str] | None = None) -> str:
        if path.endswith("/labels"):
            return json.dumps([{"name": label, "color": "ffffff", "description": None}])
        if method == "GET":
            start = (int((fields or {})["page"]) - 1) * PAGE_SIZE
            numbered = [{"number": index, "title": title} for index, title in enumerate(open_titles, 1)]
            return json.dumps(numbered[start : start + PAGE_SIZE])
        writes.append(f"{method} {path.removeprefix('repos/owner/repo/')} {' '.join(sorted(fields or {}))}")
        return ""

    update_issue("owner/repo", problems, "https://example.com/run", api)
    return writes


def run_writes(
    problems: list[str], *labels: str, unused: str = "", write: bool, failure_open: bool = False
) -> list[str]:
    """The writes a whole run makes with these problems in the lists, which want no label.

    The repository's issue 1 carries each of the labels, and nothing carries the unused one.
    """
    existing = [Existing(name, "ffffff", "") for name in (*labels, unused) if name]
    fake = FakeRepository(existing, {name: [{1: [name]}] for name in labels}, [], failure_open)
    mode = "--apply" if write else "--dry-run"
    with patch.dict(os.environ, REPOSITORY="owner/repo"), contextlib.redirect_stdout(io.StringIO()):
        main([mode], read=lambda: ([], frozenset(), problems), api=fake)
    return fake.writes


def self_check() -> int:
    """Runs the script's own cases and returns 1 when one fails."""
    old_name = "type:fix"
    text = "A fix"
    takes = 'groups = ["review-flow"]\n'
    renamed = f"rename {old_name}"
    fix = f'[[label]]\nname = "fix"\ncolor = "d73a4a"\ndescription = "{text}"\nwas = ["{old_name}", "bug"]\n'
    hold = '[[label]]\nname = "hold"\ncolor = "d93f0b"\ndescription = "Hold it"\ngroup = "review-flow"\n'
    area = '[[label]]\nname = "area:core"\ncolor = "5319e7"\ndescription = "The core"\n'
    fix_label = Label("fix", "d73a4a", text, (old_name, "bug"))

    def names(shared: str, own: str) -> list[str]:
        return [label.name for label in wanted_labels(shared, own)[0]]

    def problems(shared: str, own: str = "") -> list[str]:
        return wanted_labels(shared, own)[1]

    def steps(existing: list[Existing], used: set[str]) -> list[str]:
        found, blocked = plan([fix_label], existing, lambda name: name in used)
        return [f"{step.action} {step.target}" for step in found] + [f"blocked {line.split()[0]}" for line in blocked]

    def moved(readings: list[list[int]]) -> tuple[list[int], list[int]]:
        given: list[int] = []
        left = iter(readings)
        late = late_carriers(lambda: next(left), given.append)
        return given, late

    def synced(
        labels: list[Existing], readings: dict[str, list[dict[int, list[str]]]], *retired: str
    ) -> tuple[object, list[str]]:
        """Runs a whole sync against a fake repository: how it ended, and the writes it made."""
        fake = FakeRepository(labels, readings, [])
        try:
            with contextlib.redirect_stdout(io.StringIO()):
                result: object = len(sync("owner/repo", [fix_label], frozenset(retired), write=True, api=fake))
        except RuntimeError:
            result = "stopped"
        return result, fake.writes

    def carried(*numbers: int) -> dict[int, list[str]]:
        return {number: [old_name] for number in numbers}

    longest = "a" * MAX_NAME
    old = Existing(old_name, "ededed", "")
    new = Existing("fix", "d73a4a", text)
    # Each case: its name, what was found, and what is expected.
    cases: list[tuple[str, object, object]] = [
        ("a shared label goes to every repository", names(fix, ""), ["fix"]),
        ("a group's label stays out unless taken", names(fix + hold, ""), ["fix"]),
        ("a taken group's label comes in", names(fix + hold, takes), ["fix", "hold"]),
        ("an own label is added", names(fix, area), ["fix", "area:core"]),
        ("good lists have no problem", problems(fix + hold, takes + area), []),
        ("an unknown group is a problem", len(problems(fix, takes)), 1),
        ("an own label can't repeat a shared one", len(problems(fix, fix.replace(', "bug"', ""))), 2),
        ("an own label can't have a group", len(problems(fix, hold)), 1),
        ("a name with a space is a problem", len(problems(fix.replace('"fix"', '"flaky test"'))), 1),
        ("a name in capitals is a problem", len(problems(fix.replace('"fix"', '"Fix"'))), 1),
        ("a colour with a hash is a problem", len(problems(fix.replace("d73a4a", "#d73a4"))), 1),
        ("an empty description is a problem", len(problems(fix.replace(text, " "))), 1),
        ("a long description is a problem", len(problems(fix.replace(text, "word " * 21))), 1),
        ("an old name that is a label is a problem", len(problems(fix + area.replace("area:core", "bug"))), 1),
        ("an unknown key is a problem", len(problems(fix + 'colour = "d73a4a"\n')), 1),
        ("a name at the length limit is fine", names(fix.replace('"fix"', f'"{longest}"'), ""), [longest]),
        ("a name over the length limit is a problem", len(problems(fix.replace('"fix"', f'"{longest}a"'))), 1),
        ("a description with a newline is a problem", len(problems(fix.replace(text, "A\\nfix"))), 1),
        ("old names that are not a list are a problem", len(problems(fix.replace('["type:fix", "bug"]', '"bug"'))), 1),
        ("an empty old name is a problem", len(problems(fix.replace('"bug"', '""'))), 1),
        ("broken TOML is a problem", len(problems("[[label")), 1),
        ("a matching label needs nothing", steps([new], set()), []),
        ("a missing label is created", steps([], set()), ["create fix"]),
        ("another colour is updated", steps([Existing("fix", "FFFFFF", text)], set()), ["update fix"]),
        ("another letter case is updated", steps([Existing("Fix", "d73a4a", text)], set()), ["update Fix"]),
        ("an old name is renamed", steps([old], {old_name}), [renamed]),
        ("an unused new name is kept and the old one merged", steps([old, new], {old_name}), ["move type:fix"]),
        ("two used names are merged", steps([old, new], {old_name, "fix"}), ["move type:fix"]),
        (
            "two old names: one renamed, one merged",
            steps([old, Existing("bug", "d73a4a", "")], {old_name, "bug"}),
            [renamed, "move bug"],
        ),
        (
            "an unlisted unused label is deleted",
            steps([new, Existing("wontfix", "ffffff", "")], set()),
            ["delete wontfix"],
        ),
        (
            "an unlisted used label blocks",
            steps([new, Existing("wontfix", "ffffff", "")], {"wontfix"}),
            ["blocked wontfix"],
        ),
        ("a move reads again and finds nothing new", moved([[1, 2], [1, 2]]), ([1, 2], [])),
        ("a move takes in what was labelled meanwhile", moved([[1], [1, 2], [1, 2]]), ([1, 2], [])),
        (
            "a move that never settles says what came late",
            moved([[1], [1, 2], [1, 2, 3], [1, 2, 3, 4]]),
            ([1, 2, 3], [4]),
        ),
        (
            "another letter case is fixed before an old name moves to it",
            steps([old, Existing("Fix", "d73a4a", text)], {old_name}),
            ["update Fix", "move type:fix"],
        ),
        ("a name with a comma stops the run", len(comma_problems([new, Existing("a,b", "ffffff", "")])), 1),
        (
            "a name with a comma stops a sync before any write",
            synced([old, new, Existing("a,b", "ffffff", "")], {old_name: [carried(1)]}),
            (1, []),
        ),
        (
            "a settled move labels each carrier and deletes the old name",
            synced([old, new], {old_name: [carried(1, 2)]}),
            (0, ["POST issues/1/labels", "POST issues/2/labels", "DELETE labels/type%3Afix"]),
        ),
        (
            "a move passes over what already carries the new name",
            synced([old, new], {old_name: [{1: [old_name, "Fix"], 2: [old_name]}]}),
            (0, ["POST issues/2/labels", "DELETE labels/type%3Afix"]),
        ),
        (
            "a move that never settles stops and keeps the old name",
            synced([old, new], {old_name: [carried(1), carried(1, 2), carried(1, 2, 3), carried(1, 2, 3, 4)]}),
            ("stopped", ["POST issues/1/labels", "POST issues/2/labels", "POST issues/3/labels"]),
        ),
        (
            "an unlisted label put to use during the run is kept",
            synced([new, Existing("wontfix", "ffffff", "")], {"wontfix": [{}, {5: ["wontfix"]}]}),
            (1, []),
        ),
        (
            "an unlisted label GitHub's filter still finds on an item that lost it is deleted",
            synced([new, Existing("wontfix", "ffffff", "")], {"wontfix": [{5: ["fix"]}]}),
            (0, ["DELETE labels/wontfix"]),
        ),
        (
            "an unlisted label on a closed issue is kept",
            synced([new, Existing("wontfix", "ffffff", "")], {"wontfix": [{CLOSED_FROM: ["wontfix"]}]}),
            (1, []),
        ),
        (
            "a retired label only closed issues carry is deleted",
            synced([new, Existing("Wontfix", "ffffff", "")], {"Wontfix": [{CLOSED_FROM: ["Wontfix"]}]}, "wontfix"),
            (0, ["DELETE labels/Wontfix"]),
        ),
        (
            "a retired label something open carries is kept",
            synced([new, Existing("wontfix", "ffffff", "")], {"wontfix": [{5: ["wontfix"]}]}, "wontfix"),
            (1, []),
        ),
        (
            "both lists' retired names are read",
            retired_labels('retired = ["Old"]', 'retired = ["gone"]'),
            {"old", "gone"},
        ),
        ("a retired name is no problem", problems('retired = ["gone"]\n' + fix, 'retired = ["old"]'), []),
        ("a listed label can't be retired", len(problems('retired = ["Fix"]\n' + fix)), 1),
        ("a label's old name can't be retired", len(problems(fix, 'retired = ["bug"]')), 1),
        ("retired names that aren't a list are a problem", len(problems('retired = "gone"\n' + fix)), 1),
        ("a failed run opens an issue", issue_writes(["wrong"], "Another"), ["POST issues body labels[] title"]),
        (
            "the issue makes no label the repository lacks",
            issue_writes(["wrong"], label="other"),
            ["POST issues body title"],
        ),
        (
            "a failed run updates the open issue",
            issue_writes(["wrong"], "Another", ISSUE_TITLE),
            ["PATCH issues/2 body"],
        ),
        (
            "the open issue is found on a later page",
            issue_writes(["wrong"], *["Another"] * PAGE_SIZE, ISSUE_TITLE),
            [f"PATCH issues/{PAGE_SIZE + 1} body"],
        ),
        ("a run with a blocked label tells about it", run_writes([], "wontfix", write=True), ["POST issues"]),
        ("a run removes a label no list names", run_writes([], unused="old", write=True), ["DELETE labels/old"]),
        (
            "a run with a problem in the lists only tells about it",
            run_writes(["bad"], unused="old", write=True),
            ["POST issues"],
        ),
        ("a run that passes closes the issue", run_writes([], write=True, failure_open=True), ["PATCH issues/9"]),
        ("a dry run closes nothing", run_writes([], write=False, failure_open=True), []),
        ("a dry run tells nobody", run_writes([], "wontfix", write=False), []),
        ("a run that passes closes it", issue_writes([], ISSUE_TITLE), ["PATCH issues/1 state state_reason"]),
        ("a run that passes with no issue open does nothing", issue_writes([], "Another"), []),
        ("a write that went through is followed by a pause", write_pauses("POST", 0), [WRITE_PAUSE_SECONDS]),
        ("a read is followed by no pause", write_pauses("GET", 0), []),
        ("a refused write fails with no pause", write_pauses("POST", 1), ("failed", [])),
        ("a label's path is escaped", label_path("owner/repo", "flaky test"), "repos/owner/repo/labels/flaky%20test"),
    ]
    failed = [f"{name}: expected {expected}, found {found}" for name, found, expected in cases if found != expected]
    for line in failed:
        print(f"FAIL {line}", file=sys.stderr)
    print(f"{len(cases) - len(failed)} of {len(cases)} cases passed")
    return 1 if failed else 0


def read_lists() -> tuple[list[Label], frozenset[str], list[str]]:
    """Reads the two lists from disk: the wanted labels, the retired names and every problem."""
    shared = next((path for path in SHARED_FILES if path.is_file()), None)
    if shared is None:
        return [], frozenset(), [f"{SHARED_FILES[0]} is missing: it is the shared label list"]
    own_text = OWN_FILE.read_text(encoding="utf-8") if OWN_FILE.is_file() else ""
    shared_text = shared.read_text(encoding="utf-8")
    wanted, problems = wanted_labels(shared_text, own_text)
    if problems:
        return wanted, frozenset(), problems
    return wanted, retired_labels(shared_text, own_text), missing_type_labels(wanted)


def run(
    repository: str,
    lists: tuple[list[Label], frozenset[str], list[str]],
    *,
    write: bool,
    api: Api = gh_api,
) -> int:
    """Syncs the labels, says what it couldn't do, and returns the exit status.

    The lists are read_lists' answer. Lists with a problem change no label.
    """
    wanted, retired, blocked = lists
    if not blocked:
        try:
            blocked = sync(repository, wanted, retired, write=write, api=api)
        except RuntimeError as error:
            blocked = [str(error)]
    for line in blocked:
        print(f"::error::{line}")
    if write:
        server = os.environ.get("GITHUB_SERVER_URL", "https://github.com")
        run_link = f"{server}/{repository}/actions/runs/{os.environ.get('GITHUB_RUN_ID', '')}"
        try:
            update_issue(repository, blocked, run_link, api)
        except RuntimeError as error:
            print(f"::error::The issue that tells about this run couldn't be brought up to date: {error}")
            return 1
    return 1 if blocked else 0


def main(
    words: list[str] | None = None,
    *,
    read: Callable[[], tuple[list[Label], frozenset[str], list[str]]] | None = None,
    api: Api = gh_api,
) -> int:
    """Runs the check, the sync, the dry run or the self-check the arguments ask for."""
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    for flag in ("--check", "--apply", "--dry-run", "--self-check"):
        mode.add_argument(flag, action="store_true")
    arguments = parser.parse_args(words)
    if arguments.self_check:
        return self_check()
    lists = (read or read_lists)()
    if arguments.check:
        wanted, _, problems = lists
        for line in problems:
            print(f"::error::{line}")
        if not problems:
            print(f"The lists hold {len(wanted)} labels for this repository, with no problem.")
        return 1 if problems else 0
    repository = os.environ.get("REPOSITORY", "")
    if not repository:
        print("::error::REPOSITORY is the owner/repo whose labels to set")
        return 1
    return run(repository, lists, write=arguments.apply, api=api)


if __name__ == "__main__":
    sys.exit(main())
