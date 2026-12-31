#!/usr/bin/env python3
#
#  profile-written-code.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Shows where the compiler spends its time on the code the macros write.

Builds the 100 doubles of scripts/benchmark.sh's build area, or of its build-shapes area, with the
written code pasted in place of the macros, so the macros' own work isn't in it. Prints two tables,
from the compiler's own statistics:

- its phases, summed over its processes, where one phase can be part of another;
- the time it takes to check the bodies of each kind of member, by where the member is: the spy, the
  extension a child protocol's spy answers through, or the box of static spies.

A review aid to run by hand when a change to the written code is weighed, not a benchmark: one build
isn't compared with another. scripts/benchmark.sh --compare does that.

Usage: scripts/profile-written-code.py [doubles|shapes]
"""

import json
import re
import shutil
import subprocess
import sys
import tempfile
from collections import Counter
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
TARGETS = {"doubles": "ManyDoubles", "shapes": "ManyShapes"}
# A phase below this many seconds is left out.
SMALLEST_PHASE = 0.05
# A line of -debug-time-function-bodies: the time, the place, and the member with its kind.
BODY = re.compile(r"^(?P<time>[\d.]+)ms\t(?P<place>[^\t]+)\t(?P<kind>[a-z_ ]+) (?P<member>[A-Z].*)$", re.MULTILINE)
PHASE = re.compile(r"^time\.swift\.(?P<name>.+)\.wall$")


def make_package(kind: str, package: Path) -> Path:
    """Writes the package of `kind` with its code pasted in, and returns its statistics folder."""
    subprocess.run(
        [sys.executable, "-I", ROOT / "Benchmarks/generate-build-package.py", ROOT, package, kind], check=True
    )
    subprocess.run(
        [ROOT / "scripts/compare-expansions.sh", "--expand", package / "Tests"], check=True, stdout=sys.stderr
    )
    shutil.copy(ROOT / "Package.resolved", package)
    statistics = package / "statistics"
    statistics.mkdir()
    flags = ["-stats-output-dir", str(statistics), "-Xfrontend", "-debug-time-function-bodies"]
    manifest = package / "Package.swift"
    product = 'package: "Understudy")]'
    manifest.write_text(
        manifest.read_text().replace(product, f"{product}, swiftSettings: [.unsafeFlags({json.dumps(flags)})]")
    )
    return statistics


def phases(statistics: Path, target: str) -> Counter[str]:
    """Returns the seconds each phase took, summed over the compiler's processes for `target`."""
    seconds: Counter[str] = Counter()
    for file in statistics.glob(f"*-{target}-*.json"):
        for key, value in json.loads(file.read_text()).items():
            if match := PHASE.match(key):
                seconds[match["name"]] += value
    return seconds


def place_of(member: str) -> str:
    """Returns which part of the written code `member`, as the compiler names it, is in."""
    if " extension." in member:
        return "the extension for child spies"
    if ".__UnderstudyStatics." in member:
        return "the box of static spies"
    return "the spy" if re.search(r"\w+Spy\.", member) else "elsewhere"


def bodies(log: str, target: str) -> dict[tuple[str, str], list[float]]:
    """Returns the milliseconds of each body the compiler checked, by its place and its kind."""
    # A dictionary that each body is added to.
    found: dict[tuple[str, str], list[float]] = {}
    for match in BODY.finditer(log):
        if f"/Tests/{target}/" in match["place"]:
            found.setdefault((place_of(match["member"]), match["kind"]), []).append(float(match["time"]))
    return found


def main() -> None:
    """Builds the package named on the command line, and prints both tables."""
    kind = sys.argv[1] if len(sys.argv) > 1 else "doubles"
    if kind not in TARGETS:
        sys.exit(f"usage: {sys.argv[0]} [{'|'.join(TARGETS)}]")
    with tempfile.TemporaryDirectory() as scratch:
        package = Path(scratch) / "package"
        statistics = make_package(kind, package)
        built = subprocess.run(
            ["swift", "build", "--package-path", package, "--build-tests", "-v"],
            check=False,
            stdout=subprocess.PIPE,
            stderr=subprocess.STDOUT,
            text=True,
        )
        if built.returncode != 0:
            sys.exit(built.stdout[-4_000:])
        phase_seconds = phases(statistics, TARGETS[kind])
        checked = bodies(built.stdout, TARGETS[kind])
    if not phase_seconds or not checked:
        sys.exit("error: the compiler gave no statistics")
    print("| Phase of the compiler | Seconds |\n| --- | --- |")
    for name, seconds in phase_seconds.most_common():
        if seconds >= SMALLEST_PHASE:
            print(f"| {name} | {seconds:.2f} |")
    print("\n| Where | Member | Count | Checking their bodies, ms | Each, ms |\n| --- | --- | --- | --- | --- |")
    for (place, member), times in sorted(checked.items(), key=lambda item: -sum(item[1])):
        print(f"| {place} | {member} | {len(times)} | {sum(times):.0f} | {sum(times) / len(times):.2f} |")


if __name__ == "__main__":
    main()
