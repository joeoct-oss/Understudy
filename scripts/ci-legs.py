#!/usr/bin/env python3
#
#  ci-legs.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Decides which legs of a repository's checks a pull request's run needs.

A change then runs only the checks that read the files it touched (Yousef, 2026-11-27). The legs,
the check run each one reports, and the rules that say which files each leg reads live in the
repository's own .github/ci-legs.toml, their one home; this script is the engine, the same in
every repository. SETTINGS_HELP below says what that file holds.

A leg is skipped in two cases:
- Nothing it reads changed in the pull request: every file in the diff from the base is one no
  leg reads (Markdown, review tool config and the like) or one only other legs read.
- It already passed on an earlier commit of this pull request, and nothing it reads changed
  since, on the pull request or on the base (base_changes). For a leg marked
  `since_latest_release`, whose checks compare with the latest release, a pass counts only from a
  workflow run begun after that release was published, and a release tagged on the base since
  counts as a change it reads. This is what a merge from main that brings only Markdown or config
  gets: the tests that passed before the merge stay valid. The earlier commits are the pull
  request's own, followed by first parent from the head, newest first, up to MAX_COMMITS; the
  result is the leg's check run on that commit, made by GitHub Actions and read with the run's
  GITHUB_TOKEN. A leg marked `never_reused` always runs when it reads a change.
A file that no rule names reads as every leg's, so a new kind of file runs everything until it is
given a rule. A push to main, or any failure to read the diff, runs every leg. A merge group in
main's merge queue is read as a pull request is, its base the main commit it was built on; its
earlier commits are the queue entries ahead of it, whose passes count as a pull request's own do.
A leg marked `merge_group_reuse` can also reuse the pass on the head of the pull request the group
was made for (named in MERGE_GROUP_REF), when nothing the leg reads differs between that head and
the group, on either side or on the base since the pull request forked (Yousef, 2026-11-29). A
leg with `runs_with` runs whenever one of the legs it names runs, such as a build whose products
those legs test.

A repository may name older Swift versions that no pull request runs, and the leg whose reads
decide them (both settings optional). A pass reused for that leg doesn't cover them, so
`older-swift` is true when the leg reads a file the change touches, whether or not it reuses a
pass; the repository's own workflow decides where they run. A repository that names none gets
no `older-swift` output and no line about them.

Writes `<leg>=true|false` lines, and `older-swift=true|false` when the settings name older
versions, to GITHUB_OUTPUT and a table of the decisions to GITHUB_STEP_SUMMARY, when those are
set. Python 3.12, nothing else.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/ci-legs.py, so change it only in engineering-standards.

Usage: ci-legs.py                reads .github/ci-legs.toml, BASE_SHA, HEAD_SHA,
                                 GITHUB_REPOSITORY, GITHUB_TOKEN and, for a merge group,
                                 MERGE_GROUP_REF
       ci-legs.py --self-check   runs the engine's own cases, then the cases in
                                 .github/ci-legs.toml, and exits
"""

import datetime
import json
import os
import pathlib
import re
import subprocess
import sys
import tempfile
import time
import tomllib
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from dataclasses import dataclass, field
from typing import Any

SETTINGS_FILE = ".github/ci-legs.toml"
SETTINGS_HELP = """.github/ci-legs.toml holds, in this order:
- Optionally, both or neither: older_swift_leg, the leg whose reads decide `older-swift`, and
  older_swift_versions, the versions it names in the run summary, such as "Swift 6.1 to 6.3".
- [legs.<name>], one table per leg in output order: check, the check run's name as GitHub writes
  it, and optionally never_reused, merge_group_reuse and since_latest_release (true or false), and
  runs_with (a list of legs).
- [[rules]]: pattern, a regular expression a whole path must match, and legs, the list of legs
  that read it. The first rule that matches wins; an empty list means no leg. A change to this
  file or to scripts/ci-legs.py runs every leg, whatever the rules say.
- [[cases]]: paths and the legs they must give, which --self-check checks. "*" stands for every
  leg, and "<new release tag>" for a release tagged on the base."""
MAX_COMMITS = 15
# How long all check-run lookups together may take, in seconds, well inside the fast job's
# 5-minute limit. Past it, every leg not yet shown to have passed runs.
LOOKUP_BUDGET = 60
# GitHub Actions' own app: a check run counts only when Actions made it, so no other app or
# integration can stand in for a leg that passed.
ACTIONS_APP_ID = 15368
# The form GitHub writes its timestamps in, which sorts in time order as text.
API_TIME = re.compile(r"\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ")
# A merge group's branch names the pull request it was made for, last in the group.
MERGE_GROUP_BRANCH = re.compile(r"(?:refs/heads/)?gh-readonly-queue/.+/pr-(\d+)-[0-9a-f]{40}")
FULL_SHA = re.compile(r"[0-9a-f]{40}")
# Stands for a release tagged on the base, which a `since_latest_release` leg compares with.
NEW_RELEASE = "<new release tag>"
EVERY_LEG = "*"
# The settings and the engine decide which legs run, so a change to either runs every leg, and no
# rule in the settings can say otherwise.
RUNS_EVERY_LEG = frozenset({SETTINGS_FILE, "scripts/ci-legs.py"})


@dataclass(frozen=True)
class Leg:
    """One leg: the check run it reports and how its passes are reused."""

    check: str
    never_reused: bool = False
    merge_group_reuse: bool = False
    since_latest_release: bool = False
    runs_with: tuple[str, ...] = ()


@dataclass
class Settings:
    """A repository's legs, the rules that say which files each reads, and its own cases."""

    legs: dict[str, Leg]
    rules: list[tuple[re.Pattern[str], frozenset[str]]]
    older_swift_leg: str | None
    older_swift_versions: str | None
    cases: list[tuple[list[str], frozenset[str]]] = field(default_factory=list)

    @property
    def every_leg(self) -> frozenset[str]:
        """Returns every leg's name."""
        return frozenset(self.legs)

    @property
    def release_legs(self) -> frozenset[str]:
        """Returns the legs whose checks compare with the latest release."""
        return frozenset(name for name, leg in self.legs.items() if leg.since_latest_release)


class SettingsError(ValueError):
    """A .github/ci-legs.toml that can't be used, with a reason a person can act on."""


def leg_names(value: object, legs: dict[str, Leg], where: str) -> frozenset[str]:
    """Returns the leg names a settings list holds, "*" standing for every leg.

    Raises:
        SettingsError: the value isn't a list of known leg names.
    """
    if not isinstance(value, list) or not all(isinstance(name, str) for name in value):
        message = f"{SETTINGS_FILE}: {where} must be a list of leg names"
        raise SettingsError(message)
    if EVERY_LEG in value:
        return frozenset(legs)
    unknown = sorted(set(value) - set(legs))
    if unknown:
        message = f"{SETTINGS_FILE}: {where} names unknown legs {', '.join(unknown)}"
        raise SettingsError(message)
    return frozenset(value)


def parse_leg(name: str, table: object) -> Leg:
    """Returns the leg one [legs.<name>] table describes.

    Raises:
        SettingsError: the table has no check name, or a key of the wrong type or unknown.
    """
    if not isinstance(table, dict) or not isinstance(table.get("check"), str) or not table["check"]:
        message = f"{SETTINGS_FILE}: [legs.{name}] needs a check name"
        raise SettingsError(message)
    switches = ("never_reused", "merge_group_reuse", "since_latest_release")
    unknown = sorted(set(table) - {"check", "runs_with", *switches})
    if unknown or not all(isinstance(table.get(key, False), bool) for key in switches):
        message = f"{SETTINGS_FILE}: [legs.{name}] has an unknown key or a switch that isn't true or false"
        raise SettingsError(message)
    runs_with = table.get("runs_with", [])
    if not isinstance(runs_with, list) or not all(isinstance(other, str) for other in runs_with):
        message = f"{SETTINGS_FILE}: [legs.{name}] runs_with must be a list of leg names"
        raise SettingsError(message)
    return Leg(
        table["check"],
        never_reused=table.get("never_reused", False),
        merge_group_reuse=table.get("merge_group_reuse", False),
        since_latest_release=table.get("since_latest_release", False),
        runs_with=tuple(runs_with),
    )


def parse_rules(entries: object, legs: dict[str, Leg]) -> list[tuple[re.Pattern[str], frozenset[str]]]:
    """Returns the compiled [[rules]], with the new release rule for a release-sensitive leg.

    Raises:
        SettingsError: a rule has no pattern, a pattern that doesn't compile, or unknown legs.
    """
    if not isinstance(entries, list) or not entries:
        message = f"{SETTINGS_FILE}: [[rules]] must hold at least one rule"
        raise SettingsError(message)
    rules = []
    for number, entry in enumerate(entries, start=1):
        pattern = entry.get("pattern") if isinstance(entry, dict) else None
        if not isinstance(pattern, str) or not pattern:
            message = f"{SETTINGS_FILE}: rule {number} has no pattern"
            raise SettingsError(message)
        try:
            compiled = re.compile(pattern)
        except re.error as error:
            message = f"{SETTINGS_FILE}: rule {number}'s pattern doesn't compile: {error}"
            raise SettingsError(message) from error
        rules.append((compiled, leg_names(entry.get("legs"), legs, f"rule {number}'s legs")))
    release = frozenset(name for name, leg in legs.items() if leg.since_latest_release)
    if release:
        rules.append((re.compile(re.escape(NEW_RELEASE)), release))
    return rules


def parse_settings(text: str) -> Settings:
    """Returns the settings a .github/ci-legs.toml text holds.

    Raises:
        SettingsError: the text isn't TOML, or isn't the shape SETTINGS_HELP describes.
    """
    try:
        data = tomllib.loads(text)
    except tomllib.TOMLDecodeError as error:
        message = f"{SETTINGS_FILE} isn't TOML: {error}"
        raise SettingsError(message) from error
    tables = data.get("legs")
    if not isinstance(tables, dict) or not tables:
        message = f"{SETTINGS_FILE}: no [legs.<name>] table"
        raise SettingsError(message)
    legs = {name: parse_leg(name, table) for name, table in tables.items()}
    for name, leg in legs.items():
        leg_names(list(leg.runs_with), legs, f"[legs.{name}] runs_with")
    older_leg = data.get("older_swift_leg")
    versions = data.get("older_swift_versions")
    if (older_leg is not None or versions is not None) and (
        older_leg not in legs or not isinstance(versions, str) or not versions
    ):
        message = f"{SETTINGS_FILE}: older_swift_leg must name a leg, and older_swift_versions the versions"
        raise SettingsError(message)
    cases = []
    for number, entry in enumerate(data.get("cases", []), start=1):
        paths = entry.get("paths") if isinstance(entry, dict) else None
        if not isinstance(paths, list) or not paths or not all(isinstance(path, str) for path in paths):
            message = f"{SETTINGS_FILE}: case {number} needs a list of paths"
            raise SettingsError(message)
        cases.append((paths, leg_names(entry.get("legs"), legs, f"case {number}'s legs")))
    older = str(older_leg) if older_leg is not None else None
    return Settings(legs, parse_rules(data.get("rules"), legs), older, versions, cases)


def legs_reading(path: str, settings: Settings) -> frozenset[str]:
    """Returns the legs that read the path."""
    if path in RUNS_EVERY_LEG:
        return settings.every_leg
    for pattern, legs in settings.rules:
        if pattern.fullmatch(path):
            return legs
    return settings.every_leg


def legs_for(paths: list[str], settings: Settings) -> set[str]:
    """Returns the legs that read at least one of the paths."""
    needed: set[str] = set()
    for path in paths:
        needed |= legs_reading(path, settings)
    return needed


def git(*args: str, check: bool = True) -> subprocess.CompletedProcess[str]:
    """Runs git with an argument list and no shell.

    git comes from the runner's PATH, and the arguments are fixed flags and commit SHAs from the
    event or from git itself.
    """
    return subprocess.run(
        ["git", *args],
        check=check,
        capture_output=True,
        text=True,
    )


def changed_files(old: str, new: str) -> list[str]:
    """The paths that differ between two commits.

    A rename counts as a deletion and an addition, so moving a file out of a leg's reach still runs
    that leg.
    """
    out = git("diff", "--no-renames", "--name-only", old, new).stdout
    return [line for line in out.splitlines() if line]


def base_changes(sha: str, base: str, *, releases_count: bool = True) -> list[str]:
    """Returns every path a commit on the base touched since the commit forked from it.

    A run checks out the commit merged with the base of its time, which this can't see, so every
    base change since the fork counts, even one undone later: a pass is reused only when no base it
    could have been merged with changed what a leg reads. With `releases_count`, a release tagged
    on the base since the fork counts as NEW_RELEASE, though no file changed.
    """
    fork = git("merge-base", sha, base).stdout.strip()
    # A merge's own changes count too: by default git log lists no files for a merge.
    out = git("log", "--no-renames", "--diff-merges=first-parent", "--format=", "--name-only", f"{fork}..{base}").stdout
    paths = {line for line in out.splitlines() if line}
    if releases_count and git("tag", "--merged", base, "--no-merged", fork).stdout.split():
        paths.add(NEW_RELEASE)
    return sorted(paths)


def earlier_commits(head: str, base: str) -> list[str]:
    """The pull request's own earlier commits, newest first.

    They follow first parents from the head and stop at the first one main already has.
    """
    out = git("rev-list", "--first-parent", f"--max-count={MAX_COMMITS + 1}", head).stdout
    commits = []
    for sha in out.split()[1:]:
        on_main = git("merge-base", "--is-ancestor", sha, base, check=False).returncode == 0
        if on_main:
            break
        commits.append(sha)
    return commits


def api_get(token: str, path: str) -> dict[str, Any]:
    """GETs a path of the GitHub API as JSON.

    The API's address must be HTTPS, so no other scheme reaches urlopen.
    """
    api = os.environ.get("GITHUB_API_URL", "https://api.github.com")
    if not api.startswith("https://"):
        raise ValueError(f"GITHUB_API_URL isn't HTTPS: {api}")
    request = urllib.request.Request(  # noqa: S310 - the scheme is checked above
        f"{api}{path}", headers={"Authorization": f"Bearer {token}", "Accept": "application/vnd.github+json"}
    )
    with urllib.request.urlopen(request, timeout=10) as response:  # noqa: S310 - checked above
        data = json.load(response)
    if not isinstance(data, dict):
        # ValueError, not TypeError: a bad answer is a failed lookup, which passed() handles.
        raise ValueError(f"The API's answer for {path} isn't a JSON object")  # noqa: TRY004
    return data


def latest_release(repo: str, token: str) -> str:
    """When the latest release was published, as the API writes it ("" with no release yet)."""
    try:
        return api_time(api_get(token, f"/repos/{repo}/releases/latest").get("published_at"))
    except urllib.error.HTTPError as error:
        if error.code == 404:
            return ""
        raise


def api_time(value: object) -> str:
    """An API timestamp, checked to be one so that comparing them as text orders them in time.

    Anything else raises ValueError, which counts as a failed lookup, so the leg runs.
    """
    if not isinstance(value, str) or not API_TIME.fullmatch(value):
        raise ValueError(f"{value!r} isn't a GitHub API timestamp")
    datetime.datetime.strptime(value, "%Y-%m-%dT%H:%M:%SZ")  # noqa: DTZ007 - checks the date only
    return value


def check_passed(repo: str, token: str, sha: str, check: str, since: str = "") -> bool:
    """Returns whether the check's latest run on the commit passed in a run begun from `since`.

    The check run must be made by GitHub Actions, and `since` is an API timestamp (these compare as
    text). The gate's own check run starts only after its leg's jobs, so the time that counts is
    when its check suite, the whole workflow run, was created: before the run checked out the tags
    a release check compares with, and before it decided whether to skip.
    """
    query = urllib.parse.urlencode({"check_name": check, "filter": "latest", "app_id": ACTIONS_APP_ID})
    runs = api_get(token, f"/repos/{repo}/commits/{sha}/check-runs?{query}").get("check_runs")
    if not isinstance(runs, list) or not all(isinstance(run, dict) for run in runs):
        raise ValueError(f"The check runs for {sha[:7]} aren't a list of objects")
    if not since:
        return any_passed(runs)

    def began(run: dict[str, Any]) -> str:
        suite = run.get("check_suite")
        if not isinstance(suite, dict) or "id" not in suite:
            raise ValueError(f"A check run on {sha[:7]} names no check suite")
        return api_time(api_get(token, f"/repos/{repo}/check-suites/{suite['id']}").get("created_at"))

    return any_passed(runs, since, began)


def any_passed(
    runs: list[dict[str, Any]], since: str = "", began: Callable[[dict[str, Any]], str] = lambda _run: ""
) -> bool:
    """Whether one of the check runs passed in a workflow run that `began` at or after `since`."""
    return any(run.get("conclusion") == "success" and (not since or began(run) >= since) for run in runs)


@dataclass(frozen=True)
class History:
    """What a pull request's earlier runs can lend this one.

    Attributes:
        earlier: the pull request's earlier commits, newest first.
        passed: `passed(sha, leg)`, whether the leg passed on that commit.
        delta: `delta(sha)`, the files changed between that commit and the head.
        pull_request_head: for a merge group, the head of its pull request, else "".
    """

    earlier: list[str]
    passed: Callable[[str, str], bool]
    delta: Callable[[str], list[str]]
    pull_request_head: str = ""


def reused_from(leg: str, history: History, settings: Settings) -> str:
    """Returns why the leg can reuse an earlier pass, or "" when it can't."""
    head = history.pull_request_head
    if (
        settings.legs[leg].merge_group_reuse
        and head
        and history.passed(head, leg)
        and leg not in legs_for(history.delta(head), settings)
    ):
        return f"passed on the pull request's head {head[:7]}, and nothing it reads differs from it"
    for sha in history.earlier:
        if history.passed(sha, leg):
            if leg not in legs_for(history.delta(sha), settings):
                return f"passed on {sha[:7]}, and nothing it reads changed since"
            break
    return ""


def decide(changed: list[str], history: History, settings: Settings) -> dict[str, tuple[bool, str]]:
    """Maps each leg to (runs, reason).

    `changed` is the pull request's diff from its base. A merge group's pull request head pass is
    reused only by a `merge_group_reuse` leg.
    """
    needed = legs_for(changed, settings)
    decisions = {}
    for leg, details in settings.legs.items():
        if leg not in needed:
            decisions[leg] = (False, "nothing it reads changed in this pull request")
            continue
        reason = "" if details.never_reused else reused_from(leg, history, settings)
        decisions[leg] = (False, reason) if reason else (True, "files it reads changed")
    # Repeated until nothing changes, so a chain of runs_with legs resolves whatever their order.
    changed_any = True
    while changed_any:
        changed_any = False
        for leg, details in settings.legs.items():
            drivers = [other for other in details.runs_with if decisions[other][0]]
            if drivers and not decisions[leg][0]:
                decisions[leg] = (True, f"{', '.join(drivers)} runs on what it makes")
                changed_any = True
    return decisions


def run(settings: Settings) -> tuple[dict[str, tuple[bool, str]], bool]:
    """Returns each leg's decision for the pull request in the environment.

    Also returns whether the older Swift versions run.
    """
    base, head = os.environ.get("BASE_SHA", ""), os.environ.get("HEAD_SHA", "")
    if not base or not head:
        return dict.fromkeys(settings.legs, (True, "not a pull request")), True
    repo, token = os.environ["GITHUB_REPOSITORY"], os.environ.get("GITHUB_TOKEN", "")
    changed = changed_files(base, "HEAD")
    print("Changed files:", *changed, sep="\n  ")

    # One failed lookup, or the lookups running past LOOKUP_BUDGET, stops the rest, so a slow or
    # broken API can't hold the job past its timeout: every leg not yet shown to have passed runs.
    lookups: dict[str, Any] = {"failed": False, "deadline": time.monotonic() + LOOKUP_BUDGET, "release": None}

    def passed(sha: str, leg: str) -> bool:
        if lookups["failed"] or not token:
            return False
        if time.monotonic() > lookups["deadline"]:
            lookups["failed"] = True
            print(f"Check-run lookups took over {LOOKUP_BUDGET} s, so the rest count as not passed.", file=sys.stderr)
            return False
        try:
            # A release-sensitive pass counts only if it started after the latest release was
            # published, since its checks compare with that release.
            since = ""
            if leg in settings.release_legs:
                if lookups["release"] is None:
                    lookups["release"] = latest_release(repo, token)
                since = lookups["release"]
            return check_passed(repo, token, sha, settings.legs[leg].check, since)
        except (OSError, ValueError, KeyError, TypeError) as error:
            lookups["failed"] = True
            print(
                f"Couldn't read {leg} on {sha[:7]}, so it and every later lookup count as not passed: {error}",
                file=sys.stderr,
            )
            return False

    def delta(sha: str) -> list[str]:
        return changed_files(sha, "HEAD") + base_changes(sha, base, releases_count=bool(settings.release_legs))

    pull_request_head = merge_group_pull_request_head(repo, token)
    decisions = decide(changed, History(earlier_commits(head, base), passed, delta, pull_request_head), settings)
    older_leg = settings.older_swift_leg
    return decisions, older_leg is not None and older_leg in legs_for(changed, settings)


def merge_group_pull_request_head(repo: str, token: str) -> str:
    """The head commit of the pull request a merge group was made for.

    It is fetched so git can diff it. It is "" when this isn't a merge group or the head can't be
    read, so nothing is reused.
    """
    found = MERGE_GROUP_BRANCH.fullmatch(os.environ.get("MERGE_GROUP_REF", ""))
    if not found or not token:
        return ""
    try:
        sha = pull_request_head_sha(repo, token, found.group(1))
        if git("cat-file", "-e", f"{sha}^{{commit}}", check=False).returncode != 0:
            git("fetch", "--quiet", "--no-tags", "origin", sha)
    except (OSError, ValueError, subprocess.CalledProcessError) as error:
        print(f"Couldn't read the pull request's head, so its pass isn't reused: {error}", file=sys.stderr)
        return ""
    print(f"The merge group's pull request is #{found.group(1)}, head {sha[:7]}.")
    return sha


def pull_request_head_sha(repo: str, token: str, number: str) -> str:
    """The head commit's full SHA of pull request `number`.

    Raises ValueError when the answer names none.
    """
    head = api_get(token, f"/repos/{repo}/pulls/{number}").get("head")
    sha = head.get("sha") if isinstance(head, dict) else None
    if not isinstance(sha, str) or not FULL_SHA.fullmatch(sha):
        raise ValueError(f"Pull request #{number} names no head commit")
    return sha


def report(decisions: dict[str, tuple[bool, str]], older_swift: bool, settings: Settings) -> None:
    """Prints the decisions, writes them to the run summary and sets the step's outputs."""
    lines = ["## Which checks run", "", "| Checks | Run | Why |", "| --- | --- | --- |"]
    for leg, (runs, reason) in decisions.items():
        lines.append(f"| {leg} | {'yes' if runs else 'skipped'} | {reason} |")
        print(f"{leg}: {'runs' if runs else 'skipped'}, {reason}")
    outputs = [f"{leg}={str(runs).lower()}" for leg, (runs, _) in decisions.items()]
    versions = settings.older_swift_versions
    if versions is not None:
        lines.append(f"\n{versions}: {'needed' if older_swift else 'not needed'}.")
        print(f"older-swift: {'needed' if older_swift else 'not needed'}")
        outputs.append(f"older-swift={str(older_swift).lower()}")
    for name, text in (("GITHUB_OUTPUT", outputs), ("GITHUB_STEP_SUMMARY", lines)):
        if os.environ.get(name):
            with pathlib.Path(os.environ[name]).open("a", encoding="utf-8") as out:
                out.write("\n".join(text) + "\n")


# The identity and settings of the self-check's own commits, so they need no git config.
SELF_CHECK_GIT_SETTINGS = (
    "-c",
    "user.name=Check",
    "-c",
    "user.email=check@example.invalid",
    "-c",
    "commit.gpgsign=false",
)


def merge_change_counts() -> bool:
    """Checks that base_changes still lists a file that a later base merge undid.

    It builds a small repository where one merge on the base changes a source file and a later merge
    undoes it.
    """
    with tempfile.TemporaryDirectory() as repo:

        def run_git(*args: str) -> str:
            return git("-C", repo, *SELF_CHECK_GIT_SETTINGS, *args).stdout.strip()

        def write(path: str, text: str) -> None:
            target = pathlib.Path(repo, path)
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_text(text, encoding="utf-8")

        run_git("init", "-q", "-b", "main")
        write("Sources/a.swift", "one\n")
        run_git("add", ".")
        run_git("commit", "-qm", "fork")
        run_git("checkout", "-qb", "feature")
        write("README.md", "feature\n")
        run_git("add", ".")
        run_git("commit", "-qm", "feature")
        sha = run_git("rev-parse", "HEAD")
        for step, text in (("1", "changed\n"), ("2", "one\n")):
            run_git("checkout", "-q", "main")
            run_git("checkout", "-qb", f"side{step}")
            write(f"side{step}.md", step)
            run_git("add", ".")
            run_git("commit", "-qm", f"side {step}")
            run_git("checkout", "-q", "main")
            run_git("merge", "-q", "--no-ff", "--no-commit", f"side{step}")
            write("Sources/a.swift", text)
            run_git("add", ".")
            run_git("commit", "-qm", f"merge {step}")
        base = run_git("rev-parse", "main")
        here = pathlib.Path.cwd()
        os.chdir(repo)  # base_changes runs git in the working directory.
        try:
            return "Sources/a.swift" in base_changes(sha, base)
        finally:
            os.chdir(here)


# The engine's own legs for the self-check, apart from any repository's: a Linux leg that reuses
# a merge group's pull request pass and compares with the latest release, an Apple leg, a build
# that is never reused and runs whenever the Apple tests do, and a leg of its own.
SAMPLE_SETTINGS = r"""
older_swift_leg = "linux"
older_swift_versions = "Swift 6.1 to 6.3"

[legs.build]
check = "Build all targets"
never_reused = true
runs_with = ["apple"]

[legs.linux]
check = "Linux checks / Linux build and tests"
merge_group_reuse = true
since_latest_release = true

[legs.apple]
check = "Apple platform checks / Apple builds and tests"

[legs.benchmarks]
check = "Benchmarks / Benchmarks"

[[rules]]
pattern = '[^/]+\.md|\.gitignore'
legs = []

[[rules]]
pattern = '\.github/ci-legs\.toml|scripts/ci-legs\.py'
legs = []

[[rules]]
pattern = '\.github/workflows/ci\.yml'
legs = ["linux"]

[[rules]]
pattern = 'Example/.*|scripts/judge-test-results\.sh'
legs = ["apple"]

[[rules]]
pattern = 'Sources/[^/]+/[^/]+\.docc/.*'
legs = ["build"]

[[rules]]
pattern = 'Benchmarks/.*'
legs = ["linux", "benchmarks"]

[[cases]]
paths = ["CHANGELOG.md", ".gitignore"]
legs = []

[[cases]]
paths = ["Sources/a.swift"]
legs = ["*"]

[[cases]]
paths = ["<new release tag>", "README.md"]
legs = ["linux"]

[[cases]]
paths = ["Sources/a.md/x.swift"]
legs = ["*"]

[[cases]]
paths = [".github/ci-legs.toml"]
legs = ["*"]

[[cases]]
paths = ["scripts/ci-legs.py"]
legs = ["*"]
"""
SAMPLE = parse_settings(SAMPLE_SETTINGS)
# A chain listed before the leg it ends on: the build runs with Linux, which runs with Apple.
CHAIN = parse_settings(r"""
[legs.build]
check = "Build all targets"
runs_with = ["linux"]

[legs.linux]
check = "Linux checks / Linux build and tests"
runs_with = ["apple"]

[legs.apple]
check = "Apple platform checks / Apple builds and tests"

[[rules]]
pattern = 'Example/.*'
legs = ["apple"]
""")
BUILD, LINUX, APPLE, BENCHMARKS = "build", "linux", "apple", "benchmarks"

# The pull request's changed files, its earlier commits and which legs run, for the self-check.
# c1 and c2 passed every leg; c1 is followed only by Markdown, c2 by code.
CODE = ["Sources/a.swift"]
FLOW_CASES = [
    # A merge from main that brings only Markdown or config reuses the passes on the commit
    # before it; the build, never reused, still runs.
    (CODE, ["c1"], {BUILD: True, LINUX: False, APPLE: False, BENCHMARKS: False}),
    # A newer commit that changed code runs again, even if an older one passed.
    (CODE, ["c2", "c1"], {BUILD: True, LINUX: True, APPLE: True, BENCHMARKS: True}),
    # The first push of a pull request that changes only Markdown or config runs no leg.
    (["README.md"], [], {BUILD: False, LINUX: False, APPLE: False, BENCHMARKS: False}),
    # A change only the Apple tests read still builds, since they test the build's products.
    (["scripts/judge-test-results.sh"], [], {BUILD: True, LINUX: False, APPLE: True, BENCHMARKS: False}),
    # A DocC change builds and tests nothing.
    (["Sources/A/A.docc/Guide.md"], [], {BUILD: True, LINUX: False, APPLE: False, BENCHMARKS: False}),
]
FLOW_PASSES = {
    "c1": {BUILD, LINUX, APPLE, BENCHMARKS},
    "c2": {BUILD, LINUX, APPLE, BENCHMARKS},
    "head": {BUILD, LINUX, APPLE, BENCHMARKS},
    "moved": {BUILD, LINUX, APPLE, BENCHMARKS},
}
FLOW_DELTAS = {
    "c1": [".gitignore", "CHANGELOG.md"],
    "c2": ["Sources/a.swift"],
    "head": ["CHANGELOG.md"],
    "moved": ["Sources/b.swift"],
}
# A merge group's changed files, earlier commits and pull request head, and which legs run.
GROUP_CASES = [
    # The pull request's head passed and only Markdown differs: only the merge_group_reuse leg is
    # reused; the others run.
    (CODE, [], "head", {BUILD: True, LINUX: False, APPLE: True, BENCHMARKS: True}),
    # Code differs between the head and the group: it runs again.
    (CODE, [], "moved", {BUILD: True, LINUX: True, APPLE: True, BENCHMARKS: True}),
    # No head could be read: nothing is reused from it.
    (CODE, [], "", {BUILD: True, LINUX: True, APPLE: True, BENCHMARKS: True}),
]
# Merge group branches and the pull request number they name, or None.
GROUP_BRANCHES = [
    ("refs/heads/gh-readonly-queue/main/pr-126-" + "a" * 40, "126"),
    ("gh-readonly-queue/main/pr-7-" + "0123456789" * 4, "7"),
    ("refs/heads/main", None),
    ("refs/heads/gh-readonly-queue/main/pr-126-abc", None),
    ("refs/heads/gh-readonly-queue/main/pr-x-" + "a" * 40, None),
]
# Settings texts that must be refused, and why.
BAD_SETTINGS = [
    ("legs = ", "text that isn't TOML"),
    ('older_swift_leg = "linux"\nolder_swift_versions = "6.2"\n', "no legs"),
    (SAMPLE_SETTINGS.replace('legs = ["linux", "benchmarks"]', 'legs = ["windows"]'), "a rule naming an unknown leg"),
    (SAMPLE_SETTINGS.replace("'Benchmarks/.*'", "'Benchmarks/(.*'"), "a pattern that doesn't compile"),
    (SAMPLE_SETTINGS.replace('older_swift_leg = "linux"', 'older_swift_leg = "windows"'), "an unknown older Swift leg"),
    (SAMPLE_SETTINGS.replace('older_swift_versions = "Swift 6.1 to 6.3"', ""), "an older Swift leg without versions"),
    (SAMPLE_SETTINGS.replace("never_reused = true", 'never_reused = "yes"'), "a switch that isn't true or false"),
    (SAMPLE_SETTINGS.replace('runs_with = ["apple"]', 'runs_with = ["windows"]'), "runs_with naming an unknown leg"),
]


def classification_failures(settings: Settings) -> list[tuple[object, ...]]:
    """Returns the settings' own cases that give the wrong legs."""
    return [
        ("classify", paths, sorted(legs_for(paths, settings)), sorted(want))
        for paths, want in settings.cases
        if legs_for(paths, settings) != want
    ]


def flow_failures() -> list[tuple[object, ...]]:
    """Returns the decision cases that give the wrong decision."""
    failures: list[tuple[object, ...]] = []
    cases = [(changed, earlier, "", want) for changed, earlier, want in FLOW_CASES] + GROUP_CASES
    for changed, earlier, head, want in cases:
        history = History(
            earlier, lambda sha, leg: leg in FLOW_PASSES.get(sha, set()), lambda sha: FLOW_DELTAS[sha], head
        )
        got = decide(changed, history, SAMPLE)
        runs = {leg: decision[0] for leg, decision in got.items()}
        if runs != want:
            failures.append((changed, earlier, head, runs, want))
    chain = decide(["Example/a.swift"], History([], lambda _sha, _leg: False, lambda _sha: [], ""), CHAIN)
    if {leg: decision[0] for leg, decision in chain.items()} != {BUILD: True, LINUX: True, APPLE: True}:
        failures.append(("a runs_with chain runs every leg on it, whatever the order", chain))
    for branch, want in GROUP_BRANCHES:
        found = MERGE_GROUP_BRANCH.fullmatch(branch)
        if (found.group(1) if found else None) != want:
            failures.append(("merge group branch", branch, want))
    return failures


def settings_failures() -> list[tuple[object, ...]]:
    """Returns the settings texts that are read when they should be refused."""
    failures: list[tuple[object, ...]] = []
    for text, case in BAD_SETTINGS:
        try:
            parse_settings(text)
        except SettingsError:
            continue
        failures.append(("settings", f"{case} is refused"))
    if list(SAMPLE.legs) != [BUILD, LINUX, APPLE, BENCHMARKS]:
        failures.append(("settings", "the legs keep the file's order"))
    return failures


def release_failures() -> list[tuple[object, ...]]:
    """A pass from a run begun before the latest release doesn't count for the Linux leg.

    That holds even when its gate's check run started after the release.
    """
    runs = [{"conclusion": "success", "started_at": "2026-11-27T12:00:00Z", "suite": "10:00"}]

    def began(run: dict[str, Any]) -> str:
        return f"2026-11-27T{run['suite']}:00Z"

    cases = [
        (runs, "", True),
        (runs, "2026-11-27T09:00:00Z", True),
        (runs, "2026-11-27T11:00:00Z", False),
        ([{"conclusion": "failure"}], "", False),
    ]
    failures: list[tuple[object, ...]] = [
        ("release", since, want) for runs, since, want in cases if any_passed(runs, since, began) != want
    ]
    for value, valid in [
        ("2026-11-27T10:00:00Z", True),
        ("unavailable", False),
        (None, False),
        ("", False),
        ("2026-11-27 10:00:00", False),
        ("9999-99-99T99:99:99Z", False),
        ("2026-02-30T10:00:00Z", False),
    ]:
        try:
            api_time(value)
            ok = True
        except ValueError:
            ok = False
        if ok != valid:
            failures.append(("timestamp", value, valid))
    return failures


def self_check() -> int:
    """Runs the engine's own cases, then the repository's; returns the exit status."""
    # Each failure is a tuple of whatever describes it, printed as it is.
    failures: list[tuple[object, ...]] = [
        *classification_failures(SAMPLE),
        *flow_failures(),
        *settings_failures(),
        *release_failures(),
    ]
    if not merge_change_counts():
        failures.append(("a base merge that changes a file and a later one that undoes it",))
    without_older = SAMPLE_SETTINGS.replace('older_swift_leg = "linux"', "").replace(
        'older_swift_versions = "Swift 6.1 to 6.3"', ""
    )
    try:
        if parse_settings(without_older).older_swift_leg is not None:
            failures.append(("settings without older Swift versions", "named an older Swift leg"))
    except SettingsError as error:
        failures.append(("settings without older Swift versions", str(error)))
    total = len(SAMPLE.cases) + len(FLOW_CASES) + len(GROUP_CASES) + len(GROUP_BRANCHES)
    total += len(BAD_SETTINGS) + 1 + 4 + 7 + 1 + 1
    settings_path = pathlib.Path(SETTINGS_FILE)
    if settings_path.is_file():
        try:
            own = parse_settings(settings_path.read_text(encoding="utf-8"))
        except SettingsError as error:
            failures.append(("this repository's settings", str(error)))
        else:
            failures += classification_failures(own)
            total += len(own.cases)
    for failure in failures:
        print("Self-check failed:", *failure, file=sys.stderr)
    print(f"{total - len(failures)} of {total} cases passed.")
    return 1 if failures else 0


def main() -> int:
    """Decides the legs, or runs the self-check; returns the exit status."""
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    try:
        settings = parse_settings(pathlib.Path(SETTINGS_FILE).read_text(encoding="utf-8"))
    except (OSError, SettingsError) as error:
        print(f"::error::{error}\n{SETTINGS_HELP}", file=sys.stderr)
        return 1
    decisions: dict[str, tuple[bool, str]]
    try:
        decisions, older_swift = run(settings)
    except (subprocess.CalledProcessError, OSError) as error:
        print(f"::warning::Couldn't work out the changed files, so every check runs: {error}")
        decisions = dict.fromkeys(settings.legs, (True, "changed files unknown"))
        older_swift = True
    report(decisions, older_swift, settings)
    return 0


if __name__ == "__main__":
    sys.exit(main())
