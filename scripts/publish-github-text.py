#!/usr/bin/env python3
#
#  publish-github-text.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Publishes the GitHub text a pushed text commit carries, and runs the gh commands it lists.

Both run as Yousef (text 2026-11-28, commands 2026-11-29).

Text written to GitHub from the cloud gets a tool credit line added on the way, and GitHub keeps
that first revision in the edit history. Commits pushed with git are untouched. So cloud work
writes its pull request, issue or comment text into files, commits them on top of its work and
pushes; this script then publishes the text with Yousef's own token, and the first revision is
the clean one. It is the one home for these rules:

- The text commit is the pushed commit. It must be Verified and change only files under
  .github/text-to-publish/. A pushed commit that touches none of them is not a text commit:
  nothing is published, and the branch is cleared as below.
- Each .md file there is one message: "key: value" lines, a line holding only "---", then the
  Markdown text. Files are published in name order, so 1-issue.md goes before
  2-pull-request.md. The kinds and their keys are in KINDS below.
- A pull request's head branch is moved to the text commit's parent, the last work commit:
  created there, or fast-forwarded to it. It is never moved backwards or sideways, and isn't
  moved at all when it already holds that commit, so a text-only update is a text commit made on
  top of the head branch's latest commit. The head must be a work branch named by the branch
  rule, so main, a release branch, a publish/ branch or a tool's branch (claude/ and the like)
  is refused before anything moves. Every commit it gains must be Verified and none may touch
  .github/text-to-publish/, so the text files never reach a pull request. The pull request for
  that head is opened, or its title and text updated.
- The text commit is pushed to a publish branch, publish/<issue number>-<plain words>, never a
  claude/ one (Yousef, 2026-11-29: no claude/ branches at all). At the end of every run, passed
  or failed, while the pushed branch is still at the text commit: it is deleted when another
  branch already holds the work under the text commit (the pull request's head once moved, or
  main), else moved back to that work, so a failed run never loses work that is nowhere else.
  Either way the same name takes the next text commit. A branch pushed to since is left to
  that push's own run. The pushing side drops the text commit from its own copy
  (git reset --hard HEAD~1) right after the push.
- A "gh" message's text is gh commands, one a line. Every line is checked against COMMANDS,
  an allowlist of gh commands and flags, before anything runs, and runs with Yousef's token
  without a shell, in this repo only. Text bodies keep going through the other kinds.
- No message makes, changes or deletes a label: the Labels workflow does that from the lists in
  engineering-standards and the repository's own (2026-12-25). A new issue names one type label.
  An issue published in the seconds after the check of its labels, while that workflow deletes
  one of them, makes GitHub create the label again. That is accepted: it is rare, and a later
  run handles the label as sync-labels.py's header says for its kind, retired or on neither list.
- Only Yousef starts it: the push must be his (PUSHED_BY) and the text commit authored and
  committed by his GitHub account. A manual run (workflow dispatch) on main started by him
  passes one message in REQUEST instead of a commit; it can't open a pull request or read a
  file.
- Files ending in .md are messages. Files ending in .json are only read by a gh api --input
  line in the same commit. Nothing else may be in the folder.
- The run summary links each published item as it goes.

The same file is in every repository that publishes this way. This is a shared file. Its home is
engineering-standards' scripts/ folder, and each repository holds an unchanged copy at
scripts/publish-github-text.py, so change it only in engineering-standards. It needs Python 3.12,
git and the GitHub CLI (gh).

Usage: publish-github-text.py               reads TEXT_PUBLISHER_TOKEN (the project's
                                            text publisher token, which the workflow
                                            maps from its own secret),
                                            GITHUB_REPOSITORY, PUSHED_BY (who started the run),
                                            and TEXT_COMMIT (the pushed commit) with
                                            PUSHED_BRANCH (the pushed branch), or REQUEST (one
                                            message, from a manual run)
       publish-github-text.py --self-check  runs its own cases and exits
"""

import base64
import io
import json
import os
import posixpath
import re
import shlex
import shutil
import socket
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.parse
import urllib.request
from collections.abc import Callable
from email.message import EmailMessage
from pathlib import Path
from typing import Any, Protocol
from unittest.mock import patch

TEXT_FOLDER = ".github/text-to-publish/"
SEPARATOR = "---"
GIT = shutil.which("git") or "git"
GH_EXECUTABLE = shutil.which("gh") or "gh"
# The one account whose pushes and manual runs this script acts on.
OWNER_LOGIN = "JoeOCT91"
MESSAGE_SUFFIX = ".md"
INPUT_SUFFIX = ".json"

# Each kind's keys: True marks the ones a message must have.
KINDS = {
    # Opens the pull request from head into base, or updates the open one's title and text.
    # draft applies when it is opened. assignees and reviewers are comma-separated logins.
    "pull-request": {
        "title": True,
        "head": True,
        "base": False,
        "draft": False,
        "assignees": False,
        "reviewers": False,
    },
    # Opens an issue, or, with number, updates that issue's title and text. A new one names its
    # labels, comma-separated, with exactly one of TYPE_LABELS among them.
    "issue": {"title": True, "number": False, "labels": False, "assignees": False},
    # A comment on the issue or pull request number "on". With reply-to, a reply in that review
    # comment's thread instead; with edit, that comment's text is replaced.
    "comment": {"on": True, "reply-to": False, "edit": False},
    # Runs the gh commands its text lists, one a line; lines starting with # are notes.
    "gh": {},
}
# The labels that say what kind of work an issue asks for, as labels/shared-labels.toml in
# engineering-standards lists them. Every issue carries one, so none is left out of a list by type.
TYPE_LABELS = {
    "analysis",
    "chore",
    "ci",
    "docs",
    "feature",
    "fix",
    "planning",
    "refactor",
    "release",
    "setup",
    "test",
}
NUMBER_KEYS = {"number", "on", "reply-to", "edit"}
BRANCH_NAME = re.compile(r"^[A-Za-z0-9._/-]+$")
# A pull request's head must follow the branch rule, <type>/<issue number>-<plain words>, and not
# start with a tool's prefix or publish/, so a text commit can only ever move a work branch: never
# main, a release branch, a publish branch or a claude/ one.
WORK_BRANCH = re.compile(r"^[a-z]+/[0-9]+-[a-z][a-z0-9]*(-[a-z0-9]+)*$")
TOOL_PREFIX = re.compile(r"^(claude|codex|copilot|dependabot|publish)/")
# The branch a text commit is pushed to, deleted at the end of its run.
PUBLISH_BRANCH = re.compile(r"^publish/[0-9]+-[a-z][a-z0-9]*(-[a-z0-9]+)*$")


class PublishError(Exception):
    """A message or a commit that can't be posted, with a reason a person can act on."""


class NotFoundError(PublishError):
    """GitHub answered 404: what was asked for doesn't exist."""


# One read message: (kind, fields, body). A gh message's body is its checked commands, each a
# list of words; every other kind's body is its text.
type Message = tuple[str, dict[str, str], str | list[list[str]]]
# A self-check case: (name, the errors found, how many are expected).
type Case = tuple[str, list[str], int]


class Remote(Protocol):
    """What clearing and reading a branch needs: GitHub, or the self-check's local repository."""

    git_environment: dict[str, str]

    def fetch(self, *refs: str) -> None:
        """Fetches refs from the repository."""

    def push(self, lease: str, refspec: str) -> None:
        """Pushes a refspec with the lease given."""

    def branch_commit(self, name: str) -> str | None:
        """The commit the branch points at, or None when there is no such branch."""


class IssueWriter(Protocol):
    """What opening an issue needs: GitHub, or the self-check's stand-in."""

    def request(self, method: str, path: str, payload: dict[str, Any] | None = None) -> Any:  # noqa: ANN401 - GitHub's JSON answer
        """The decoded answer to one API request."""

    def request_if_present(self, method: str, path: str) -> Any:  # noqa: ANN401 - GitHub's JSON answer
        """The decoded answer, or None when there is nothing at the path."""


class SummaryWriter(Protocol):
    """Where a run writes what it did."""

    def write(self, text: str) -> None:
        """Writes one line."""


# The values a gh flag or argument may take. None marks a flag that takes no value.
ISSUE_NUMBER = re.compile(r"^[0-9]+$")
RUN_NUMBER = re.compile(r"^[0-9]+$")
COMMIT_SHA = re.compile(r"^[0-9a-f]{40}$")
ONE_LINE = re.compile(r"^[^\x00-\x1f\x7f]{1,256}$")
LOGIN_LIST = re.compile(r"^@?[A-Za-z0-9-]+(\[bot\])?(,@?[A-Za-z0-9-]+(\[bot\])?)*$")
WORKFLOW_FILE = re.compile(r"^[a-z0-9][a-z0-9-]*\.ya?ml$")
CLOSE_REASON = re.compile(r"^(completed|not planned)$")
# A -f field: key=value on one line. A value starting with @ would make gh read a file from
# the runner, so it is refused.
FIELD = re.compile(r"^[A-Za-z0-9_\[\]-]+=(?!@)[^\x00-\x1f\x7f]{0,1024}$")
INPUT_FILE = re.compile(r"^\.github/text-to-publish/[A-Za-z0-9._-]+\.json$")
HTTP_METHOD = re.compile(r"^(GET|POST|PUT|PATCH|DELETE)$")

LABEL_FLAGS = {
    "--add-label": ONE_LINE,
    "--remove-label": ONE_LINE,
    "--add-assignee": LOGIN_LIST,
    "--remove-assignee": LOGIN_LIST,
    "--title": ONE_LINE,
    "--milestone": ONE_LINE,
    "--remove-milestone": None,
}
# Each allowed gh command: (positional arguments, flags). A command, flag or value not listed
# here is refused, so a gh message can't reach a shell, another repo or a file on the runner.
COMMANDS = {
    ("pr", "edit"): (
        [ISSUE_NUMBER],
        {**LABEL_FLAGS, "--add-reviewer": LOGIN_LIST, "--remove-reviewer": LOGIN_LIST, "--base": BRANCH_NAME},
    ),
    ("pr", "ready"): ([ISSUE_NUMBER], {"--undo": None}),
    # A merge commit or a squash, named on the line, with or without --auto; the repository's own
    # settings say which methods it allows, and GitHub refuses any other. --subject sets the
    # commit's title, the pull request title followed by "(#<number>)", in place of GitHub's
    # "Merge pull request #n from <branch>"; its body stays GitHub's. No --delete-branch here: the
    # head could be the pushed branch this run deletes, and the repository deletes a merged head
    # itself; a branch is deleted through gh api, which is checked.
    ("pr", "merge"): (
        [ISSUE_NUMBER],
        {
            "--merge": None,
            "--squash": None,
            "--auto": None,
            "--disable-auto": None,
            "--match-head-commit": COMMIT_SHA,
            "--subject": ONE_LINE,
        },
    ),
    ("pr", "close"): ([ISSUE_NUMBER], {}),
    ("pr", "reopen"): ([ISSUE_NUMBER], {}),
    ("issue", "edit"): ([ISSUE_NUMBER], LABEL_FLAGS),
    ("issue", "close"): ([ISSUE_NUMBER], {"--reason": CLOSE_REASON}),
    ("issue", "reopen"): ([ISSUE_NUMBER], {}),
    ("run", "rerun"): ([RUN_NUMBER], {"--failed": None, "--job": RUN_NUMBER}),
    ("run", "cancel"): ([RUN_NUMBER], {}),
    ("workflow", "run"): ([WORKFLOW_FILE], {"--ref": BRANCH_NAME, "-f": FIELD, "--raw-field": FIELD}),
    # No fields: gh sends a POST when any are given, whatever the path looked like. No --jq:
    # gh's jq can read the environment, which holds the token.
    ("api",): ([ONE_LINE], {"-X": HTTP_METHOD, "--method": HTTP_METHOD, "--input": INPUT_FILE, "--paginate": None}),
}
# What gh api may do, by method: the path, always this repo through gh's {owner}/{repo}.
# No ".." anywhere and no percent escapes, so a path can't climb out of this repo.
REPO_PATH = r"(?!.*\.\.)repos/\{owner\}/\{repo\}"
# One part of a branch's path. None is empty or starts with a dot, so "//main" and "/./main", which
# a server could read as main, aren't taken for another branch.
BRANCH_PART = r"[A-Za-z0-9_][A-Za-z0-9._-]*"
API_RULES = {
    "GET": re.compile(rf"^{REPO_PATH}(/[A-Za-z0-9._~-]+)*(\?[A-Za-z0-9._~&=,-]*)?$"),
    # A branch delete, never main or a release branch.
    "DELETE": re.compile(rf"^{REPO_PATH}/git/refs/heads/(?!main$)(?!release/){BRANCH_PART}(?:/{BRANCH_PART})*$"),
    "POST": re.compile(rf"^{REPO_PATH}/rulesets$"),
    "PUT": re.compile(rf"^{REPO_PATH}/rulesets/[0-9]+$"),
    # Nothing: text edits go through the issue and comment kinds.
    "PATCH": re.compile(r"(?!)"),
}


def split_flags(
    path: str, number: int, words: list[str], flags: dict[str, re.Pattern[str] | None]
) -> tuple[list[str], list[tuple[str, str | None]]]:
    """Splits a command's words into positionals and (flag, value) pairs, checking each."""
    positionals, pairs = [], []
    position = 0
    while position < len(words):
        word = words[position]
        position += 1
        if not word.startswith("-"):
            positionals.append(word)
            continue
        name, equals, value = word.partition("=")
        if name not in flags:
            raise PublishError(f"{path} line {number}: {name} isn't an allowed flag here")
        pattern = flags[name]
        if pattern is None:
            if equals:
                raise PublishError(f"{path} line {number}: {name} takes no value")
            pairs.append((name, None))
            continue
        if not equals:
            if position >= len(words):
                raise PublishError(f"{path} line {number}: {name} needs a value")
            value = words[position]
            position += 1
        if not pattern.match(value):
            raise PublishError(f"{path} line {number}: {name} {value!r} isn't an allowed value")
        pairs.append((name, value))
    return positionals, pairs


def check_api(path: str, number: int, target: str, pairs: list[tuple[str, str | None]], allow_input: bool) -> str:
    """Checks a gh api command: one method, and a path in this repo the method may touch.

    It may read no file but an input file in the same text commit.
    """
    methods = [value for name, value in pairs if name in ("-X", "--method") and value is not None]
    if len(methods) > 1:
        raise PublishError(f"{path} line {number}: gh api sets its method twice")
    method = methods[0] if methods else "GET"
    if not API_RULES[method].match(target):
        raise PublishError(f"{path} line {number}: gh api {method} {target!r} isn't allowed")
    inputs = [value for name, value in pairs if name == "--input" and value is not None]
    if inputs and not allow_input:
        raise PublishError(f"{path} line {number}: a manual run can't read an --input file")
    if inputs and method not in ("POST", "PUT"):
        raise PublishError(f"{path} line {number}: --input goes with POST or PUT only")
    if method in ("POST", "PUT") and not inputs:
        raise PublishError(f"{path} line {number}: gh api {method} needs an --input file")
    if method != "GET" and any(name == "--paginate" for name, _ in pairs):
        raise PublishError(f"{path} line {number}: --paginate goes with GET only")
    return method


def parse_command(path: str, number: int, line: str, allow_input: bool = True) -> list[str]:
    """One line of a gh message into the arguments gh is run with, or a PublishError."""
    try:
        words = shlex.split(line)
    except ValueError as error:
        raise PublishError(f"{path} line {number}: can't read the quoting: {error}") from error
    if not words or words[0] != "gh":
        raise PublishError(f"{path} line {number} doesn't start with gh: {line!r}")
    words = words[1:]
    command = tuple(words[:1]) if words[:1] == ["api"] else tuple(words[:2])
    if command not in COMMANDS:
        raise PublishError(f"{path} line {number}: gh {' '.join(command)} isn't an allowed command")
    expected, flags = COMMANDS[command]
    positionals, pairs = split_flags(path, number, words[len(command) :], flags)
    if len(positionals) != len(expected) or not all(
        pattern.match(value) for pattern, value in zip(expected, positionals, strict=True)
    ):
        raise PublishError(
            f"{path} line {number}: gh {' '.join(command)} takes "
            f"{len(expected)} plain argument(s) of the allowed form, not "
            f"{positionals!r}"
        )
    if command == ("api",) and not any(name in ("-X", "--method") for name, _ in pairs):
        # The method gh will use is stated, so what runs is what was checked.
        words = [*words, "--method", check_api(path, number, positionals[0], pairs, allow_input)]
    elif command == ("api",):
        check_api(path, number, positionals[0], pairs, allow_input)
    if command == ("pr", "merge") and all(name not in ("--merge", "--squash", "--disable-auto") for name, _ in pairs):
        raise PublishError(f"{path} line {number}: gh pr merge needs --merge or --squash")
    return words


def parse_commands(path: str, body: str, allow_input: bool = True) -> list[list[str]]:
    """Every command line of a gh message, checked; notes and blank lines are skipped."""
    commands = []
    for number, line in enumerate(body.splitlines(), start=1):
        if line.strip() and not line.strip().startswith("#"):
            commands.append(parse_command(path, number, line.strip(), allow_input))
    if not commands:
        raise PublishError(f"{path} lists no gh command")
    return commands


def split_message(path: str, text: str) -> tuple[dict[str, str], str]:
    """Splits one text file into its "key: value" fields and its body."""
    lines = text.splitlines()
    if SEPARATOR not in (line.strip() for line in lines):
        raise PublishError(f'{path} has no line holding only "{SEPARATOR}" before its text')
    fields = {}
    position = 0
    for position, line in enumerate(lines):
        if line.strip() == SEPARATOR:
            break
        if not line.strip():
            continue
        key, colon, value = line.partition(":")
        key = key.strip().lower()
        if not colon or not key:
            raise PublishError(f'{path} line {position + 1} is not "key: value": {line!r}')
        if key in fields:
            raise PublishError(f"{path} sets {key} twice")
        fields[key] = value.strip()
    body = "\n".join(lines[position + 1 :]).strip("\n") + "\n"
    if not body.strip():
        raise PublishError(f"{path} has no text after {SEPARATOR}")
    return fields, body


def check_keys(path: str, kind: str, fields: dict[str, str]) -> None:
    """Checks the keys a kind takes and needs, and the form of each value."""
    allowed = KINDS[kind]
    unknown = sorted(set(fields) - set(allowed))
    if unknown:
        raise PublishError(f"{path} has keys a {kind} doesn't take: {', '.join(unknown)}")
    missing = [key for key, required in allowed.items() if required and not fields.get(key)]
    if missing:
        raise PublishError(f"{path} is a {kind} without {', '.join(missing)}")
    for key in NUMBER_KEYS & set(fields):
        if not fields[key].isdigit():
            raise PublishError(f"{path} {key} must be a number, not {fields[key]!r}")
    if fields.get("draft", "true") not in ("true", "false"):
        raise PublishError(f"{path} draft must be true or false")
    for key in ("head", "base"):
        if key in fields and not BRANCH_NAME.match(fields[key]):
            raise PublishError(f"{path} {key} is not a branch name: {fields[key]!r}")
    if kind == "comment" and "reply-to" in fields and "edit" in fields:
        raise PublishError(f"{path} sets both reply-to and edit; a comment does one")


def check_type_label(path: str, fields: dict[str, str]) -> None:
    """A new issue carries exactly one type label, so a list by type never misses it.

    GitHub finds a label whatever its case, so the names are compared the same way.
    """
    types = [label for label in logins(fields.get("labels", "")) if label.lower() in TYPE_LABELS]
    if len(types) != 1:
        raise PublishError(
            f"{path} opens an issue with {len(types)} type labels; labels must name exactly one of "
            f"{', '.join(sorted(TYPE_LABELS))}"
        )


def check_head(path: str, fields: dict[str, str]) -> None:
    """A pull request's head must be a work branch: never main, a release, publish/ or claude/."""
    head = fields["head"]
    if not WORK_BRANCH.match(head) or TOOL_PREFIX.match(head) or head.startswith("release/"):
        raise PublishError(
            f"{path} head {head!r} isn't a work branch named by the branch rule, <type>/<issue number>-<plain words>"
        )
    if head == fields.get("base", "main"):
        raise PublishError(f"{path} head and base are both {head!r}")


def parse_message(path: str, text: str, allow_input: bool = True) -> Message:
    """Reads one text file into (kind, fields, body).

    Raises PublishError naming the file. A gh message's body is its checked list of commands.
    """
    fields, body = split_message(path, text)
    kind = fields.pop("kind", "")
    if kind not in KINDS:
        raise PublishError(f"{path} has kind {kind!r}; it must be one of {', '.join(KINDS)}")
    check_keys(path, kind, fields)
    if kind == "pull-request":
        check_head(path, fields)
    if kind == "issue" and "number" not in fields:
        check_type_label(path, fields)
    if kind == "gh":
        return kind, fields, parse_commands(path, body, allow_input)
    return kind, fields, body


def logins(value: str) -> list[str]:
    """The logins in a comma-separated list."""
    return [login.strip() for login in value.split(",") if login.strip()]


def text_commit_errors(changed_paths: list[str]) -> list[str] | None:
    """Why the pushed commit can't be a text commit, or None when it isn't one at all."""
    text_paths = [path for path in changed_paths if path.startswith(TEXT_FOLDER)]
    if not text_paths:
        return None
    others = [path for path in changed_paths if not path.startswith(TEXT_FOLDER)]
    if others:
        return [
            (
                f"the text commit changes files outside {TEXT_FOLDER}: {', '.join(others)}. "
                "Commit the work first and the text files in a commit of their own on top."
            )
        ]
    strays = [path for path in text_paths if not path.endswith((MESSAGE_SUFFIX, INPUT_SUFFIX))]
    if strays:
        return [
            (
                f"{', '.join(strays)}: files in {TEXT_FOLDER} end in {MESSAGE_SUFFIX} (a "
                f"message) or {INPUT_SUFFIX} (a gh api --input file)"
            )
        ]
    return []


def identity_errors(pushed_by: str | None, author_login: str | None, committer_login: str | None) -> list[str]:
    """Why a run isn't Yousef's own: who started it and whose the text commit is."""
    errors = []
    if (pushed_by or "").lower() != OWNER_LOGIN.lower():
        errors.append(f"the run was started by {pushed_by or 'nobody'}, not {OWNER_LOGIN}")
    for role, login in (("authored", author_login), ("committed", committer_login)):
        if (login or "").lower() != OWNER_LOGIN.lower():
            errors.append(f"the text commit was {role} by {login or 'an unknown account'}, not {OWNER_LOGIN}")
    return errors


def api_parts(words: list[str]) -> tuple[str, str, list[str]] | None:
    """A checked gh api command's (path, method, input files), or None for any other command.

    They are read from its flags, not its values.
    """
    if words[:1] != ["api"]:
        return None
    positionals, pairs = split_flags("", 0, words[1:], COMMANDS[("api",)][1])
    methods = [value for name, value in pairs if name in ("-X", "--method") and value is not None]
    inputs = [value for name, value in pairs if name == "--input" and value is not None]
    return (positionals[0], methods[0] if methods else "GET", inputs)


def input_files(words: list[str]) -> list[str]:
    """The --input files of a checked gh api command."""
    parts = api_parts(words)
    return parts[2] if parts else []


def file_mode_errors(entries: list[tuple[str, str]]) -> list[str]:
    """Every file in the text commit's folder must be a plain file, never a link.

    gh reads an --input file from the working tree, so a link would send a file of the runner's
    instead. entries are the (mode, path) pairs git ls-tree lists.
    """
    return [
        f"{path} isn't a plain file (mode {mode}); the folder holds only plain text files"
        for mode, path in entries
        if mode not in ("100644", "100755")
    ]


def file_modes(commit: str, paths: list[str]) -> list[tuple[str, str]]:
    """The (mode, path) of each of paths in commit's tree."""
    entries: list[tuple[str, str]] = []
    for line in git("ls-tree", "-z", commit, "--", *paths).split("\0"):
        if line:
            meta, path = line.split("\t", 1)
            entries.append((meta.split()[0], path))
    return entries


def input_file_errors(commands: list[list[str]], published_paths: set[str]) -> list[str]:
    """Every gh api --input file must be a file the same text commit adds or changes."""
    return [
        f"--input {value} isn't a file this text commit adds or changes"
        for words in commands
        for value in input_files(words)
        if value not in published_paths
    ]


def head_move(head_commit: str | None, work_commit: str, is_ancestor: Callable[[str, str], bool]) -> str:
    """What to do with the pull request's head branch: "create", "keep" or "fast-forward".

    head_commit is None when the branch doesn't exist; is_ancestor(older, newer) asks git.
    """
    if head_commit is None:
        return "create"
    if head_commit == work_commit or is_ancestor(work_commit, head_commit):
        return "keep"
    if is_ancestor(head_commit, work_commit):
        return "fast-forward"
    raise PublishError(
        f"the head branch is at {head_commit}, which the work commit {work_commit} doesn't "
        "build on. Rebase the work on the head branch, or push the head branch yourself first."
    )


def gained_commit_errors(commits: list[tuple[str, bool]], changed_paths: list[str]) -> list[str]:
    """Errors for the commits a head branch would gain: commits is a list of (sha, verified)."""
    errors = [f"commit {sha} is not Verified" for sha, verified in commits if not verified]
    leaked = [path for path in changed_paths if path.startswith(TEXT_FOLDER)]
    if leaked:
        errors.append(
            f"the work commits touch {TEXT_FOLDER} ({', '.join(leaked)}), which must never reach a pull request"
        )
    return errors


def git(*arguments: str, environment: dict[str, str] | None = None) -> str:
    """Runs git and returns what it printed."""
    # The arguments are this script's own, commit ids from the push event and branch names
    # checked against BRANCH_NAME.
    completed = subprocess.run(
        [GIT, "--literal-pathspecs", *arguments],
        check=True,
        capture_output=True,
        env=environment,
    )
    return completed.stdout.decode("utf-8", "replace")


# The seconds before each new try to reach GitHub. A runner's name lookup can fail for a moment.
REACH_WAITS = (2, 5, 10)


def read_answer(request: urllib.request.Request) -> bytes:
    """Sends the request and returns the answer's body.

    It tries again only when the connection was never made: then GitHub got nothing, so no write
    can happen twice.

    Raises:
        HTTPError: GitHub answered with a refusal.
        PublishError: GitHub couldn't be reached.
    """
    for wait in (*REACH_WAITS, None):
        try:
            # `GitHub.request` checked the address: only HTTPS, to GitHub's API.
            with urllib.request.urlopen(request, timeout=30) as response:  # noqa: S310
                return response.read()
        except urllib.error.HTTPError:
            raise
        except urllib.error.URLError as error:
            never_sent = isinstance(error.reason, socket.gaierror | ConnectionRefusedError)
            if wait is None or not never_sent:
                raise PublishError(f"GitHub can't be reached: {error.reason}") from error
            time.sleep(wait)
    raise AssertionError("the last try returns or raises")


class GitHub:
    """The repository on GitHub, through its REST API and git, as the token's account."""

    def __init__(self, token: str, repository: str) -> None:
        self.token = token
        self.repository = repository
        self.owner = repository.split("/", maxsplit=1)[0]
        api = os.environ.get("GITHUB_API_URL", "https://api.github.com")
        server = os.environ.get("GITHUB_SERVER_URL", "https://github.com")
        self.base = f"{api}/repos/{repository}"
        self.remote = f"{server}/{repository}.git"
        credential = base64.b64encode(f"x-access-token:{token}".encode()).decode()
        # The token goes to git through the environment, never on its command line.
        self.git_environment = {
            **os.environ,
            "GIT_TERMINAL_PROMPT": "0",
            "GIT_CONFIG_COUNT": "1",
            "GIT_CONFIG_KEY_0": f"http.{server}/.extraheader",
            "GIT_CONFIG_VALUE_0": f"AUTHORIZATION: basic {credential}",
        }

    def request(
        self,
        method: str,
        path: str,
        payload: dict[str, Any] | None = None,
    ) -> Any:  # noqa: ANN401 - GitHub's JSON answer is an object or a list, by endpoint
        """Sends one API request and returns the decoded answer.

        A 404 raises NotFoundError; `request_if_present` turns it into None.
        """
        url = f"{self.base}{path}"
        if not url.startswith("https://"):
            raise ValueError(f"Refusing a URL that isn't HTTPS: {url}")
        data = json.dumps(payload).encode() if payload is not None else None
        # Checked above: only HTTPS, to GitHub's API.
        request = urllib.request.Request(  # noqa: S310
            url,
            data=data,
            method=method,
            headers={
                "Authorization": f"Bearer {self.token}",
                "Accept": "application/vnd.github+json",
                "X-GitHub-Api-Version": "2022-11-28",
                "Content-Type": "application/json",
            },
        )
        try:
            text = read_answer(request)
        except urllib.error.HTTPError as error:
            # A 404 is told apart before the body is read, so a body that fails to arrive
            # can't turn a missing branch into a refusal.
            if error.code == 404:
                raise NotFoundError(f"GitHub found nothing at {method} {path}: 404") from error
            detail = error.read().decode("utf-8", "replace")[:500]
            raise PublishError(f"GitHub refused {method} {path}: {error.code} {detail}") from error
        return json.loads(text) if text else {}

    def request_if_present(self, method: str, path: str) -> Any:  # noqa: ANN401 - as `request`
        """Sends one API request and returns the decoded answer, or None when GitHub answers 404."""
        try:
            return self.request(method, path)
        except NotFoundError:
            return None

    def verified(self, sha: str) -> bool:
        """Whether GitHub shows the commit as Verified."""
        commit = self.request("GET", f"/commits/{sha}")
        return bool(commit["commit"]["verification"]["verified"])

    def commit_accounts(self, sha: str) -> tuple[str | None, str | None]:
        """The GitHub accounts a commit's author and committer emails belong to."""
        commit = self.request("GET", f"/commits/{sha}")
        return ((commit.get("author") or {}).get("login"), (commit.get("committer") or {}).get("login"))

    def run_gh(self, words: list[str]) -> str:
        """Runs one checked gh command with the token, no shell, in this repo only."""
        environment = {
            "PATH": os.environ.get("PATH", ""),
            "HOME": os.environ.get("HOME", ""),
            "GH_TOKEN": self.token,
            "GH_REPO": self.repository,
            "GH_PROMPT_DISABLED": "1",
            "GH_NO_UPDATE_NOTIFIER": "1",
            "NO_COLOR": "1",
        }
        # words passed parse_command: an allowed command, flags and values only.
        completed = subprocess.run(
            [GH_EXECUTABLE, *words],
            check=False,
            capture_output=True,
            env=environment,
            timeout=120,
        )
        output = (completed.stdout + completed.stderr).decode("utf-8", "replace").strip()
        if completed.returncode != 0:
            raise PublishError(f"gh {' '.join(words)} failed ({completed.returncode}): {output[:1000]}")
        return output

    def branch_commit(self, name: str) -> str | None:
        """The commit the branch points at, or None when there is no such branch."""
        ref = self.request_if_present("GET", f"/git/ref/heads/{name}")
        return ref["object"]["sha"] if ref else None

    def fetch(self, *refs: str) -> None:
        """Fetches refs from the repository."""
        git("fetch", "--quiet", "--no-tags", self.remote, *refs, environment=self.git_environment)

    def push(self, lease: str, refspec: str) -> None:
        """Pushes a refspec with the lease given."""
        git("push", "--porcelain", lease, self.remote, refspec, environment=self.git_environment)


def is_ancestor(older: str, newer: str) -> bool:
    """Whether `older` is an ancestor of `newer`, or the same commit."""
    result = subprocess.run(
        [GIT, "merge-base", "--is-ancestor", older, newer],
        check=False,
        capture_output=True,
    )
    # 1 means "not an ancestor"; anything else is git failing, such as a commit it doesn't have.
    if result.returncode not in (0, 1):
        detail = result.stderr.decode("utf-8", "replace").strip()
        raise PublishError(f"git couldn't compare {older[:12]} with {newer[:12]}: {detail}")
    return result.returncode == 0


class Summary:
    """The run summary, written a line at a time.

    What was posted is there even if a run stops part way.
    """

    def __init__(self) -> None:
        path = os.environ.get("GITHUB_STEP_SUMMARY")
        self.path = Path(path) if path else None

    def write(self, text: str) -> None:
        """Prints a line and adds it to the summary, when the run has one."""
        print(text)
        if self.path:
            with self.path.open("a", encoding="utf-8") as summary:
                summary.write(text + "\n")


def move_head(github: GitHub, fields: dict[str, str], work_commit: str) -> str:
    """Moves or creates the pull request's head branch at the work; returns what was done."""
    head = fields["head"]
    base = fields.get("base", "main")
    head_commit = github.branch_commit(head)
    github.fetch(
        f"+refs/heads/{base}:refs/remotes/publisher/{base}",
        *([f"+refs/heads/{head}:refs/remotes/publisher/{head}"] if head_commit else []),
    )
    action = head_move(head_commit, work_commit, is_ancestor)
    if action == "keep":
        return action
    since = head_commit or f"refs/remotes/publisher/{base}"
    shas = [sha for sha in git("rev-list", f"{since}..{work_commit}").split() if sha]
    # Every path each gained commit touches, merges included, so a text file added in one
    # commit and deleted in a later one is still seen.
    paths = sorted(
        {
            path
            for path in git("log", "-m", "--format=", "--name-only", "-z", f"{since}..{work_commit}").split("\0")
            if path
        }
    )
    errors = gained_commit_errors([(sha, github.verified(sha)) for sha in shas], paths)
    if errors:
        raise PublishError(f"can't move {head}: " + "; ".join(errors))
    # Without --force git refuses anything but a create or a fast-forward, and the lease makes
    # a branch pushed to since this run looked at it fail instead of being moved.
    lease = f"--force-with-lease=refs/heads/{head}:{head_commit or ''}"
    github.push(lease, f"{work_commit}:refs/heads/{head}")
    return action


def post_pull_request(
    github: GitHub, fields: dict[str, str], body: str, work_commit: str, report: Callable[[str], None]
) -> list[str]:
    """Opens or updates the pull request from head into base; returns any later errors.

    It gives the pull request's link to `report` as soon as it exists, so a failed assignee or
    reviewer request after it still shows it.
    """
    action = move_head(github, fields, work_commit)
    head = fields["head"]
    base = fields.get("base", "main")
    # The head and the base both, so a message for another base never edits this one's text.
    pulls = github.request("GET", f"/pulls?state=open&head={github.owner}:{head}&base={base}")
    if pulls:
        number = pulls[0]["number"]
        pull = github.request("PATCH", f"/pulls/{number}", {"title": fields["title"], "body": body})
        verb = "Updated"
    else:
        pull = github.request(
            "POST",
            "/pulls",
            {
                "title": fields["title"],
                "body": body,
                "head": head,
                "base": base,
                "draft": fields.get("draft", "true") == "true",
            },
        )
        number = pull["number"]
        verb = "Opened"
    head_note = {"keep": "head unchanged", "create": f"made {head}", "fast-forward": f"moved {head}"}[action]
    report(f"{verb} pull request [#{number}]({pull['html_url']}) ({head_note})")
    warnings: list[str] = []
    if fields.get("assignees"):
        github.request("POST", f"/issues/{number}/assignees", {"assignees": logins(fields["assignees"])})
    reviewers = [
        login for login in logins(fields.get("reviewers", "")) if login.lower() != pull["user"]["login"].lower()
    ]
    if len(reviewers) < len(logins(fields.get("reviewers", ""))):
        warnings.append(
            "GitHub doesn't let a pull request's author be asked to review it, so that reviewer was left out"
        )
    if reviewers:
        github.request("POST", f"/pulls/{number}/requested_reviewers", {"reviewers": reviewers})
    return warnings


def missing_labels(github: IssueWriter, names: list[str]) -> list[str]:
    """Returns the names the repository has no label for."""

    def is_missing(name: str) -> bool:
        # A slash in a name is quoted too, and dots alone can't be, or the path would lead out of
        # the labels.
        path = f"/labels/{urllib.parse.quote(name, safe='')}"
        return name in {".", ".."} or github.request_if_present("GET", path) is None

    return [name for name in names if is_missing(name)]


def post_issue(github: IssueWriter, fields: dict[str, str], body: str) -> tuple[str, list[str]]:
    """Opens or updates the issue; returns what was done and any later errors."""
    payload: dict[str, str | list[str]] = {"title": fields["title"], "body": body}
    if fields.get("labels"):
        names = logins(fields["labels"])
        # GitHub makes a label it doesn't know when an issue names it, so a slip would add one.
        if missing := missing_labels(github, names):
            raise PublishError(f"The repository has no label {', '.join(missing)}; the label lists say which it has")
        payload["labels"] = names
    if fields.get("assignees"):
        payload["assignees"] = logins(fields["assignees"])
    if fields.get("number"):
        issue = github.request("PATCH", f"/issues/{fields['number']}", payload)
        return f"Updated issue [#{issue['number']}]({issue['html_url']})", []
    issue = github.request("POST", "/issues", payload)
    return f"Opened issue [#{issue['number']}]({issue['html_url']})", []


def post_comment(github: GitHub, fields: dict[str, str], body: str) -> tuple[str, list[str]]:
    """Posts, edits or replies with the comment; returns what was done and any later errors."""
    number = fields["on"]
    if fields.get("reply-to"):
        comment = github.request("POST", f"/pulls/{number}/comments/{fields['reply-to']}/replies", {"body": body})
        return f"Replied on #{number}: {comment['html_url']}", []
    if fields.get("edit"):
        # GitHub edits a comment by its id alone, so check it is on the issue the message names.
        current = github.request("GET", f"/issues/comments/{fields['edit']}")
        if not current["issue_url"].endswith(f"/issues/{number}"):
            raise PublishError(f"comment {fields['edit']} isn't on #{number}; it is on {current['html_url']}")
        comment = github.request("PATCH", f"/issues/comments/{fields['edit']}", {"body": body})
        return f"Edited a comment on #{number}: {comment['html_url']}", []
    comment = github.request("POST", f"/issues/{number}/comments", {"body": body})
    return f"Commented on #{number}: {comment['html_url']}", []


def read_messages(text_commit: str) -> list[tuple[str, Message]]:
    """The (path, (kind, fields, body)) of each message file the text commit adds or changes.

    They come in name order. A file it deletes has nothing to publish; an input file is read by gh.
    """
    paths = sorted(
        path
        for path in git(
            "diff-tree", "--no-commit-id", "--name-only", "-r", "-z", "--root", "--diff-filter=AM", text_commit
        ).split("\0")
        if path
    )
    messages = [
        (path, parse_message(path, git("show", f"{text_commit}:{path}")))
        for path in paths
        if path.endswith(MESSAGE_SUFFIX)
    ]
    errors = []
    for _path, (_kind, _values, body) in messages:
        if isinstance(body, list):
            errors += input_file_errors(body, set(paths))
    if errors:
        raise PublishError("; ".join(errors))
    return messages


def pushed_branch_errors(messages: list[tuple[str, Message]], branch: str) -> list[str]:
    """A gh message may not delete the pushed branch.

    The run deletes it itself once it is done, and only while it is still at the text commit.
    """
    target = f"repos/{{owner}}/{{repo}}/git/refs/heads/{branch}"
    deletes = [
        api_parts(words) for _path, (_kind, _values, body) in messages if isinstance(body, list) for words in body
    ]
    return [
        f"a gh message deletes {branch}, the pushed branch this run deletes itself"
        for parts in deletes
        if parts and parts[1] == "DELETE" and parts[0] == target
    ]


def run_commands(github: GitHub, commands: list[list[str]], path: str, summary: SummaryWriter) -> None:
    """Runs a gh message's commands in order, stopping at the first that fails.

    Each result is in the summary as soon as it is done, so a later failure doesn't hide what
    already ran.
    """
    summary.write(f"- {path}: {len(commands)} gh command(s)")
    for words in commands:
        output = github.run_gh(words)
        shown = output if len(output) <= 1500 else output[:1500] + " ..."
        summary.write(f"  - `gh {shlex.join(words)}`" + (f": {shown}" if shown else ""))


def publish(github: GitHub, path: str, message: Message, work_commit: str | None, summary: SummaryWriter) -> None:
    """Publishes one message and writes what it did to the summary."""
    kind, fields, body = message
    if isinstance(body, list):
        run_commands(github, body, path, summary)
        return
    if kind == "pull-request":
        if work_commit is None:
            raise PublishError("a pull request needs a text commit to take its work from")
        warnings = post_pull_request(github, fields, body, work_commit, lambda line: summary.write(f"- {path}: {line}"))
    else:
        line, warnings = post_issue(github, fields, body) if kind == "issue" else post_comment(github, fields, body)
        summary.write(f"- {path}: {line}")
    for warning in warnings:
        print(f"::warning::{path}: {warning}")


def work_under(github: Remote, text_commit: str) -> str:
    """The commit a pushed text commit sits on.

    That is its only parent when it changes nothing but text files, else the pushed commit itself,
    which then holds work and no text.
    """
    environment = github.git_environment
    parents = git("rev-list", "--parents", "-n", "1", text_commit, environment=environment).split()
    if len(parents) != 2:
        return text_commit
    listed = git("diff-tree", "--no-commit-id", "--name-only", "-r", "-z", text_commit, environment=environment)
    paths = [path for path in listed.split("\0") if path]
    if paths and all(path.startswith(TEXT_FOLDER) for path in paths):
        return parents[1]
    return text_commit


def branches_holding(github: Remote, commit: str) -> list[str]:
    """The repo's branches that already hold a commit, leaving out publish branches.

    Those go away themselves.
    """
    prefix = "refs/remotes/publisher-holding/"
    github.fetch(f"+refs/heads/*:{prefix}*")
    holding = git(
        "for-each-ref", "--format=%(refname)", "--contains", commit, prefix, environment=github.git_environment
    ).split()
    names = [ref[len(prefix) :] for ref in holding]
    return [name for name in names if not name.startswith("publish/")]


def branch_tip(github: Remote, branch: str) -> str | None:
    """The commit the branch points at now, or None once the branch is gone.

    It is fetched so it can be read here.
    """
    if github.branch_commit(branch) is None:
        return None
    tip_ref = f"refs/remotes/publisher-tip/{branch}"
    github.fetch(f"+refs/heads/{branch}:{tip_ref}")
    return git("rev-parse", tip_ref, environment=github.git_environment).strip()


def last_push(github: GitHub, branch: str) -> dict[str, Any] | None:
    """The latest change on record for the branch: who made it, how, and where it left it."""
    ref = urllib.parse.quote(f"refs/heads/{branch}", safe="")
    changes = github.request("GET", f"/activity?ref={ref}&per_page=1")
    return changes[0] if changes else None


def last_push_problem(change: dict[str, Any] | None, pushed_by: str, tip: str) -> str | None:
    """Why the change that made the branch's tip isn't one this run may publish, or None.

    It must be a plain push (not a forced one) by the account that started this run, to that tip.
    """
    if not change:
        return "no change to it is on record"
    if change.get("after") != tip:
        return "the latest change on record didn't leave it there"
    # A new branch is recorded as a branch creation, a fast-forward as a push; both are plain.
    if change.get("activity_type") not in {"push", "branch_creation"}:
        return f"it got there through a {change.get('activity_type')}, not a plain push"
    login = (change.get("actor") or {}).get("login")
    if login != pushed_by:
        return f"{login} pushed it, not {pushed_by}"
    return None


def clear_pushed_branch(github: Remote, branch: str, text_commit: str, summary: SummaryWriter) -> str | None:
    """Takes the pushed publish branch away once the run ends, passed or failed.

    It does so only while the branch is still at the text commit. It is deleted when another branch
    already holds the work under the text commit (the pull request's head after a move, or main),
    else moved back to that work, so a failed run never loses work that is nowhere else. Returns why
    it couldn't, or None. A branch pushed to since is left to that push's own run.
    """
    if not PUBLISH_BRANCH.match(branch):
        return f"{branch} isn't a publish branch, so it is left as it is"
    work_commit = work_under(github, text_commit)
    holders = branches_holding(github, work_commit)
    lease = f"--force-with-lease=refs/heads/{branch}:{text_commit}"
    if holders:
        refspec, done = f":refs/heads/{branch}", f"Deleted {branch}: {holders[0]} holds its work."
    elif work_commit != text_commit:
        refspec = f"+{work_commit}:refs/heads/{branch}"
        done = (
            f"Kept {branch} at the work commit {work_commit[:12]}, since no other branch "
            "holds it. Push the work to its own branch; the next text commit can reuse "
            "this name."
        )
    else:
        summary.write(f"\nKept {branch}: no other branch holds its commit.")
        return None
    try:
        github.push(lease, refspec)
    except subprocess.CalledProcessError as error:
        now = github.branch_commit(branch)
        if now is None:
            summary.write(f"\n{branch} was already deleted.")
            return None
        if now != text_commit:
            summary.write(f"\nLeft {branch} alone: it was pushed to after the text commit.")
            return None
        detail = (error.stderr or b"").decode("utf-8", "replace").strip()
        return f"{branch} couldn't be cleared: {detail}"
    summary.write(f"\n{done}")
    return None


def run_request(token: str, request: str) -> int:
    """A manual run: one message from REQUEST, started by Yousef on main.

    It has no text commit, so it can't open or update a pull request, which needs one, nor read an
    --input file.
    """
    path = "the manual run's request"
    kind, fields, body = parse_message(path, request.replace("\r\n", "\n"), allow_input=False)
    if kind == "pull-request":
        raise PublishError("a manual run can't open or update a pull request; push a text commit for that")
    github = GitHub(token, os.environ["GITHUB_REPOSITORY"])
    summary = Summary()
    summary.write("### Manual run\n")
    publish(github, "request", (kind, fields, body), None, summary)
    return 0


def run() -> int:
    """Publishes what the push or the manual run asks for."""
    token = os.environ.get("TEXT_PUBLISHER_TOKEN", "")
    pushed_by = os.environ.get("PUSHED_BY", "")
    request = os.environ.get("REQUEST")
    if request is not None:
        errors = identity_errors(pushed_by, OWNER_LOGIN, OWNER_LOGIN)
        if errors:
            raise PublishError(errors[0])
        if not token:
            raise PublishError(
                "the TEXT_PUBLISHER_TOKEN variable is empty: the workflow maps the project's text "
                "publisher secret into it"
            )
        return run_request(token, request)
    return run_text_commit(token, pushed_by, os.environ["TEXT_COMMIT"], os.environ["PUSHED_BRANCH"])


def changed_paths(text_commit: str) -> list[str]:
    """The paths the pushed commit changes.

    git lists none for a merge, so its tree decides: a merge that holds text files can't be
    published, one without them isn't a text commit.
    """
    parents = git("rev-list", "--parents", "-n", "1", text_commit).split()[1:]
    if len(parents) == 1:
        return [
            path
            for path in git("diff-tree", "--no-commit-id", "--name-only", "-r", "-z", "--root", text_commit).split("\0")
            if path
        ]
    if git("ls-tree", "-r", "--name-only", text_commit, "--", TEXT_FOLDER).strip():
        raise PublishError(
            f"the pushed commit {text_commit} has {len(parents)} parents; a "
            "text commit has exactly one, on top of the work"
        )
    return []


def run_text_commit(token: str, pushed_by: str, text_commit: str, branch: str) -> int:
    """A push to a publish branch: the text commit's messages, all checked before any is posted.

    The branch is cleared at the end, whether the run passed or failed.
    """
    if not token:
        raise PublishError(
            "the TEXT_PUBLISHER_TOKEN variable is empty: the workflow maps the project's text "
            "publisher secret into it. Yousef makes it; see the workflow file's comment."
        )
    github = GitHub(token, os.environ["GITHUB_REPOSITORY"])
    summary = Summary()
    tip = branch_tip(github, branch)
    if tip is None:
        print(f"{branch} is gone: an earlier run on it already published and cleared it.")
        return 0
    if tip != text_commit:
        # Runs on one branch take turns but may start out of order, and a newer pending run can be
        # replaced by an older one, so a run works on the branch as it is now: the newest push is
        # the one published and cleared, and an older one never overwrites it. The push that made
        # the tip must pass what the job's condition asks of a run's own push.
        problem = last_push_problem(last_push(github, branch), pushed_by, tip)
        if problem:
            print(f"::warning::{branch} is now at {tip[:12]}, but {problem}; it isn't published or cleared.")
            return 0
        print(f"{branch} moved on from {text_commit[:12]} to {tip[:12]}; publishing it as it is now.")
        text_commit = tip
    return publish_checked_out(
        github,
        branch,
        text_commit,
        summary,
        lambda commit: publish_text_commit(github, pushed_by, commit, branch, summary),
    )


def publish_checked_out(
    github: Remote,
    branch: str,
    text_commit: str,
    summary: SummaryWriter,
    publish_messages: Callable[[str], None],
) -> int:
    """Checks the text commit out, publishes it and clears the branch; returns the exit status.

    gh reads --input files from the working tree, so it must hold the commit being published. The
    workflow's own checkout leaves it on main when the commit wasn't there to fetch yet: a branch
    cleared by an earlier run and then pushed again with the same commit. The checkout is inside
    the try, so one that fails still clears the branch, and it fails as a PublishError, which
    main reports as the run's error.
    """
    try:
        try:
            git("checkout", "--quiet", "--detach", text_commit, environment=github.git_environment)
        except subprocess.CalledProcessError as error:
            reason = error.stderr.decode("utf-8", "replace").strip()
            raise PublishError(f"could not check out {text_commit[:12]}: {reason}") from error
        publish_messages(text_commit)
    finally:
        failure = clear_pushed_branch(github, branch, text_commit, summary)
        if failure:
            print(f"::error::{failure}", file=sys.stderr)
    return 1 if failure else 0


def publish_text_commit(github: GitHub, pushed_by: str, text_commit: str, branch: str, summary: SummaryWriter) -> None:
    """Checks the pushed branch and the text commit whole, then publishes each message."""
    if not PUBLISH_BRANCH.match(branch):
        raise PublishError(
            f"{branch} isn't a publish branch; push the text commit to publish/<issue number>-<plain words>"
        )
    errors = text_commit_errors(changed_paths(text_commit))
    if errors is None:
        print(f"{text_commit} changes no file under {TEXT_FOLDER}, so it isn't a text commit.")
        return
    if errors:
        raise PublishError(errors[0])
    text_paths = [path for path in changed_paths(text_commit) if path.startswith(TEXT_FOLDER)]
    errors = file_mode_errors(file_modes(text_commit, text_paths))
    if errors:
        raise PublishError(errors[0])
    # Every message is read and checked before anything is published or moved.
    messages = read_messages(text_commit)
    errors = pushed_branch_errors(messages, branch)
    if errors:
        raise PublishError(errors[0])
    if not github.verified(text_commit):
        raise PublishError(f"the text commit {text_commit} is not Verified")
    errors = identity_errors(pushed_by, *github.commit_accounts(text_commit))
    if errors:
        raise PublishError("; ".join(errors))
    work_commit = git("rev-parse", f"{text_commit}^").strip()
    summary.write(f"### Text commit {text_commit[:12]} on {branch}\n")
    for path, message in messages:
        publish(github, path, message, work_commit, summary)


PULL_REQUEST_SAMPLE = """kind: pull-request
title: Open pull requests from a workflow
head: ci/111-post-github-text-from-a-workflow
draft: false
reviewers: SomeReviewer

---
Closes #111

## What changed and why

The text.
"""


def parse_cases() -> list[Case]:
    """How text files are read."""

    def errors_of(text: str, path: str = ".github/text-to-publish/message.md") -> list[str]:
        try:
            parse_message(path, text)
        except PublishError as error:
            return [str(error)]
        return []

    kind, fields, body = parse_message("sample", PULL_REQUEST_SAMPLE)
    read_right = (
        kind == "pull-request"
        and isinstance(body, str)
        and fields["head"].startswith("ci/111")
        and fields["draft"] == "false"
        and body.startswith("Closes #111\n")
        and body.endswith("The text.\n")
        and "---" not in body
    )
    ruled_body = parse_message("ruled", "kind: issue\ntitle: Ruled\nlabels: docs\n---\nabove\n\n---\nbelow\n")[2]
    return [
        ("a pull request message is read into its kind, keys and text", [] if read_right else ["read wrong"], 0),
        ("a later --- line is part of the text", [] if ruled_body == "above\n\n---\nbelow\n" else ["cut"], 0),
        ("a message without --- fails", errors_of("kind: issue\ntitle: Only\n"), 1),
        ("an unknown kind fails", errors_of("kind: discussion\ntitle: Talk\n---\nText\n"), 1),
        ("a missing kind fails", errors_of("title: Talk\n---\nText\n"), 1),
        ("a pull request without head fails", errors_of("kind: pull-request\ntitle: Work\n---\nText\n"), 1),
        ("a key the kind doesn't take fails", errors_of("kind: issue\ntitle: Work\nhead: ci/1-work\n---\nText\n"), 1),
        ("a key set twice fails", errors_of("kind: issue\ntitle: One\ntitle: Two\n---\nText\n"), 1),
        ("a line that isn't key: value fails", errors_of("kind: issue\ntitle Work\n---\nText\n"), 1),
        ("a comment number that isn't a number fails", errors_of("kind: comment\non: #12\n---\nText\n"), 1),
        (
            "a comment that both replies and edits fails",
            errors_of("kind: comment\non: 3\nreply-to: 4\nedit: 5\n---\nText\n"),
            1,
        ),
        ("a message with no text fails", errors_of("kind: issue\ntitle: Work\n---\n\n"), 1),
        ("a comment with on and text passes", errors_of("kind: comment\non: 12\n---\nThanks.\n"), 0),
        ("keys are read whatever their case", errors_of("Kind: issue\nTitle: Work\nLabels: fix\n---\nText\n"), 0),
        (
            "a new issue with one type label among others passes",
            errors_of("kind: issue\ntitle: Work\nlabels: review-follow-up, fix\n---\nText\n"),
            0,
        ),
        ("a new issue without labels fails", errors_of("kind: issue\ntitle: Work\n---\nText\n"), 1),
        (
            "a new issue without a type label fails",
            errors_of("kind: issue\ntitle: Work\nlabels: hold\n---\nText\n"),
            1,
        ),
        (
            "a new issue with two type labels fails",
            errors_of("kind: issue\ntitle: Work\nlabels: fix, docs\n---\nText\n"),
            1,
        ),
        (
            "two type labels in different cases fail too",
            errors_of("kind: issue\ntitle: Work\nlabels: fix, DOCS\n---\nText\n"),
            1,
        ),
        ("a type label in capitals counts", errors_of("kind: issue\ntitle: Work\nlabels: FIX\n---\nText\n"), 0),
        (
            "an issue's new text needs no labels",
            errors_of("kind: issue\nnumber: 12\ntitle: Work\n---\nText\n"),
            0,
        ),
    ]


def head_rule_cases() -> list[Case]:
    """Which branches a pull request may name as its head."""

    def errors_of(text: str) -> list[str]:
        try:
            parse_message(".github/text-to-publish/message.md", text)
        except PublishError as error:
            return [str(error)]
        return []

    return [
        (
            "a draft that isn't true or false fails",
            errors_of("kind: pull-request\ntitle: Work\nhead: ci/1-work\ndraft: yes\n---\nText\n"),
            1,
        ),
        ("a head with spaces fails", errors_of("kind: pull-request\ntitle: Work\nhead: ci/1 work\n---\nText\n"), 1),
        ("main as the head fails", errors_of("kind: pull-request\ntitle: Work\nhead: main\n---\nText\n"), 1),
        ("a claude/ head fails", errors_of("kind: pull-request\ntitle: Work\nhead: claude/1-work\n---\nText\n"), 1),
        ("a publish/ head fails", errors_of("kind: pull-request\ntitle: Work\nhead: publish/1-work\n---\nText\n"), 1),
        (
            "a release/ head fails, even one named like work",
            errors_of("kind: pull-request\ntitle: Work\nhead: release/92-clock-hop\n---\nText\n"),
            1,
        ),
        (
            "a head the branch rule doesn't name fails",
            errors_of("kind: pull-request\ntitle: Work\nhead: release/1.2\n---\nText\n"),
            1,
        ),
        (
            "a head equal to its base fails",
            errors_of("kind: pull-request\ntitle: Work\nhead: ci/1-work\nbase: ci/1-work\n---\nText\n"),
            1,
        ),
        (
            "a work branch named by the branch rule passes",
            errors_of("kind: pull-request\ntitle: Work\nhead: fix/92-clock-hop\n---\nText\n"),
            0,
        ),
    ]


def text_errors(changed_paths: list[str]) -> list[str]:
    """What text_commit_errors finds in a text commit, with one error when it isn't one at all."""
    errors = text_commit_errors(changed_paths)
    return ["not a text commit"] if errors is None else errors


def commit_cases() -> list[Case]:
    """Which pushed commits are text commits, and what a head branch may gain."""
    no_text = text_commit_errors(["Sources/Clock.swift"])
    return [
        ("a commit with no text file is not a text commit", [] if no_text is None else ["treated as text"], 0),
        ("a text-only commit passes", text_errors([".github/text-to-publish/pr.md"]), 0),
        (
            "a text commit that also changes work fails",
            text_errors([".github/text-to-publish/pr.md", "README.md"]),
            1,
        ),
        (
            "a file merely named text-to-publish elsewhere is not a text file",
            [] if text_commit_errors(["docs/text-to-publish/pr.md"]) is None else ["treated as text"],
            0,
        ),
        ("verified work commits pass", gained_commit_errors([("abc1", True)], ["README.md"]), 0),
        ("an unverified work commit fails", gained_commit_errors([("abc1", True), ("abc2", False)], ["README.md"]), 1),
        (
            "work that touches the text folder fails",
            gained_commit_errors([("abc1", True)], [".github/text-to-publish/pr.md"]),
            1,
        ),
    ]


def head_cases() -> list[Case]:
    """How a pull request's head branch is moved. History: base <- work1 <- work2."""
    order = ["base", "work1", "work2"]

    def ancestor(older: str, newer: str) -> bool:
        return older in order and newer in order and order.index(older) <= order.index(newer)

    def move(head_commit: str | None, work_commit: str) -> str:
        try:
            return head_move(head_commit, work_commit, ancestor)
        except PublishError:
            return "refused"

    return [
        (
            f"head at {head} with work at {work} is {expected}",
            [] if move(head, work) == expected else [move(head, work)],
            0,
        )
        for head, work, expected in (
            (None, "work2", "create"),
            ("work1", "work2", "fast-forward"),
            ("work2", "work2", "keep"),
            ("work2", "base", "keep"),
            ("sideways", "work2", "refused"),
        )
    ]


def command_errors(line: str, allow_input: bool = True) -> list[str]:
    """The errors parsing one command line gives."""
    try:
        parse_command("commands.md", 1, line, allow_input)
    except PublishError as error:
        return [str(error)]
    return []


def allowed_command_cases() -> list[Case]:
    """Gh command lines the allowlist lets through."""
    passing = (
        "gh pr edit 12 --add-label hold --remove-label 'needs review'",
        "gh pr edit 12 --add-reviewer coderabbitai --add-assignee JoeOCT91",
        "gh pr ready 12",
        "gh pr ready 12 --undo",
        "gh pr merge 12 --squash --auto",
        "gh pr merge 12 --squash --match-head-commit " + "a" * 40,
        "gh pr merge 12 --merge --auto",
        "gh pr merge 12 --merge --auto --subject 'Check the pull request rules (#12)'",
        "gh pr merge 12 --merge --match-head-commit " + "a" * 40,
        "gh pr merge 12 --disable-auto",
        "gh pr close 12",
        "gh issue edit 128 --add-label ci --title 'A new title'",
        "gh issue close 128 --reason 'not planned'",
        "gh run rerun 46267195053 --failed",
        "gh workflow run delete-unused-claude-branches.yml --ref main -f dry-run=true",
        "gh api repos/{owner}/{repo}/rulesets",
        "gh api repos/{owner}/{repo}/pulls?state=open --paginate",
        "gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/fix/127-reviewer-approvals",
        "gh api --method=PUT repos/{owner}/{repo}/rulesets/42 --input .github/text-to-publish/ruleset.json",
    )
    return [(f"allowed: {line}", command_errors(line), 0) for line in passing]


# gh command lines the allowlist refuses, as (case name, line), for refused_command_cases.
REFUSED_COMMANDS = (
    ("not gh", "git push origin main"),
    ("a command not listed", "gh repo delete joeoct-oss/some-repository --yes"),
    ("another repo", "gh pr merge 12 --squash --repo someone/else"),
    ("a body from the runner", "gh pr edit 12 --body-file /etc/passwd"),
    ("a merge commit body", "gh pr merge 12 --merge --body 'Mine'"),
    ("an auto-merge that names no method", "gh pr merge 12 --auto"),
    ("a merge that deletes its head", "gh pr merge 12 --squash --delete-branch"),
    ("a close that deletes its head", "gh pr close 12 --delete-branch"),
    ("a shell trick as the number", "gh pr ready '12; rm -rf /'"),
    ("a missing number", "gh pr ready"),
    ("a flag without its value", "gh pr edit 12 --add-label"),
    ("a value for a flag that takes none", "gh pr ready 12 --undo=yes"),
    ("a new label", "gh label create hold --color '#d73a4a'"),
    ("a label edit", "gh label edit hold --name held"),
    ("a label delete", "gh label delete old-label --yes"),
    ("a field reading a runner file", "gh workflow run ci.yml -f token=@/proc/self/environ"),
    ("a typed field", "gh workflow run ci.yml -F count=3"),
    ("an api path in another repo", "gh api repos/someone/else/pulls"),
    ("an api delete of main", "gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/main"),
    ("an api delete of a release", "gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/release/1.0"),
    ("an api delete of main behind an empty part", "gh api -X DELETE repos/{owner}/{repo}/git/refs/heads//main"),
    ("an api delete of main behind a dot", "gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/./main"),
    ("an api delete of main with a slash after it", "gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/main/"),
    ("an api delete of a ruleset", "gh api -X DELETE repos/{owner}/{repo}/rulesets/42"),
    ("an api patch", "gh api -X PATCH repos/{owner}/{repo}/issues/1 -f body=Hi"),
    ("an api put without input", "gh api -X PUT repos/{owner}/{repo}/rulesets/42"),
    ("an api input outside the folder", "gh api -X PUT repos/{owner}/{repo}/rulesets/42 --input /etc/hosts"),
    ("graphql", "gh api graphql -f query={viewer{login}}"),
    (
        "an api field, which gh sends as a POST",
        "gh api repos/{owner}/{repo}/merges -f base=main -f head=fix/1-work",
    ),
    (
        "jq, which can read the token from the environment",
        "gh api repos/{owner}/{repo} --jq 'env.GH_TOKEN | @base64'",
    ),
    ("a header", "gh api repos/{owner}/{repo} -H 'Authorization: token other'"),
    ("an api path climbing out", "gh api repos/{owner}/{repo}/../../user"),
    ("bad quoting", "gh pr edit 12 --title 'open"),
)


def refused_command_cases() -> list[Case]:
    """Gh command lines the allowlist refuses."""
    cases = [(f"refused: {name}", command_errors(line), 1) for name, line in REFUSED_COMMANDS]
    cases.append(
        (
            "refused: an input file in a manual run",
            command_errors(
                "gh api -X POST repos/{owner}/{repo}/rulesets --input .github/text-to-publish/rule.json",
                allow_input=False,
            ),
            1,
        )
    )
    return cases


def label_cases() -> list[Case]:
    """An issue is opened only with labels the repository has."""

    def opened(labels: str) -> list[list[str]]:
        github = ListedLabels()
        try:
            post_issue(github, {"title": "Work", "labels": labels}, "Text")
        except PublishError:
            github.opened.append(["refused"])
        return github.opened

    def problem(labels: str, expected: list[list[str]]) -> list[str]:
        found = opened(labels)
        return [] if found == expected else [f"got {found}"]

    return [
        (
            "labels the repository has are set",
            problem("fix, needs review", [["POST", "/issues", "fix", "needs review"]]),
            0,
        ),
        ("a label the repository doesn't have opens no issue", problem("fix, fixx", [["refused"]]), 0),
        ("a name that is a path out of the labels is no label", problem("fix, ../issues", [["refused"]]), 0),
        ("two dots are no label", problem("fix, ..", [["refused"]]), 0),
        ("one dot is no label", problem("fix, .", [["refused"]]), 0),
    ]


def gh_message_cases() -> list[Case]:
    """How a gh message reads its commands."""

    def message_errors(text: str) -> list[str]:
        try:
            parse_message(".github/text-to-publish/commands.md", text)
        except PublishError as error:
            return [str(error)]
        return []

    kind, _, commands = parse_message(
        "commands.md", "kind: gh\n---\n# Clean up\n\ngh pr ready 12\ngh issue close 128\n"
    )
    return [
        (
            "a gh message reads its commands and skips notes",
            [] if kind == "gh" and commands == [["pr", "ready", "12"], ["issue", "close", "128"]] else [repr(commands)],
            0,
        ),
        ("a gh message with no command fails", message_errors("kind: gh\n---\n# nothing\n"), 1),
        (
            "a gh message with one bad line fails as a whole",
            message_errors("kind: gh\n---\ngh pr ready 12\ngh repo delete x --yes\n"),
            1,
        ),
        (
            "a gh api line with no method runs as GET",
            []
            if parse_command("commands.md", 1, "gh api repos/{owner}/{repo}/rulesets")[-2:] == ["--method", "GET"]
            else ["no method added"],
            0,
        ),
    ]


# A ruleset update that reads its rules from an input file, for input_file_cases.
RULESET_UPDATE = ["api", "-X", "PUT", "repos/{owner}/{repo}/rulesets/4", "--input", ".github/text-to-publish/rule.json"]


def input_file_cases() -> list[Case]:
    """Which input files the folder may hold, and which a gh message needs the commit to carry."""
    return [
        ("a json input file passes", text_errors([".github/text-to-publish/rule.json"]), 0),
        ("a plain input file passes", file_mode_errors([("100644", ".github/text-to-publish/rule.json")]), 0),
        ("a linked input file fails", file_mode_errors([("120000", ".github/text-to-publish/rule.json")]), 1),
        (
            "a file that is neither a message nor an input fails",
            text_errors([".github/text-to-publish/run.sh"]),
            1,
        ),
        (
            "an input file the commit doesn't carry fails",
            input_file_errors([RULESET_UPDATE], {".github/text-to-publish/commands.md"}),
            1,
        ),
        (
            "a flag value that reads --input is not an input file",
            input_file_errors([["pr", "edit", "12", "--title", "--input"]], set()),
            0,
        ),
        (
            "an input file the commit carries passes",
            input_file_errors(
                [["api", "-X", "PUT", "repos/{owner}/{repo}/rulesets/4", "--input=.github/text-to-publish/rule.json"]],
                {".github/text-to-publish/rule.json"},
            ),
            0,
        ),
    ]


def run_guard_cases() -> list[Case]:
    """Who may start a run, and which branch a run may not delete."""

    def deletes(line: str, branch: str) -> list[str]:
        commands = [parse_command("commands.md", 1, line)]
        return pushed_branch_errors([("commands.md", ("gh", {}, commands))], branch)

    return [
        ("Yousef's own run passes", identity_errors("JoeOCT91", "JoeOCT91", "JoeOCT91"), 0),
        ("a bot's push fails", identity_errors("dependabot[bot]", "JoeOCT91", "JoeOCT91"), 1),
        ("someone else's commit fails", identity_errors("JoeOCT91", "someone", "JoeOCT91"), 1),
        ("a commit with no account fails", identity_errors("JoeOCT91", None, None), 2),
        (
            "deleting the pushed branch fails",
            deletes("gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/publish/1-work", "publish/1-work"),
            1,
        ),
        (
            "deleting another branch passes",
            deletes("gh api -X DELETE repos/{owner}/{repo}/git/refs/heads/fix/1-old", "publish/1-work"),
            0,
        ),
        (
            "reading the pushed branch passes",
            deletes("gh api repos/{owner}/{repo}/git/refs/heads/publish/1-work", "publish/1-work"),
            0,
        ),
    ]


class LocalRemote:
    """Stands in for GitHub in the self-check: a local bare repository.

    git runs in a throwaway work repository, with the machine's own git hooks off, as ScratchWork
    has them.
    """

    def __init__(self, remote: str, work: str) -> None:
        self.remote = remote
        self.git_environment = {
            **os.environ,
            "GIT_DIR": str(Path(work) / ".git"),
            "GIT_WORK_TREE": work,
            "GIT_CONFIG_COUNT": "1",
            "GIT_CONFIG_KEY_0": "core.hooksPath",
            "GIT_CONFIG_VALUE_0": "/dev/null",
        }

    def push(self, lease: str, refspec: str) -> None:
        """Pushes a refspec with the lease given."""
        git("push", "--porcelain", lease, self.remote, refspec, environment=self.git_environment)

    def fetch(self, *refs: str) -> None:
        """Fetches refs from the bare repository."""
        git("fetch", "--quiet", "--no-tags", self.remote, *refs, environment=self.git_environment)

    def branch_commit(self, name: str) -> str | None:
        """The commit the branch points at, or None when there is no such branch."""
        found = git("ls-remote", self.remote, f"refs/heads/{name}").split()
        return found[0] if found else None


class ListedLabels:
    """Stands in for GitHub's issues in the self-check, with the labels `fix` and `needs review`."""

    def __init__(self) -> None:
        self.opened: list[list[str]] = []

    def request(self, method: str, path: str, payload: dict[str, Any] | None = None) -> dict[str, Any]:
        """Notes the labels of an issue it is asked to open or change."""
        self.opened.append([method, path, *(payload or {}).get("labels", [])])
        return {"number": 1, "html_url": "https://example.com/1"}

    def request_if_present(self, method: str, path: str) -> dict[str, str] | None:
        """What is at the path, or None. GitHub follows a `..` in it."""
        known = ("/labels/fix", "/labels/needs%20review", "/labels", "/issues", "/")
        return {"name": path} if method == "GET" and posixpath.normpath(path) in known else None


class QuietSummary:
    """A summary that writes nothing, for the self-check."""

    def write(self, text: str) -> None:
        """Drops the line."""


class ScratchWork:
    """A throwaway work repository for the self-check, with no signing and no hooks.

    The machine's own git settings stay out.
    """

    SETTINGS = (
        "user.name=Self check",
        "user.email=self-check@example.invalid",
        "commit.gpgsign=false",
        "core.hooksPath=/dev/null",
    )

    def __init__(self, work: str) -> None:
        self.work = work
        git("init", "-q", work)

    def run(self, *arguments: str) -> str:
        """Runs git in the work repository and returns what it printed."""
        options = [word for setting in self.SETTINGS for word in ("-c", setting)]
        return git("-C", self.work, *options, *arguments).strip()

    def commit(self, message: str) -> str:
        """Makes an empty commit; returns its SHA."""
        self.run("commit", "-q", "--allow-empty", "-m", message)
        return self.run("rev-parse", "HEAD")

    def text_commit_on(self, start: str) -> str:
        """Makes a text commit on `start`; returns its SHA."""
        self.run("checkout", "-q", "--detach", start)
        Path(self.work, TEXT_FOLDER).mkdir(parents=True, exist_ok=True)
        Path(self.work, TEXT_FOLDER, "1-issue.md").write_text(f"kind: issue\ntitle: {start}\n---\n", encoding="utf-8")
        self.run("add", TEXT_FOLDER)
        self.run("commit", "-q", "-m", "text")
        return self.run("rev-parse", "HEAD")


def pushed_branches(directory: str) -> tuple[LocalRemote, dict[str, str]]:
    """A bare remote with a work branch and three publish branches.

    The work branch holds the first one's work, the second one's work is nowhere else, and the third
    was pushed to after its text commit.
    """
    remote = str(Path(directory) / "remote.git")
    git("init", "-q", "--bare", remote)
    scratch = ScratchWork(str(Path(directory) / "work"))
    commits = {"held": scratch.commit("held work"), "lone": scratch.commit("lone work")}
    commits["on held"] = scratch.text_commit_on(commits["held"])
    commits["on lone"] = scratch.text_commit_on(commits["lone"])
    scratch.run(
        "push",
        "-q",
        remote,
        f"{commits['held']}:refs/heads/fix/3-work",
        f"{commits['on held']}:refs/heads/publish/1-held",
        f"{commits['on lone']}:refs/heads/publish/2-lone",
        f"{commits['on held']}:refs/heads/publish/4-moved",
    )
    scratch.run("push", "-q", "--force", remote, f"{commits['on lone']}:refs/heads/publish/4-moved")
    return LocalRemote(remote, scratch.work), commits


def last_push_cases() -> list[Case]:
    """The push that made a branch's tip: only a plain push by the same account, to that tip."""
    tip = "b" * 40

    def change(kind: str = "push", login: str = "JoeOCT91", after: str = tip) -> dict[str, Any]:
        return {"activity_type": kind, "actor": {"login": login}, "after": after}

    def problems(record: dict[str, Any] | None) -> list[str]:
        problem = last_push_problem(record, "JoeOCT91", tip)
        return [problem] if problem else []

    return [
        ("a plain push by the same account is taken", problems(change()), 0),
        ("a branch created by the same account is taken", problems(change(kind="branch_creation")), 0),
        ("a forced push is refused", problems(change(kind="force_push")), 1),
        ("another account's push is refused", problems(change(login="someone-else")), 1),
        ("a change that left the branch elsewhere is refused", problems(change(after="c" * 40)), 1),
        ("no change on record is refused", problems(None), 1),
    ]


def clear_cases() -> list[Case]:
    """Against a local repository: how the run clears each kind of branch.

    A publish branch whose work another branch holds is deleted, one whose work is nowhere else is
    moved back to the work, one pushed to since is left alone, and a branch that isn't a publish
    branch is never touched. A branch is read at its tip.
    """
    with tempfile.TemporaryDirectory() as directory:
        local, commits = pushed_branches(directory)

        def clear(branch: str, text_commit: str) -> list[str]:
            failure = clear_pushed_branch(local, branch, text_commit, QuietSummary())
            return [failure] if failure else []

        def tip_errors(branch: str, expected: str | None) -> list[str]:
            tip = branch_tip(local, branch)
            return [] if tip == expected else [f"the tip is {tip}"]

        cases = [
            ("a moved publish branch is read at its tip", tip_errors("publish/4-moved", commits["on lone"]), 0),
            ("a branch that is gone has no tip", tip_errors("publish/9-gone", None), 0),
            (
                "a publish branch whose work another branch holds is deleted",
                clear("publish/1-held", commits["on held"]),
                0,
            ),
            (
                "a publish branch whose work is nowhere else is moved back",
                clear("publish/2-lone", commits["on lone"]),
                0,
            ),
            ("a publish branch pushed to since is left alone", clear("publish/4-moved", commits["on held"]), 0),
            ("a branch that isn't a publish branch is never touched", clear("fix/3-work", commits["held"]), 1),
        ]
        heads = git("ls-remote", "--heads", local.remote).split()
        left = dict(zip(heads[1::2], heads[0::2], strict=True))
    expected = {
        "refs/heads/fix/3-work": commits["held"],
        "refs/heads/publish/2-lone": commits["lone"],
        "refs/heads/publish/4-moved": commits["on lone"],
    }
    return [*cases, ("each branch ends where it should", [] if left == expected else [f"left {left}"], 0)]


def checkout_cases() -> list[Case]:
    """Against a local repository: the run itself checks the commit out before it is published.

    The messages are published from the text commit's own files, and a checkout that fails, here
    over an untracked file the commit would overwrite, still clears the branch.
    """
    with tempfile.TemporaryDirectory() as directory:
        local, commits = pushed_branches(directory)
        scratch = ScratchWork(str(Path(directory) / "work"))
        text_commit = commits["on held"]
        seen: list[str] = []

        def publish_messages(commit: str) -> None:
            checked_out = scratch.run("rev-parse", "HEAD")
            seen.append(commit if checked_out == commit else f"{checked_out}, not {commit}")

        def run(branch: str) -> list[str]:
            try:
                status = publish_checked_out(local, branch, text_commit, QuietSummary(), publish_messages)
            except PublishError as error:
                return [str(error)]
            return [f"status {status}"] if status else []

        def gone_errors(branch: str) -> list[str]:
            return [] if local.branch_commit(branch) is None else [f"{branch} is still there"]

        def blocked(branch: str) -> list[str]:
            scratch.run("checkout", "-q", "--detach", commits["held"])
            Path(scratch.work, TEXT_FOLDER).mkdir(parents=True, exist_ok=True)
            Path(scratch.work, TEXT_FOLDER, "1-issue.md").write_text("in the way\n", encoding="utf-8")
            return run(branch)

        scratch.run("push", "-q", local.remote, f"{text_commit}:refs/heads/publish/5-again")
        return [
            ("a text commit is published and its branch cleared", run("publish/1-held"), 0),
            (
                "the messages are published from the text commit's own files",
                [] if seen == [text_commit] else [f"published from {seen}"],
                0,
            ),
            ("a checkout that fails stops the run with an error main reports", blocked("publish/5-again"), 1),
            ("nothing is published after a failed checkout", seen[1:], 0),
            ("a failed checkout still clears the branch", gone_errors("publish/5-again"), 0),
        ]


def reach_cases() -> list[Case]:
    """When a request that didn't get through is sent again."""

    def errors_of(*answers: BaseException | bytes) -> list[str]:
        """What went wrong with one API request, and the answers it left unread."""
        left = list(answers)

        def answer_next(_request: urllib.request.Request, **_options: object) -> io.BytesIO:
            answer = left.pop(0)
            if isinstance(answer, bytes):
                return io.BytesIO(answer)
            raise answer

        found = []
        with patch("urllib.request.urlopen", answer_next), patch("time.sleep"):
            try:
                GitHub("token", "owner/repo").request("POST", "/issues", {})
            except PublishError as error:
                found.append(str(error))
        return found + [f"{len(left)} answers left"] * bool(left)

    lookup = urllib.error.URLError(socket.gaierror(-3, "Temporary failure in name resolution"))
    refused = urllib.error.URLError(ConnectionRefusedError())
    dropped = urllib.error.URLError(ConnectionResetError())
    answered = urllib.error.HTTPError("https://api.github.com/", 502, "Bad gateway", EmailMessage(), io.BytesIO())
    return [
        ("a failed name lookup is tried again", errors_of(lookup, refused, b"{}"), 0),
        ("it is tried until the last wait", errors_of(*[lookup] * len(REACH_WAITS), b"{}"), 0),
        ("then the run fails", errors_of(*[lookup] * (len(REACH_WAITS) + 1)), 1),
        # The error, and the answer nobody asked for.
        ("a connection that broke isn't, as GitHub may have the write", errors_of(dropped, b"{}"), 2),
        ("nor is a refusal", errors_of(answered, b"{}"), 2),
    ]


def self_check_cases() -> list[Case]:
    """Each case is (name, errors found, errors expected): the table the self-check runs."""
    return (
        parse_cases()
        + head_rule_cases()
        + last_push_cases()
        + commit_cases()
        + head_cases()
        + allowed_command_cases()
        + refused_command_cases()
        + label_cases()
        + gh_message_cases()
        + input_file_cases()
        + run_guard_cases()
        + clear_cases()
        + checkout_cases()
        + reach_cases()
    )


def self_check() -> int:
    """Runs the script's own cases; returns the exit status."""
    failed = 0
    cases = self_check_cases()
    for name, errors, expected in cases:
        if len(errors) != expected:
            failed += 1
            print(f"self-check failed: {name}: expected {expected} errors, got {errors}", file=sys.stderr)
    if failed:
        return 1
    print(f"self-check: {len(cases)} cases pass")
    return 0


def main() -> int:
    """Publishes, or runs the self-check; returns the exit status."""
    if "--self-check" in sys.argv:
        return self_check()
    try:
        return run()
    except PublishError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
