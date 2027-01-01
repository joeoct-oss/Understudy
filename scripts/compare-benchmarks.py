#!/usr/bin/env python3
#
#  compare-benchmarks.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Says whether the working tree is faster or slower than another commit.

scripts/benchmark.sh hands `--compare <git ref>` to this script. It measures both sides with the
working tree's benchmarks, on one machine, taking turns, and prints one Markdown table. This is the
only way a number is called faster or slower.

- Each side is a folder named Understudy under .build/benchmark-compare: the commit, and a copy of
  the working tree. SwiftPM names a path dependency after its folder, so the name has to be that
  one. Both sides get the working tree's benchmarks, corpus and tools (SHARED below), and keep their
  own sources, manifest and Package.resolved. With `--most-more` both get the working tree's
  Package.resolved too.
- Each side runs scripts/benchmark.sh, one area at a time. A first run of an area builds it and
  isn't kept. When that run fails on the commit, because it lacks a feature the area measures, the
  area is left out and named; on the working tree it is an error.
- The corpus files that either side can't expand are left out of both and named: a macro that
  refuses a shape, or has no such form, would otherwise look fast.
- A round is one run of an area on each side, the side that goes first changing every round. Inside
  a round each benchmark keeps RUNS runs instead of the 10 of a plain run, since the rounds repeat
  it.
- A row moved when all of this holds:
  - its median changed by more than MOVED, or by more than the row changed against itself, where
    that is larger: the difference between one side's own odd and even rounds;
  - at least AGREEING of the rounds agree on the direction;
  - a second whole comparison of its area says the same. It runs only for the areas where the first
    one found such a row, since with some 60 rows a few pass the first two by chance.
- A count, such as instructions or lines written, doesn't vary, so it is taken once a side, and it
  moved when it changed by more than COUNT_MOVED.
- With `--most-more <percent>`, a count that grew by more than that ends the script with the status
  TOO_MUCH_MORE, after the table (scripts/check-macro-work.py). A time never does.

Usage: scripts/benchmark.sh --compare <git ref> [--all] [--only <area>]... [--rounds <n>]
           [--most-more <percent>]
       scripts/compare-benchmarks.py --self-check   runs its own cases and exits
"""

import argparse
import io
import os
import re
import shutil
import statistics
import subprocess
import sys
import tarfile
import time
from pathlib import Path
from typing import NamedTuple

ROOT = Path(__file__).resolve().parent.parent
FOLDER = ROOT / ".build" / "benchmark-compare"
# What both sides take from the working tree, so that both are measured the same way.
SHARED = (
    "Benchmarks",
    "Tools",
    "scripts/benchmark.sh",
    "scripts/compare-expansions.sh",
    "scripts/declared-macros.py",
)
# What neither side gets: mise's own settings, so that both build with the working tree's Swift.
LEFT_BEHIND = (".mise.toml", "mise.lock")
# The areas of scripts/benchmark.sh, each with whether it only counts. A slow one runs when it is
# named, or with --all.
AREAS = dict.fromkeys(
    (
        *("spies", "arguments", "written", "fakes", "feeds", "waiting", "clock", "sleepers", "traits"),
        *("requests", "bodies", "server-clock", "servers", "samples", "fixtures", "plugin", "macros"),
    ),
    False,
)
COUNTS = {"instructions": True, "code": True}
SLOW_AREAS = dict.fromkeys(
    ("build", "build-shapes", "build-fakes", "build-samples", "build-plugin", "build-pasted", "build-shapes-pasted"),
    False,
)
# The kept runs of one benchmark in a round, and the runs before them that warm it up.
RUNS = 3
WARM_UPS = 1
# How far a median has to move, and how many of the rounds have to agree.
MOVED = 0.05
COUNT_MOVED = 0.01
AGREEING = 0.8
# The status when a count grew by more than `--most-more` allows.
TOO_MUCH_MORE = 3
# A row of scripts/benchmark.sh's table.
ROW = re.compile(
    r"^\| (?P<area>[^|]+) \| (?P<measure>[^|]+) \| (?P<median>-?[\d.]+) \| [^|]+ \| (?P<unit>[^|]+) \|$",
    re.MULTILINE,
)


class Row(NamedTuple):
    """What a row of the table measures."""

    area: str
    measure: str
    unit: str


Round = dict[Row, float]


class Change(NamedTuple):
    """How one row changed between the two sides, over every round of a comparison."""

    before: float
    after: float
    # How far the median moved, as a share of what it was: -0.1 is 10% less.
    share: float
    # How many rounds moved the same way as the median, of all of them.
    agreeing: int
    rounds: int
    # The most a side's median changed against itself.
    noise: float

    def moved(self, *, is_count: bool) -> bool:
        """Whether this comparison alone calls the row faster or slower."""
        if is_count:
            return abs(self.share) > COUNT_MOVED
        return abs(self.share) > max(MOVED, self.noise) and self.agreeing >= AGREEING * self.rounds


class Side(NamedTuple):
    """One of the two versions compared."""

    name: str
    root: Path


class Entry(NamedTuple):
    """A file or a link of a side."""

    # A file's bytes, or the path a link points to.
    content: bytes
    # "file", "program" or "link".
    kind: str


def run(command: list[str], *, cwd: Path = ROOT, environment: dict[str, str] | None = None) -> str:
    """Runs `command` and returns what it prints, with its errors on standard error."""
    return subprocess.run(
        command, cwd=cwd, env=os.environ | (environment or {}), check=True, stdout=subprocess.PIPE, text=True
    ).stdout


def share_of_change(before: float, after: float) -> float:
    """Returns how far `after` is from `before`, as a share of `before`."""
    if before == after:
        return 0.0
    return (after - before) / abs(before) if before else float("inf")


def noise_of(values: list[float]) -> float:
    """Returns how far the median of the odd rounds is from that of the even ones."""
    if len(values) < 2:
        return 0.0
    return abs(share_of_change(statistics.median(values[::2]), statistics.median(values[1::2])))


def change_of(before: list[float], after: list[float]) -> Change:
    """Returns how a row changed, from its value on each side in every round."""
    old, new = statistics.median(before), statistics.median(after)
    share = share_of_change(old, new)
    agreeing = sum((second - first) * share > 0 for first, second in zip(before, after, strict=True))
    return Change(old, new, share, agreeing, len(before), max(noise_of(before), noise_of(after)))


def verdict(first: Change, second: Change | None, *, is_count: bool) -> str:
    """Returns what a row's comparisons say: "slower", "faster", "more", "less" or "no change"."""
    if not first.moved(is_count=is_count):
        return "no change"
    if is_count:
        return "more" if first.share > 0 else "less"
    if second is None or not second.moved(is_count=False) or (first.share > 0) != (second.share > 0):
        return "no change"
    return "slower" if first.share > 0 else "faster"


def copy_changed(entries: dict[str, Entry], folder: Path) -> None:
    """Makes `folder` hold exactly `entries`, but for its builds.

    A file that holds the same bytes isn't written again, so its date stays and the next build
    skips it.
    """
    for path in sorted(folder.rglob("*"), reverse=True):
        name = path.relative_to(folder).as_posix()
        if ".build" in path.relative_to(folder).parts or name in entries:
            continue
        if path.is_dir() and not path.is_symlink():
            if not any(path.iterdir()):
                path.rmdir()
        else:
            path.unlink()
    for name, entry in entries.items():
        path = folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if entry.kind == "link":
            path.unlink(missing_ok=True)
            path.symlink_to(entry.content.decode())
            continue
        if path.is_symlink() or not path.is_file() or path.read_bytes() != entry.content:
            path.unlink(missing_ok=True)
            path.write_bytes(entry.content)
        path.chmod(0o755 if entry.kind == "program" else 0o644)


def tree_of(commit: str) -> dict[str, Entry]:
    """Returns the files and links of `commit`."""
    archive = subprocess.run(["git", "archive", commit], cwd=ROOT, check=True, stdout=subprocess.PIPE).stdout
    entries: dict[str, Entry] = {}
    with tarfile.open(fileobj=io.BytesIO(archive)) as tar:
        for member in tar.getmembers():
            content = tar.extractfile(member) if member.isfile() else None
            if member.issym():
                entries[member.name] = Entry(member.linkname.encode(), "link")
            elif content is not None:
                entries[member.name] = Entry(content.read(), "program" if member.mode & 0o100 else "file")
    return entries


def working_tree() -> dict[str, Entry]:
    """Returns the files and links of the working tree that git tracks or would add."""
    entries: dict[str, Entry] = {}
    for name in run(["git", "ls-files", "-z", "--cached", "--others", "--exclude-standard"]).split("\0"):
        path = ROOT / name
        if name and path.is_symlink():
            entries[name] = Entry(str(path.readlink()).encode(), "link")
        elif name and path.is_file():
            entries[name] = Entry(path.read_bytes(), "program" if os.access(path, os.X_OK) else "file")
    return entries


def is_shared(name: str) -> bool:
    """Whether both sides take the file `name` from the working tree."""
    return any(name == shared or name.startswith(f"{shared}/") for shared in SHARED)


def refused_files(sides: list[Side]) -> dict[str, set[str]]:
    """Returns the corpus files each side can't expand, by path from its root, under its name."""
    refused_by: dict[str, set[str]] = {}
    for side in sides:
        refused = refused_by.setdefault(side.name, set())
        refused |= set(run(["scripts/compare-expansions.sh", "--refused"], cwd=side.root).split())
        refused |= set(
            run(
                [
                    "scripts/declared-macros.py",
                    "--unknown-to",
                    str(side.root / "Sources"),
                    "Benchmarks/Corpus",
                    str(ROOT / "Sources"),
                ],
                cwd=side.root,
            ).split()
        )
    return refused_by


def prepare(commit: str, *, is_gate: bool) -> tuple[list[Side], list[str]]:
    """Writes the two folders. Returns the two sides, and the corpus files both leave out.

    For a gate, both sides build with the working tree's Package.resolved, so a new swift-syntax
    can't move a count, and the working tree must expand every file of the corpus.
    """
    ours, theirs = working_tree(), tree_of(commit)
    shared = {name: entry for name, entry in ours.items() if is_shared(name)}
    if is_gate:
        shared["Package.resolved"] = ours["Package.resolved"]
    theirs = {name: entry for name, entry in theirs.items() if not is_shared(name)} | shared
    sides = [
        Side("the commit", FOLDER / "commit" / "Understudy"),
        Side("the working tree", FOLDER / "working-tree" / "Understudy"),
    ]
    for side, entries in zip(sides, (theirs, ours), strict=True):
        for name in LEFT_BEHIND:
            entries.pop(name, None)
        side.root.mkdir(parents=True, exist_ok=True)
        copy_changed(entries, side.root)
    refused_by = refused_files(sides)
    if is_gate and refused_by[sides[1].name]:
        sys.exit(f"error: the working tree can't expand {', '.join(sorted(refused_by[sides[1].name]))}")
    refused = sorted(set().union(*refused_by.values()))
    for side in sides:
        for name in refused:
            (side.root / name).unlink(missing_ok=True)
    return sides, refused


def measure(side: Side, area: str) -> Round:
    """Runs `area` once on `side`, and returns its rows."""
    packages = side.root / ".build" / "generated-packages"
    # A build is one kept build: the area's first run, which isn't kept, has already warmed it up.
    runs, warm_ups = (1, 0) if area in SLOW_AREAS else (RUNS, WARM_UPS)
    table = run(
        ["scripts/benchmark.sh", "--only", area],
        cwd=side.root,
        environment={
            "BENCHMARK_RUNS": str(runs),
            "BENCHMARK_WARM_UPS": str(warm_ups),
            "BENCHMARK_COMPARING": "1",
            "BENCHMARK_PACKAGES": str(packages),
        },
    )
    return {
        Row(match["area"], match["measure"], match["unit"]): float(match["median"]) for match in ROW.finditer(table)
    }


def compare(sides: list[Side], area: str, rounds: int) -> dict[Row, Change]:
    """Measures `area` on both sides, taking turns, and returns how each row both have changed."""
    measured: list[list[Round]] = [[], []]
    for number in range(rounds):
        order = (0, 1) if number % 2 == 0 else (1, 0)
        for index in order:
            measured[index].append(measure(sides[index], area))
        print(f"{area}: round {number + 1} of {rounds}", file=sys.stderr)
    before, after = measured
    # The rows of the working tree's own table, in its order.
    shared = [row for row in after[0] if all(row in rows for rows in before + after)]
    return {row: change_of([rows[row] for rows in before], [rows[row] for rows in after]) for row in shared}


def format_number(value: float) -> str:
    """Returns `value` with three significant figures or, from 100 up, as a whole number."""
    return f"{value:,.0f}" if abs(value) >= 100 else f"{value:.3g}"


def format_change(change: Change | None) -> str:
    """Returns how far a row moved and how many rounds agree, such as "-12.5% (10 of 10)"."""
    if change is None:
        return "not needed"
    agreement = f" ({change.agreeing} of {change.rounds})" if change.rounds > 1 else ""
    return f"{change.share:+.1%}{agreement}"


class Result(NamedTuple):
    """A row's comparisons and what they say."""

    row: Row
    first: Change
    second: Change | None
    verdict: str

    @property
    def line(self) -> str:
        """The row of the printed table."""
        verdict = self.verdict if self.verdict == "no change" else f"**{self.verdict}**"
        return (
            f"| {self.row.area} | {self.row.measure} | {format_number(self.first.before)} |"
            f" {format_number(self.first.after)} | {self.row.unit} | {format_change(self.first)} |"
            f" {format_change(self.second)} | {verdict} |"
        )


def compare_area(sides: list[Side], area: str, rounds: int, *, is_count: bool) -> list[Result]:
    """Compares `area`, a second time when a row seems to have moved, and returns its rows."""
    first = compare(sides, area, 1 if is_count else rounds)
    needs_second = not is_count and any(change.moved(is_count=False) for change in first.values())
    second = compare(sides, area, rounds) if needs_second else {}
    return [
        Result(row, change, second.get(row), verdict(change, second.get(row), is_count=is_count))
        for row, change in first.items()
    ]


def builds(sides: list[Side], area: str) -> bool:
    """Builds and runs `area` once on each side; returns whether the commit can."""
    measure(sides[1], area)
    try:
        measure(sides[0], area)
    except subprocess.CalledProcessError:
        return False
    return True


def grown(results: list[Result], limit: float) -> list[Result]:
    """Returns the counts that grew by more than `limit` percent."""
    counted = [result for result in results if result.verdict == "more"]
    return [result for result in counted if result.first.share > limit / 100]


def report(results: list[Result], left_out: list[str], minutes: dict[str, float], compared: str) -> None:
    """Prints what moved, then the whole table, then what was left out and how long it took."""
    print(f"The working tree beside {compared}, taking turns. {run(['scripts/benchmark.sh', '--machine']).strip()}")
    print()
    for word in ("slower", "faster", "more", "less"):
        moved = [result for result in results if result.verdict == word]
        if moved:
            names = "; ".join(f"{result.row.measure} ({result.first.share:+.1%})" for result in moved)
            print(f"**{word.capitalize()}:** {names}.\n")
    if all(result.verdict == "no change" for result in results):
        print("**No row moved.**\n")
    print("| Area | Measure | Before | Now | Unit | Change | Second comparison | Verdict |")
    print("| --- | --- | --- | --- | --- | --- | --- | --- |")
    for result in results:
        print(result.line)
    if left_out:
        print(f"\nLeft out, because the older side can't build or expand them: {', '.join(left_out)}.")
    print(f"\nMinutes: {', '.join(f'{area} {time_taken:.1f}' for area, time_taken in minutes.items())}.")


def check(condition: bool, name: str, failures: list[str]) -> None:
    """Adds `name` to `failures` unless `condition` holds."""
    if not condition:
        failures.append(name)


def self_check() -> None:
    """Runs the script's own cases, and exits with a failure when one doesn't hold."""
    failures: list[str] = []
    steady = [100.0, 101.0] * 5
    half = [value / 2 for value in steady]
    same = change_of(steady, steady)
    cut = change_of(steady, half)
    growth = change_of(half, steady)
    noisy = change_of([100.0, 140.0] * 5, [120.0, 160.0] * 5)
    split = change_of([100.0] * 10, [110.0] * 7 + [90.0] * 3)
    small = change_of([100.0] * 10, [104.0] * 10)
    check(verdict(same, None, is_count=False) == "no change", "the same numbers", failures)
    check(verdict(cut, cut, is_count=False) == "faster", "half the time, twice", failures)
    check(verdict(growth, growth, is_count=False) == "slower", "twice the time, twice", failures)
    check(verdict(cut, None, is_count=False) == "no change", "a change seen once", failures)
    check(verdict(cut, growth, is_count=False) == "no change", "two comparisons that disagree", failures)
    check(verdict(cut, same, is_count=False) == "no change", "a change the second time doesn't see", failures)
    check(verdict(noisy, noisy, is_count=False) == "no change", "a change smaller than the noise", failures)
    check(verdict(split, split, is_count=False) == "no change", "7 of 10 rounds agreeing", failures)
    check(verdict(small, small, is_count=False) == "no change", "a change of 4%", failures)
    count = change_of([1000.0], [1011.0])
    check(verdict(count, None, is_count=True) == "more", "a count 1.1% up", failures)
    check(verdict(change_of([1000.0], [990.0]), None, is_count=True) == "no change", "a count 1% down", failures)
    check(verdict(change_of([0.0], [3.0]), None, is_count=True) == "more", "a count up from none", failures)
    measured = Row("Macro work", "Expanding `Plain` of the corpus", "million instructions")
    more = [Result(measured, change, None, "more") for change in (count, change_of([1000.0], [1030.0]))]
    check(grown(more, 2) == more[1:], "a count 3% up and one 1.1% up, with 2% allowed", failures)
    check(grown([Result(measured, growth, growth, "slower")], 2) == [], "a time that doubled", failures)
    row = ROW.search("| Spies | A call on `Spy` | 766 | 593-976 | ns |")
    check(row is not None and row["median"] == "766" and row["unit"] == "ns", "a timed row", failures)
    row = ROW.search("| Generated code | Lines written | -3 | - | lines |")
    check(row is not None and row["median"] == "-3", "a counted row", failures)
    check(ROW.search("| --- | --- | --- | --- | --- |") is None, "the table's own rule", failures)
    if failures:
        sys.exit(f"error: these cases failed: {', '.join(failures)}")
    print("Every case passed.")


def main() -> None:
    """Compares the working tree with the commit named."""
    if sys.argv[1:] == ["--self-check"]:
        self_check()
        return
    is_count = AREAS | COUNTS | SLOW_AREAS
    parser = argparse.ArgumentParser(description="Compares the working tree's speed with a commit's.")
    parser.add_argument("ref")
    parser.add_argument("--only", action="append", choices=list(is_count), metavar="area")
    parser.add_argument("--all", action="store_true")
    parser.add_argument("--rounds", type=int, default=10, choices=range(2, 101), metavar="2..100")
    parser.add_argument("--most-more", type=float, metavar="percent")
    arguments = parser.parse_args()
    found = subprocess.run(
        ["git", "rev-parse", "--verify", "--quiet", "--end-of-options", f"{arguments.ref}^{{commit}}"],
        cwd=ROOT,
        check=False,
        stdout=subprocess.PIPE,
        text=True,
    )
    if found.returncode:
        sys.exit(f"error: '{arguments.ref}' is not a commit")
    commit = found.stdout.strip()
    areas = arguments.only or [*AREAS, *COUNTS, *(SLOW_AREAS if arguments.all else ())]
    is_gate = arguments.most_more is not None
    if "instructions" in areas and shutil.which("valgrind") is None:
        if is_gate:
            sys.exit("error: no valgrind here, so there is nothing to hold --most-more against")
        print("No valgrind here, so no instructions are counted.", file=sys.stderr)
        areas = [area for area in areas if area != "instructions"]
    sides, refused = prepare(commit, is_gate=is_gate)
    left_out = [f"`{Path(name).stem}` of the corpus" for name in refused]
    results: list[Result] = []
    minutes: dict[str, float] = {}
    for area in dict.fromkeys(areas):
        started = time.monotonic()
        if is_count[area] or builds(sides, area):
            results += compare_area(sides, area, arguments.rounds, is_count=is_count[area])
        else:
            left_out.append(f"the area {area}")
        minutes[area] = (time.monotonic() - started) / 60
    report(results, left_out, minutes, f"`{arguments.ref}` ({commit[:7]})")
    if is_gate and grown(results, arguments.most_more):
        sys.exit(TOO_MUCH_MORE)


if __name__ == "__main__":
    try:
        main()
    except subprocess.CalledProcessError as error:
        sys.exit(f"error: {' '.join(map(str, error.cmd))} failed")
