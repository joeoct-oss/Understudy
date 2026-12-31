#!/usr/bin/env python3
#
#  mutate.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Mutation testing of the Swift in Sources/.

It changes one thing at a time in Sources/, runs the tests that cover it, and records whether a test
noticed. A mutant that no test notices "survived": a break the tests would let through. Python 3.12,
nothing else.

Each mutant is one of these changes on one line of code (comments and string literals are left
alone): `==` and `!=` swapped, `<` and `<=` or `>` and `>=` swapped, `&&` and `||` swapped,
`true` and `false` swapped, `+ 1` and `- 1` swapped, a `!` removed, or a statement removed. The
package is built with the tests, and every test must pass before the first change; a mutant that
doesn't build counts as neither killed nor survived. The tests of the feature the file belongs to
run first; a mutant they miss runs against every test before it is recorded as survived, so a
survivor is one the whole suite misses. A test run longer than the time limit counts as killed,
since a test that hangs noticed the change. The limit is 3 times what the clean run of every test
took, and at least 60 seconds, so a hang costs minutes, not ten; `--timeout` sets it instead. A
build may take 600 seconds, as one whose time runs out is killed too.

Results go to mutants.tsv at the package's root, which git ignores, one line per mutant, as they
come; a run reads it first and skips every mutant already in it whose line is unchanged, so a long
run can stop and go on later. Only files under Sources/ are mutated, and only when git has every
change to them.

With `--changed-since <commit>`, only the mutants on lines changed since that commit are run: the
lines `git diff -U0` adds or rewrites, a moved file's unchanged lines left out. Pull requests use
it with their base commit, so they test what they changed, not every line of the files they
touched. A line that was only deleted leaves nothing behind to mutate.

With `--budget MINUTES`, no mutant starts once the run has taken that long, its clean build and test
run included. Each one left is recorded as "skipped", and a later run takes it up. The mutants then
run in turns, one from each file, so a run that is cut short has looked at every file.

With `--shard K/N`, only the K-th of N groups of the files is mutated. The groups hold about the
same number of mutants each, and are the same on every machine, so N jobs can run the N groups in
parallel and their mutants.tsv files together hold every mutant once.

scripts/equivalent-mutants.toml is the record of the mutants a person judged that no test can kill,
each with its reason. They still run. One that survives gets the result "recorded", so the lists of
survivors hold only what is new, and one that a test now kills gets "recorded, now killed", for a
person to look at. With `--check-record`, nothing runs: the record is compared with every mutant of
Sources/, and an entry that matches none, or more than it says, is an error.

Usage: scripts/mutate.py [--list] [--timeout <seconds>] [--changed-since <commit>]
                         [--budget <minutes>] [--shard <k>/<n>] [<file or folder under Sources/>...]
       scripts/mutate.py --check-record compares the record with the mutants and exits
       scripts/mutate.py --self-check   runs its own cases and exits
"""

import argparse
import codecs
import ctypes
import math
import os
import re
import shutil
import signal
import subprocess
import sys
import time
import tomllib
from collections.abc import Iterator
from dataclasses import dataclass
from pathlib import Path

PR_SET_CHILD_SUBREAPER = 36
ROOT = Path(__file__).resolve().parent.parent
RECORD = ROOT / "scripts" / "equivalent-mutants.toml"
BUILD = ["swift", "build", "--build-tests", "--quiet"]
BUILD_TIMEOUT = 600
TEST_TIMEOUT_FACTOR = 3
MINIMUM_TEST_TIMEOUT = 60
# A `git diff -U0` hunk header: each side's first line and how many lines it holds (1 if left out).
HUNK = re.compile(r"^@@ -(\d+)(?:,(\d+))? \+(\d+)(?:,(\d+))? @@")
# A commit name --changed-since takes: a hash, a branch or a tag, with ~, ^ or @{...} after it,
# and never one that starts with "-", which git would read as an option.
COMMIT_NAME = re.compile(r"[\w.][\w./~^@{}-]*")
# A full commit hash, as git prints it: SHA-1 or SHA-256.
COMMIT_HASH = re.compile(r"[0-9a-f]{40}|[0-9a-f]{64}")
STRING = re.compile(r'"(?:[^"\\]|\\.)*"')
INLINE_COMMENT = re.compile(r"/\*.*?\*/")
SWAPS = [
    (re.compile(r"(?<=\s)==(?=\s)"), "!="),
    (re.compile(r"(?<=\s)!=(?=\s)"), "=="),
    (re.compile(r"(?<=\s)<=(?=\s)"), "<"),
    (re.compile(r"(?<=\s)<(?=\s)"), "<="),
    (re.compile(r"(?<=\s)>=(?=\s)"), ">"),
    (re.compile(r"(?<=\s)>(?=\s)"), ">="),
    (re.compile(r"(?<=\s)&&(?=\s)"), "||"),
    (re.compile(r"(?<=\s)\|\|(?=\s)"), "&&"),
    (re.compile(r"\btrue\b"), "false"),
    (re.compile(r"\bfalse\b"), "true"),
    (re.compile(r"(?<=\s)\+ 1\b"), "- 1"),
    (re.compile(r"(?<=\s)- 1\b"), "+ 1"),
    (re.compile(r"(?<=[\s(])!(?=[\w(.$])"), ""),
]
# A line that is a whole statement on its own, which removing leaves the code still building often
# enough to be worth trying: a call, an assignment or a mutation, never a declaration or control.
STATEMENT = re.compile(r"^\s*(?:self\.)?[a-z_][\w.]*(?:\(|\s*[+-]?=\s)")
NOT_STATEMENT = re.compile(
    r"^\s*(let|var|return|guard|if|else|for|while|switch|case|default|func|init|throw|try|await|"
    r"defer|do|catch|break|continue|fallthrough|super\.init|self\.init)\b"
)
# Which tests each part of Sources/ answers to first, by path prefix: the most specific wins.
FEATURE_TESTS = [
    ("Sources/Understudy/Clock/", ["--filter", "TestClockTests"]),
    ("Sources/Understudy/", ["--filter", "UnderstudyTests", "--skip", "TestClockTests"]),
    ("Sources/UnderstudyMacros/", ["--filter", "UnderstudyMacrosTests"]),
    ("Sources/UnderstudySpyWriting/Scanning/", ["--filter", "UnderstudySpyWritingTests"]),
    ("Sources/UnderstudySpyWriting/", ["--filter", "UnderstudyMacrosTests"]),
    ("Sources/UnderstudySpiesTool/", ["--filter", "UnderstudySpyWritingTests"]),
    ("Sources/UnderstudyXcodeDiscovery/", ["--filter", "UnderstudyXcodeDiscoveryTests"]),
    ("Sources/UnderstudySamplesMacros/", ["--filter", "UnderstudySamplesMacrosTests"]),
    ("Sources/UnderstudySamples/", ["--filter", "UnderstudySamplesTests"]),
    ("Sources/UnderstudyHTTP/", ["--filter", "UnderstudyHTTPTests"]),
]


# The record's two kinds of entry, by table name, with the key that says why no test here sees it.
RECORD_KINDS = {"equivalent": "reason", "not-on-linux": "tested-by"}


@dataclass(frozen=True)
class RecordEntry:
    """One entry of the record: the mutants it names, whatever their line numbers."""

    # The files that hold the mutants, by their paths from the root.
    files: tuple[str, ...]
    # The mutated line's text, without its indentation.
    line: str
    # The change, as `--list` names it, without the column.
    change: str
    # The text of the lines right above that aren't blank, for a line the file holds twice. One
    # line is enough unless both have the same one above.
    after: str | None
    # Whether the entry stands for every such mutant of its files, not for one.
    every: bool

    def names(self, relative: str, lines: list[str], index: int, change: str) -> bool:
        """Whether the entry names the mutant that makes `change` to line `index` of `lines`."""
        return (
            relative in self.files
            and lines[index].strip() == self.line
            and change == self.change
            and (self.after is None or lines_above(lines, index, len(self.after.split("\n"))) == self.after)
        )

    def __str__(self) -> str:
        """The entry in words, for an error."""
        return f"{', '.join(self.files)}: `{self.line}`, {self.change}"


def lines_above(lines: list[str], index: int, count: int) -> str:
    """The text of the nearest `count` lines above line `index` that aren't blank, top one first."""
    above = [line.strip() for line in lines[:index] if line.strip()]
    return "\n".join(above[-count:])


def parse_record(text: str) -> list[RecordEntry]:
    """The entries of a record's text. An entry that isn't whole raises ValueError."""
    entries = []
    for kind, tables in tomllib.loads(text).items():
        if kind not in RECORD_KINDS:
            raise ValueError(f"[[{kind}]] is no kind of entry; the kinds are {', '.join(RECORD_KINDS)}")
        entries += [record_entry(kind, table) for table in tables]
    return entries


def record_entry(kind: str, table: dict[str, object]) -> RecordEntry:
    """One entry of the record, from its table. One that isn't whole raises ValueError."""
    why = RECORD_KINDS[kind]
    unknown = table.keys() - {"files", "line", "change", "after", "every", why}
    if unknown:
        raise ValueError(f"an entry of [[{kind}]] has no key {', '.join(sorted(unknown))}: {table}")
    files, line, change, after = (table.get(key) for key in ("files", "line", "change", "after"))
    every = table.get("every", False)
    reason = table.get(why)
    if not (
        isinstance(files, list)
        and files
        and isinstance(line, str)
        and isinstance(change, str)
        and (after is None or isinstance(after, str))
        and isinstance(every, bool)
        and isinstance(reason, str)
        and reason.strip()
    ):
        raise ValueError(f"an entry of [[{kind}]] needs a list of files, a line, a change and a {why}: {table}")
    return RecordEntry(tuple(str(file) for file in files), line, change, after, every)


def read_record() -> list[RecordEntry]:
    """The record's entries. A record that can't be read stops the run."""
    try:
        return parse_record(RECORD.read_text(encoding="utf-8"))
    except ValueError as error:
        sys.exit(f"error: {RECORD.relative_to(ROOT)}: {error}")


def judged(result: str, entry: RecordEntry | None) -> str:
    """The result of a mutant that `entry` names, when one does.

    A survivor is then "recorded". A killed one is named too, except under an entry for every such
    mutant, which says that no test sees them for sure, not that none ever does.
    """
    if entry is None:
        return result
    if result == "survived":
        return "recorded"
    return "recorded, now killed" if result == "killed" and not entry.every else result


def record_errors(entries: list[RecordEntry], files: dict[str, tuple[list[str], list[tuple[int, str]]]]) -> list[str]:
    """What is wrong with the record.

    `files` holds each file's lines and mutants, the mutants as (line index, change).
    """
    errors = []
    for entry in entries:
        for file in entry.files:
            lines, found = files.get(file, ([], []))
            count = sum(entry.names(file, lines, index, change) for index, change in found)
            if count == 0:
                errors.append(f"no mutant of {file} matches the entry for {entry}")
            elif count > 1 and not entry.every:
                errors.append(f"{count} mutants of {file} match the entry for {entry}; name one with `after`")
    for file, (lines, found) in files.items():
        for index, change in found:
            if sum(entry.names(file, lines, index, change) for entry in entries) > 1:
                errors.append(f"two entries match {file}:{index + 1}, {change}")
    return errors


def check_record() -> int:
    """Compares the record with every mutant of Sources/; returns the exit status."""
    files = {}
    for path in sources([]):
        found = [(index, change) for index, _, change, _ in mutants(path)]
        files[path.relative_to(ROOT).as_posix()] = (path.read_text(encoding="utf-8").split("\n"), found)
    entries = read_record()
    errors = record_errors(entries, files)
    for error in errors:
        print(f"error: {RECORD.relative_to(ROOT)}: {error}", file=sys.stderr)
    if not errors:
        print(f"mutate.py: every one of the {len(entries)} entries of the record matches.")
    return 1 if errors else 0


def code_lines(text: str) -> Iterator[tuple[int, str]]:
    """Every line outside comments and multi-line strings, as (index, line with strings blanked)."""
    in_block = in_multiline = False
    for index, line in enumerate(text.split("\n")):
        stripped = line.strip()
        if in_block:
            in_block = "*/" not in line
            continue
        if line.count('"""') % 2 == 1:
            in_multiline = not in_multiline
            continue
        if in_multiline or not stripped or stripped.startswith(("//", "#", "@")):
            continue
        if stripped.startswith("/*"):
            in_block = "*/" not in line
            continue
        code = STRING.sub(lambda match: '"' + " " * (len(match.group()) - 2) + '"', line)
        code = INLINE_COMMENT.sub(lambda match: " " * len(match.group()), code).split("//")[0]
        if "/*" in code:
            code, in_block = code[: code.index("/*")], True
        yield index, code


def balanced(code: str) -> bool:
    """Whether a line closes every bracket it opens, so removing it alone can still build."""
    return all(code.count(left) == code.count(right) for left, right in ("{}", "()", "[]"))


def mutants(path: Path) -> Iterator[tuple[int, int, str, str]]:
    """Every mutant of one file, as (line index, column, description, mutated line)."""
    lines = path.read_text(encoding="utf-8").split("\n")
    for index, code in code_lines("\n".join(lines)):
        original = lines[index]
        for pattern, replacement in SWAPS:
            for match in pattern.finditer(code):
                mutated = original[: match.start()] + replacement + original[match.end() :]
                yield index, match.start(), f"{match.group()} -> {replacement or 'nothing'}", mutated
        if STATEMENT.match(code) and not NOT_STATEMENT.match(code) and balanced(code):
            yield index, 0, "statement removed", ""


def run(arguments: list[str], timeout: float) -> str:
    """Whether the command passed, failed or ran out of time.

    A command that runs out of time, or is interrupted, is stopped with every process it started, so
    a mutant that hangs leaves nothing running: `swift test` starts its test runner in a process
    group of its own.
    """
    # The arguments are this script's own: swift test and its flags.
    process = subprocess.Popen(arguments, cwd=ROOT, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        returncode = process.wait(timeout=timeout)
    except subprocess.TimeoutExpired:
        stop_with_descendants(process)
        return "timeout"
    except KeyboardInterrupt:
        stop_with_descendants(process)
        raise
    reap_ended_orphans()
    return "pass" if returncode == 0 else "fail"


def adopt_orphans() -> None:
    """On Linux, makes this script the parent of every orphaned process below it.

    A process below it whose own parent exits becomes this script's child, so a cleanup still finds
    a runner whose parent ended first. macOS has no such setting: there a runner whose parent ended
    before the cleanup can be missed and has to be stopped by hand.
    """
    if sys.platform.startswith("linux"):
        libc = ctypes.CDLL(None, use_errno=True)
        libc.prctl(PR_SET_CHILD_SUBREAPER, 1, 0, 0, 0)


def stop_with_descendants(process: subprocess.Popen[bytes]) -> None:
    """Kills `process` and every process below this script, then waits for them to end.

    The script runs one command at a time, so every process below it belongs to the command, and on
    Linux that includes the ones whose parent already ended (`adopt_orphans`). The command is paused
    first, then the rest again and again until no new process appears, so nothing started meanwhile
    is missed. The command itself is killed even when the process list can't be read, and a second
    interrupt can't cut the kill short.
    """
    paused = [process.pid]
    signal_if_running(process.pid, signal.SIGSTOP)
    try:
        while True:
            found = [pid for pid in descendants(os.getpid()) if pid not in paused]
            if not found:
                break
            paused += found
            for pid in found:
                signal_if_running(pid, signal.SIGSTOP)
    finally:
        interrupt = signal.signal(signal.SIGINT, signal.SIG_IGN)
        try:
            for pid in paused:
                signal_if_running(pid, signal.SIGKILL)
            process.wait()
            for pid in paused[1:]:
                reap(pid)
        finally:
            signal.signal(signal.SIGINT, interrupt)


def descendants(root: int) -> list[int]:
    """Every process below `root`."""
    children = {}
    for pid, parent in processes():
        children.setdefault(parent, []).append(pid)
    tree, pending = [], list(children.get(root, []))
    while pending:
        pid = pending.pop()
        tree.append(pid)
        pending.extend(children.get(pid, []))
    return tree


def processes() -> list[tuple[int, int]]:
    """Every running process, as (pid, parent pid).

    On Linux the list is read from /proc, so the script needs nothing but Python there, and
    elsewhere from `ps`, which macOS has. The `ps` itself is left out.
    """
    if sys.platform.startswith("linux"):
        found = []
        for entry in Path("/proc").iterdir():
            stat = read_stat(entry) if entry.name.isdigit() else None
            if stat:
                # The name, in brackets, can hold spaces: the parent pid is 2 fields after it.
                found.append((int(entry.name), int(stat[stat.rindex(")") + 2 :].split()[1])))
        return found
    command = [shutil.which("ps") or "/bin/ps", "-A", "-o", "pid=,ppid="]
    with subprocess.Popen(command, stdout=subprocess.PIPE, text=True) as listing:
        output = listing.communicate()[0]
    if listing.returncode != 0:
        raise subprocess.CalledProcessError(listing.returncode, command)
    pairs = [tuple(int(field) for field in line.split()) for line in output.splitlines()]
    return [(pid, parent) for pid, parent in pairs if pid != listing.pid]


def read_stat(entry: Path) -> str | None:
    """A process's /proc stat line, or None when the process ended while the list was read.

    Any other read failure is raised.
    """
    try:
        return (entry / "stat").read_text(encoding="utf-8", errors="replace")
    except (FileNotFoundError, ProcessLookupError):
        return None


def reap(pid: int, wait: bool = True) -> bool:
    """Collects a process this script adopted once it has ended, so it doesn't stay a zombie.

    Waits for it to end, or only collects it if it already has when `wait` is false. Returns whether
    it was collected; a process that isn't this script's child is not.
    """
    try:
        collected, _ = os.waitpid(pid, 0 if wait else os.WNOHANG)
    except ChildProcessError:
        return False
    return collected == pid


def reap_ended_orphans() -> None:
    """Collects every adopted process that has already ended, after a command ended normally.

    It waits on each one by pid, never on any child, which could take the next command's status.
    """
    for pid in descendants(os.getpid()):
        reap(pid, wait=False)


def signal_if_running(pid: int, number: signal.Signals) -> bool:
    """Sends `number` to `pid`.

    A process that has already ended needs nothing, so that case is not an error.
    """
    try:
        os.kill(pid, number)
    except ProcessLookupError:
        return False
    return True


def outcome(relative: str, timeout: float) -> str:
    """What the tests made of the mutant now on disk: killed, survived or not built.

    `timeout` is the limit for each test run.
    """
    built = run(BUILD, BUILD_TIMEOUT)
    if built != "pass":
        return "killed" if built == "timeout" else "not built"
    feature = next((tests for prefix, tests in FEATURE_TESTS if relative.startswith(prefix)), None)
    if feature is None:
        sys.exit(f"error: FEATURE_TESTS names no tests for {relative}; add its folder there")
    if run(["swift", "test", "--skip-build", *feature], timeout) != "pass":
        return "killed"
    return "killed" if run(["swift", "test", "--skip-build"], timeout) != "pass" else "survived"


def sources(paths: list[str]) -> list[Path]:
    """Every Swift file to mutate under the paths given, or under Sources/.

    Compiler plugin entries are left out, and so are the code files of a DocC catalog (*.docc),
    which SwiftPM doesn't build, and the entry point of the understudy-spies executable, which only
    hands its arguments to UnderstudySpiesTool and has no test target to answer to. A path outside
    Sources/ stops the run, so the script never writes anywhere else.
    """
    allowed = (ROOT / "Sources").resolve()
    roots = [(ROOT / path).resolve() for path in paths] or [allowed]
    for root in roots:
        if root != allowed and allowed not in root.parents:
            sys.exit(f"error: {root} is not under Sources/")
    files = [file for root in roots for file in ([root] if root.is_file() else sorted(root.rglob("*.swift")))]
    resolved = [file.resolve() for file in files]
    for file in resolved:
        if allowed not in file.parents:
            sys.exit(f"error: {file} is not under Sources/")
    return [
        file
        for file in resolved
        if file.name != "Plugin.swift"
        and "understudy-spies" not in file.relative_to(allowed).parts
        and not any(part.endswith(".docc") for part in file.parts)
    ]


def shard(files: list[Path], part: str) -> list[Path]:
    """The files of one group, "k/n" counting from 1.

    The files go, largest first, to whichever group has the fewest mutants so far, so the groups
    take about the same time. Ties go to the lowest group and files are taken in path order, so
    every machine makes the same groups.
    """
    match = re.fullmatch(r"([1-9]\d*)/([1-9]\d*)", part)
    if not match or int(match.group(1)) > int(match.group(2)):
        sys.exit(f"error: --shard takes k/n with 1 <= k <= n, not {part}")
    index, count = int(match.group(1)) - 1, int(match.group(2))
    sizes = {file: sum(1 for _ in mutants(file)) for file in files}
    groups = [[] for _ in range(count)]
    totals = [0] * count
    for file in sorted(set(files), key=lambda file: (-sizes[file], file.as_posix())):
        smallest = totals.index(min(totals))
        groups[smallest].append(file)
        totals[smallest] += sizes[file]
    return sorted(groups[index])


def selected(paths: list[str], part: str | None) -> list[Path]:
    """The files to mutate: every one under `paths`, or one group of them when `part` is set."""
    files = sources(paths)
    return files if part is None else shard(files, part)


def git_program() -> str:
    """Git by its full path where the PATH finds it.

    No file in the working folder can then stand in.
    """
    return shutil.which("git") or "git"


def changed_lines(commit: str) -> dict[str, set[int]]:
    """The lines of Sources/ changed since `commit`, as {path from the root: line numbers}."""
    base = commit_hash(commit)
    # No context and no joined hunks, so every line a hunk holds is one that changed.
    command = [
        git_program(),
        "-c",
        "core.quotePath=false",
        "diff",
        "-U0",
        "--inter-hunk-context=0",
        "--find-renames",
        "--no-color",
        "--no-ext-diff",
        "--src-prefix=a/",
        "--dst-prefix=b/",
        "--end-of-options",
        base,
        "HEAD",
        "--",
        "Sources",
    ]
    diff = subprocess.run(command, cwd=ROOT, capture_output=True, text=True, check=False)
    if diff.returncode != 0:
        sys.exit(f"error: can't read the changes since {commit}:\n{diff.stderr}")
    return parse_changed_lines(diff.stdout)


def commit_hash(commit: str) -> str:
    """The full hash of a commit name, such as a hash or origin/main.

    git reads the name on its standard input, never as an argument, so no name can pass for an
    option, and only the hash it answers, rebuilt from its digits, reaches the diff. A name that
    isn't a commit stops the run.
    """
    if not COMMIT_NAME.fullmatch(commit):
        sys.exit(f"error: --changed-since takes a commit name, not {commit!r}")
    # Fixed arguments only: the name travels on standard input, which git reads as data.
    lookup = subprocess.run(
        [git_program(), "cat-file", "--batch-check=%(objectname)"],
        cwd=ROOT,
        input=f"{commit}^{{commit}}\n",
        capture_output=True,
        text=True,
        check=False,
    )
    answer = lookup.stdout.strip()
    if lookup.returncode != 0 or not COMMIT_HASH.fullmatch(answer):
        sys.exit(f"error: --changed-since takes a commit, and {commit!r} is none")
    return format(int(answer, 16), f"0{len(answer)}x")


def parse_changed_lines(diff: str) -> dict[str, set[int]]:
    """The lines that a `git diff -U0` adds or rewrites, by file, numbered as in the new file.

    A deleted file has none. Inside a hunk every line is content, even one that looks like a file
    header, since the hunk's header says how many lines it holds.
    """
    changed, current, remaining = {}, None, 0
    for line in diff.splitlines():
        if remaining > 0:
            remaining -= 1 if line.startswith(("+", "-")) else 0
        elif line.startswith("+++ "):
            current = diff_target(line[len("+++ ") :])
        elif current is not None and (hunk := HUNK.match(line)):
            first, new_count = int(hunk.group(3)), int(hunk.group(4) or "1")
            remaining = int(hunk.group(2) or "1") + new_count
            changed.setdefault(current, set()).update(range(first, first + new_count))
    return changed


def diff_target(header: str) -> str | None:
    """The new file's path from a diff's "+++" header, or None for a deleted file (/dev/null).

    git ends the header with a tab when the path holds a space, and quotes a path that holds a
    quote, a backslash or a control character, with C escapes inside.
    """
    header = header.removesuffix("\t")
    if header.startswith('"') and header.endswith('"'):
        header = codecs.escape_decode(header[1:-1].encode("utf-8"))[0].decode("utf-8")
    return header[len("b/") :] if header.startswith("b/") else None


def test_timeout(clean_seconds: float) -> int:
    """The limit for each test run of a mutant, from how long the clean run of every test took."""
    return max(MINIMUM_TEST_TIMEOUT, math.ceil(TEST_TIMEOUT_FACTOR * clean_seconds))


def planned(options: argparse.Namespace) -> list[tuple[Path, str, int, int, str, str]]:
    """Every mutant to run, in the selected files.

    Each is (path, its path from the root, line index, column, change, mutated line). With
    `--changed-since`, only changed lines are mutated.
    """
    lines = changed_lines(options.changed_since) if options.changed_since else None
    plan = []
    for path in selected(options.paths, options.shard):
        relative = path.relative_to(ROOT).as_posix()
        wanted = None if lines is None else lines.get(relative, set())
        plan += [(path, relative, *mutant) for mutant in mutants(path) if wanted is None or mutant[0] + 1 in wanted]
    return plan


def in_turns(plan: list[tuple[Path, str, int, int, str, str]]) -> list[tuple[Path, str, int, int, str, str]]:
    """The same mutants with the first of each file first, then the second of each, and so on."""
    seen: dict[str, int] = {}
    turns = []
    for mutant in plan:
        relative = mutant[1]
        seen[relative] = seen.get(relative, 0) + 1
        turns.append((seen[relative], mutant))
    return [mutant for _, mutant in sorted(turns, key=lambda turn: turn[0])]


def print_mutants(plan: list[tuple[Path, str, int, int, str, str]]) -> None:
    """Prints each mutant's file, line and change."""
    for _, relative, index, column, change, _ in plan:
        print("\t".join([relative, str(index + 1), f"{column}:{change}"]))


def clean_run(timeout: int | None) -> int:
    """Builds the package, runs every test as it is, and returns each mutant's test time limit.

    The limit is `timeout` when it is set, else 3 times what the tests took. A test that already
    fails would count every mutant as killed, so a failure stops the run.
    """
    built = run(BUILD, BUILD_TIMEOUT) == "pass"
    started = time.monotonic()
    if not built or run(["swift", "test", "--skip-build"], timeout or BUILD_TIMEOUT) != "pass":
        sys.exit("error: the package doesn't build or a test fails before any change; fix that first")
    limit = timeout or test_timeout(time.monotonic() - started)
    print(f"Each test run of a mutant may take {limit} s.", flush=True)
    return limit


SELF_CHECK_DIFF = """\
diff --git a/Sources/Understudy/Spy.swift b/Sources/Understudy/Spy.swift
--- a/Sources/Understudy/Spy.swift
+++ b/Sources/Understudy/Spy.swift
@@ -3 +3 @@ struct Spy {
-    let count = 1
+    let count = 2
@@ -10,0 +11,2 @@ struct Spy {
+++ a line whose text starts like a file header
+--- and one like the old side's header
@@ -20,2 +22,0 @@ struct Spy {
-    removed()
-    removed()
diff --git a/Sources/Understudy/Gone.swift b/Sources/Understudy/Gone.swift
--- a/Sources/Understudy/Gone.swift
+++ /dev/null
@@ -1,2 +0,0 @@
-struct Gone {}
-
diff --git a/Sources/Understudy/Old.swift b/Sources/Understudy/Moved.swift
similarity index 90%
rename from Sources/Understudy/Old.swift
rename to Sources/Understudy/Moved.swift
--- a/Sources/Understudy/Old.swift
+++ b/Sources/Understudy/Moved.swift
@@ -7,2 +7,3 @@ struct Moved {
-    first()
-    second()
+    first()
+    second()
+    third()
diff --git a/Sources/Understudy/Spy Copy.swift b/Sources/Understudy/Spy Copy.swift
--- a/Sources/Understudy/Spy Copy.swift\t
+++ b/Sources/Understudy/Spy Copy.swift\t
@@ -4 +4 @@
-    old()
+    new()
diff --git "a/Sources/Understudy/Quote\\"d.swift" "b/Sources/Understudy/Quote\\"d.swift"
--- "a/Sources/Understudy/Quote\\"d.swift"
+++ "b/Sources/Understudy/Quote\\"d.swift"
@@ -5 +5 @@
-    old()
+    new()
"""
SELF_CHECK_LINES = {
    "Sources/Understudy/Spy.swift": {3, 11, 12},
    "Sources/Understudy/Moved.swift": {7, 8, 9},
    "Sources/Understudy/Spy Copy.swift": {4},
    'Sources/Understudy/Quote"d.swift': {5},
}
SELF_CHECK_COMMIT_NAMES = [
    ("0123abc", True),
    ("origin/main", True),
    ("ci/117-mutate-changed-lines~2", True),
    ("HEAD@{1}", True),
    ("--output=/tmp/file", False),
    ("-p", False),
    ("main..HEAD x", False),
]
SELF_CHECK_TURNS = [("A", 1), ("A", 2), ("A", 3), ("B", 7), ("C", 4), ("C", 5)]
SELF_CHECK_TURNS_TAKEN = [("A", 1), ("B", 7), ("C", 4), ("A", 2), ("C", 5), ("A", 3)]
# The first row is the skipped one that goes; the others are another line, mutant or result.
SELF_CHECK_ROWS = [
    ["A", "1", "3:+", "skipped", "a + 1"],
    ["A", "1", "3:+", "skipped", "b + 1"],
    ["A", "2", "3:+", "skipped", "a + 1"],
    ["A", "1", "3:+", "survived", "a + 1"],
]
SELF_CHECK_RECORD = """\
[[equivalent]]
files = ["Spy.swift"]
line = "lock.unlock()"
change = "statement removed"
after = "waiting = nil"
reason = "Nothing takes the lock again."

[[equivalent]]
files = ["Spy.swift", "Clock.swift"]
line = "lock.lock()"
change = "statement removed"
every = true
reason = "Only the thread sanitizer sees a race."

[[not-on-linux]]
files = ["Clock.swift"]
line = "return false"
change = "false -> true"
tested-by = "The clock's test on macOS."
"""
SELF_CHECK_SOURCES = {
    "Spy.swift": [
        "    lock.lock()",
        "    waiting = nil",
        "",
        "    lock.unlock()",
        "    lock.lock()",
        "    count += 1",
        "    lock.unlock()",
    ],
    "Clock.swift": ["lock.lock()", "return false", "waiting = nil", "lock.unlock()"],
}
SELF_CHECK_MUTANTS = {
    "Spy.swift": [(index, "statement removed") for index in (0, 1, 3, 4, 5, 6)],
    "Clock.swift": [(0, "statement removed"), (1, "false -> true"), (2, "statement removed"), (3, "statement removed")],
}
# The mutants the record names, by file and line index, with the result of a survivor and of a
# killed one.
SELF_CHECK_RECORDED = {
    ("Spy.swift", 0): ("recorded", "killed"),
    ("Spy.swift", 3): ("recorded", "recorded, now killed"),
    ("Spy.swift", 4): ("recorded", "killed"),
    ("Clock.swift", 0): ("recorded", "killed"),
    ("Clock.swift", 1): ("recorded", "recorded, now killed"),
}
# A result an earlier run kept, whether an entry names its mutant now, and the result it then gets.
SELF_CHECK_JUDGED_AGAIN = [
    ("survived", True, "recorded"),
    ("recorded", True, "recorded"),
    ("recorded", False, "survived"),
    ("killed", True, "recorded, now killed"),
    ("recorded, now killed", False, "killed"),
    ("skipped", True, "skipped"),
]
# An edit to the record's text, and what the check of it then says; none when it stays right.
SELF_CHECK_RECORD_EDITS = [
    ("", "", None),
    ('after = "waiting = nil"\n', "", "2 mutants of Spy.swift match"),
    ('after = "waiting = nil"', 'after = "waiting = 1"', "no mutant of Spy.swift matches"),
    ('line = "return false"', 'line = "return true"', "no mutant of Clock.swift matches"),
    ('"Clock.swift"]\nline = "lock', '"Gone.swift"]\nline = "lock', "no mutant of Gone.swift matches"),
    ('after = "waiting = nil"', 'after = "lock.lock()\\nwaiting = nil"', None),
    ('after = "waiting = nil"', 'after = "count += 1\\nwaiting = nil"', "no mutant of Spy.swift matches"),
    ('after = "waiting = nil"', "every = true", None),
    ('line = "lock.unlock()"', 'line = "lock.lock()"', "no mutant of Spy.swift matches"),
    (
        'line = "lock.unlock()"\nchange = "statement removed"\nafter = "waiting = nil"',
        'line = "lock.lock()"\nchange = "statement removed"\nafter = "count += 1"\nevery = true',
        "no mutant of Spy.swift matches",
    ),
    (
        'line = "lock.unlock()"\nchange = "statement removed"\nafter = "waiting = nil"',
        'line = "lock.lock()"\nchange = "statement removed"\nafter = "lock.unlock()"',
        "two entries match Spy.swift:5",
    ),
    ('reason = "Nothing takes the lock again."', 'reason = " "', "needs a list of files"),
    ("tested-by", "reason", "has no key reason"),
    ("[[not-on-linux]]", "[[not-on-mac]]", "is no kind of entry"),
]
SELF_CHECK_TIMEOUTS = [(0.5, 60), (19.9, 60), (20.1, 61), (45, 135)]


def self_check() -> int:
    """Runs the script's own cases for reading a diff, the time limit and a budgeted run's order."""
    failures = []
    found = parse_changed_lines(SELF_CHECK_DIFF)
    if found != SELF_CHECK_LINES:
        failures.append(f"changed lines: got {found}, want {SELF_CHECK_LINES}")
    for name, want in SELF_CHECK_COMMIT_NAMES:
        if bool(COMMIT_NAME.fullmatch(name)) != want:
            failures.append(f"commit name {name!r}: want {'taken' if want else 'refused'}")
    for clean_seconds, want in SELF_CHECK_TIMEOUTS:
        if test_timeout(clean_seconds) != want:
            got = test_timeout(clean_seconds)
            failures.append(f"time limit after a {clean_seconds} s clean run: got {got}, want {want}")
    taken = [mutant[1:3] for mutant in in_turns([(ROOT, name, line, 0, "", "") for name, line in SELF_CHECK_TURNS])]
    if taken != SELF_CHECK_TURNS_TAKEN:
        failures.append(f"mutants in turns: got {taken}, want {SELF_CHECK_TURNS_TAKEN}")
    rows = without_skipped(SELF_CHECK_ROWS, ("A", "1", "3:+"), "a + 1")
    if rows != SELF_CHECK_ROWS[1:]:
        failures.append(f"rows without the skipped one: got {rows}, want {SELF_CHECK_ROWS[1:]}")
    failures += self_check_record()
    for failure in failures:
        print(f"error: {failure}", file=sys.stderr)
    if failures:
        print(f"mutate.py: {len(failures)} case(s) failed.", file=sys.stderr)
    else:
        print("mutate.py: every case passed.")
    return 1 if failures else 0


def self_check_record() -> list[str]:
    """Runs the cases for the record: which mutants its entries name, and what its check refuses."""
    failures = []
    entries = parse_record(SELF_CHECK_RECORD)
    for file, found in SELF_CHECK_MUTANTS.items():
        for index, change in found:
            entry = naming_entry(entries, file, SELF_CHECK_SOURCES[file], index, change)
            got = (judged("survived", entry), judged("killed", entry))
            want = SELF_CHECK_RECORDED.get((file, index), ("survived", "killed"))
            if got != want:
                failures.append(f"recorded mutant {file}:{index + 1}: got {got}, want {want}")
    for before, recorded, after in SELF_CHECK_JUDGED_AGAIN:
        other = ["A", "2", "3:+", before, "a + 1"]
        got = judged_again(
            [["A", "1", "3:+", before, "a + 1"], other], ("A", "1", "3:+"), "a + 1", entries[0] if recorded else None
        )
        if got != [["A", "1", "3:+", after, "a + 1"], other]:
            failures.append(f"kept result {before!r}, recorded {recorded}: got {got}, want {after!r}")
    files = {file: (SELF_CHECK_SOURCES[file], found) for file, found in SELF_CHECK_MUTANTS.items()}
    for before, after, want in SELF_CHECK_RECORD_EDITS:
        try:
            errors = record_errors(parse_record(SELF_CHECK_RECORD.replace(before, after, 1)), files)
        except ValueError as error:
            errors = [str(error)]
        if errors if want is None else not any(want in error for error in errors):
            failures.append(f"record with {before!r} as {after!r}: got {errors}, want {want}")
    return failures


def naming_entry(
    entries: list[RecordEntry], relative: str, lines: list[str], index: int, change: str
) -> RecordEntry | None:
    """The entry that names this mutant, if one does."""
    return next((entry for entry in entries if entry.names(relative, lines, index, change)), None)


def judged_again(rows: list[list[str]], key: tuple[str, ...], line: str, entry: RecordEntry | None) -> list[list[str]]:
    """The rows with this mutant's result, on this line of code, judged by `entry` as it is now."""
    without_record = {"recorded": "survived", "recorded, now killed": "killed"}
    return [
        [*key, judged(without_record.get(row[3], row[3]), entry), line] if (*row[:3], *row[4:]) == (*key, line) else row
        for row in rows
    ]


def without_skipped(rows: list[list[str]], key: tuple[str, ...], line: str) -> list[list[str]]:
    """The rows less each one that says this mutant, on this line of code, was skipped."""
    return [row for row in rows if len(row) != 5 or row[3] != "skipped" or (*row[:3], row[4]) != (*key, line)]


def save_rows(out: Path, rows: list[list[str]]) -> None:
    """Writes every row to the results file in one step, so a run stopped here loses none."""
    fresh = out.with_name(f"{out.name}.new")
    fresh.write_text("".join("\t".join(row) + "\n" for row in rows), encoding="utf-8")
    fresh.replace(out)


def saved_again(out: Path, before: list[list[str]], after: list[list[str]]) -> list[list[str]]:
    """The rows `after`, saved only when they differ from the ones `before`, which `out` holds."""
    if after != before:
        save_rows(out, after)
    return after


def options_parsed() -> argparse.Namespace:
    """The command line's options."""
    parser = argparse.ArgumentParser(description="Mutation testing for Understudy.")
    parser.add_argument("paths", nargs="*", help="files or folders under the package, Sources/ by default")
    parser.add_argument("--list", action="store_true", help="list the mutants without running them")
    parser.add_argument(
        "--timeout", type=int, help="seconds each test run may take, 3 times the clean run's by default"
    )
    parser.add_argument("--changed-since", metavar="COMMIT", help="mutate only lines changed since COMMIT")
    parser.add_argument(
        "--budget", type=int, metavar="MINUTES", help="start no mutant once the run has taken this long"
    )
    parser.add_argument("--shard", metavar="K/N", help="mutate only the K-th of N groups of about equal size")
    parser.add_argument(
        "--check-record", action="store_true", help="compare the record with the mutants of Sources/ and exit"
    )
    parser.add_argument("--self-check", action="store_true", help="run the script's own cases and exit")
    return parser.parse_args()


def main() -> int:
    """Runs the mutants the options ask for, or lists them; returns the exit status."""
    started = time.monotonic()
    options = options_parsed()
    if options.self_check:
        return self_check()
    if options.check_record:
        return check_record()
    adopt_orphans()
    out = ROOT / "mutants.tsv"
    # A file changed before the run would be taken as the original, and an earlier run stopped
    # abruptly may have left a mutant behind: start only from what git has.
    status = [git_program(), "status", "--porcelain", "--ignored", "--untracked-files=all", "--", "Sources"]
    changed = subprocess.run(status, cwd=ROOT, capture_output=True, text=True, check=True).stdout
    if changed and not options.list:
        sys.exit(f"error: Sources/ has changes git doesn't have; commit or restore them first:\n{changed}")
    plan = planned(options)
    if options.budget is not None:
        plan = in_turns(plan)
    if options.list:
        print_mutants(plan)
        return 0
    if not plan:
        print("No mutant to run: the selected lines hold nothing to change.")
        return 0
    entries = read_record()
    timeout = clean_run(options.timeout)
    # Each result keeps the line it mutated, so a result whose line has changed since is run again,
    # and so is a mutant an earlier run had no time for. A kept result is judged by the record as it
    # is now, which may have gained or lost an entry since.
    rows = [line.split("\t", 4) for line in out.read_text(encoding="utf-8").splitlines()] if out.exists() else []
    done = {(*row[:3], row[4]) for row in rows if len(row) == 5 and row[3] != "skipped"}
    originals = {}
    for path, relative, index, column, change, mutated in plan:
        original = originals.setdefault(path, path.read_text(encoding="utf-8"))
        lines = original.split("\n")
        key = (relative, str(index + 1), f"{column}:{change}")
        entry = naming_entry(entries, relative, lines, index, change)
        if (*key, lines[index].strip()) in done:
            rows = saved_again(out, rows, judged_again(rows, key, lines[index].strip(), entry))
            continue
        if options.budget is not None and time.monotonic() - started >= options.budget * 60:
            result = "skipped"
        else:
            try:
                path.write_text("\n".join([*lines[:index], mutated, *lines[index + 1 :]]), encoding="utf-8")
                result = judged(outcome(relative, timeout), entry)
            finally:
                path.write_text(original, encoding="utf-8")
        # A mutant an earlier run skipped keeps one row: its new result takes the old one's place.
        rows = [*without_skipped(rows, key, lines[index].strip()), [*key, result, lines[index].strip()]]
        save_rows(out, rows)
        print("\t".join([*key, result]), flush=True)
    return 0


if __name__ == "__main__":
    sys.exit(main())
