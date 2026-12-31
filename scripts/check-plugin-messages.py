#!/usr/bin/env python3
#
#  check-plugin-messages.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Fails when the spy plugin's article and the messages the plugin gives part.

The article's table of messages (ARTICLE) then can't miss a message or quote one the plugin no
longer gives. The rules live here, their one home:

- the first cell of each row of the table quotes, in code spans, a fixed part of a message, and each
  part must be in the sources of the places that write messages (PLACES) exactly once, so a row
  can't stand on another message's words. String literals joined with `+` are read as one;
- the comment right above the table, `<!-- message sites: <number> -->`, records how many places in
  those sources write a message (SITES). A new message changes that number, so this check fails
  until someone adds its row and corrects the number;
- a message that is only reworded around its quoted part passes, since the row still describes it.

SITES counts by the shape of a line, and doesn't read Swift for meaning. A new way to write a
message needs a pattern there.

Python 3.12, nothing else.

Usage: scripts/check-plugin-messages.py              checks the article against the sources
       scripts/check-plugin-messages.py --self-check runs its own cases and exits
"""

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
ARTICLE = "Sources/Understudy/Understudy.docc/Articles/GenerateSpiesForProtocolsInOtherModules.md"
# Where the messages are written: the scanner and the check across modules, the tool, and the
# plugin's own code, which finds the modules of an Xcode project.
PLACES = (
    "Sources/UnderstudySpyWriting/Scanning",
    "Sources/UnderstudySpiesTool",
    "Sources/UnderstudyXcodeDiscovery",
    "Plugins/GenerateSpiesPlugin",
)
# The shapes of a line that writes a message, by what it is.
SITES = {
    "a problem at a line of a source file": re.compile(r"\bSpyProblem\("),
    "a case of an error type": re.compile(r"^    case \w+", re.MULTILINE),
    "a function that writes a warning": re.compile(r"\bfunc \w*[wW]arning\("),
    "one of the texts a message is picked from": re.compile(
        r'^\s*(?:return|\?|:|message:) "(?:[^" ]+ ){4}', re.MULTILINE
    ),
}
# An error type's file, the only ones whose cases are messages.
ERROR_FILE = re.compile(r"Error\.swift$")

COMMENT = re.compile(r"^\s*///?.*$", re.MULTILINE)
JOINED = re.compile(r'"\s*\+\s*"')
RECORDED = re.compile(r"^<!-- message sites: (\d+) -->$")
# A code span of one backtick: DocC reads one of two as a link to a symbol, so a quoted part holds
# no backtick.
QUOTED = re.compile(r"`([^`]+)`")


def source_text(text: str) -> str:
    """The Swift file `text` without its comments, each message in one piece."""
    return JOINED.sub("", COMMENT.sub("", text)).replace('\\"', '"')


def site_count(sources: dict[str, str]) -> int:
    """How many places in `sources`, texts by file name, write a message."""
    return sum(
        len(pattern.findall(COMMENT.sub("", text)))
        for name, text in sources.items()
        for what, pattern in SITES.items()
        if what != "a case of an error type" or ERROR_FILE.search(name)
    )


def message_table(article: str) -> tuple[int, list[str]] | None:
    """The number recorded above the article's table and the first cell of each row, or `None`."""
    lines = article.splitlines()
    for index, line in enumerate(lines):
        recorded = RECORDED.match(line)
        if not recorded:
            continue
        rows = []
        for row in lines[index + 1 :]:
            if not row.startswith("|"):
                break
            rows.append(row.split("|")[1].strip())
        # The first two lines are the heading and the line under it.
        return int(recorded.group(1)), rows[2:]
    return None


def problems(article: str, sources: dict[str, str]) -> list[str]:
    """What the article's table and the sources disagree on."""
    table = message_table(article)
    if table is None or not table[1]:
        return ["the article has no table under a line '<!-- message sites: <number> -->'"]
    recorded, cells = table
    texts = [source_text(text) for text in sources.values()]
    errors = []
    for cell in cells:
        quotes = QUOTED.findall(cell)
        if not quotes:
            errors.append(f"the row '{cell}' quotes no part of a message in a code span")
        for quote in quotes:
            found = sum(text.count(quote) for text in texts)
            if found == 0:
                errors.append(f"no message holds '{quote}': correct its row, or remove it if the message is gone")
            elif found > 1:
                errors.append(f"{found} messages hold '{quote}': quote a part only one of them has")
    count = site_count(sources)
    if count != recorded:
        errors.append(
            f"the sources write messages in {count} places and the article records {recorded}: give each new "
            f"message a row, remove the row of one that is gone, then write {count} above the table"
        )
    return errors


def self_check() -> int:
    """Runs the script's own cases and says which failed."""
    sources = {
        "Scan.swift": (
            "/// SpyProblem( in a comment doesn't count.\n"
            'let message =\n    "\'\\(name)\' is marked "\n    + "twice"\n'
            "return SpyProblem(.error, at: place, message)\n"
        ),
        "PluginError.swift": "    case notSwift\n        case .notSwift:\n" + r'            "is a \"Swift\" target"',
        "Other.swift": "    case one\n",
    }
    heading = "Text.\n\n<!-- message sites: 2 -->\n| Message | Why |\n|---|---|\n"
    article = heading + '| `is marked twice` | Two. |\n| `is a "Swift" target` | C. |\n\n| `other table` |\n'
    reasons = {
        "Reasons.swift": 'func moduleWarning(name: String) {\n    ? "can\'t find the files of it"\n    : "no"\n}\n'
    }
    cases = [
        ("a table that matches passes", len(problems(article, sources)), 0),
        ("a quoted part no source holds fails", len(problems(article.replace("twice", "once"), sources)), 1),
        (
            "a quoted part two messages hold fails",
            len(problems(article, sources | {"Second.swift": 'let other = "is marked twice"\n'})),
            1,
        ),
        ("a count that differs fails", len(problems(article.replace("sites: 2", "sites: 3"), sources)), 1),
        (
            "a new message fails",
            len(problems(article, sources | {"New.swift": "SpyProblem(.remark, at: place, message)\n"})),
            1,
        ),
        ("a new case of an error type fails", len(problems(article, sources | {"AnError.swift": "    case new\n"})), 1),
        ("a warning and a text it picks count", site_count(reasons), 2),
        ("a row that quotes nothing fails", len(problems(article.replace("`is marked twice`", "Two"), sources)), 1),
        ("an article with no table fails", len(problems("Text.\n", sources)), 1),
    ]
    failed = [name for name, actual, expected in cases if actual != expected]
    for name in failed:
        print(f"self-check failed: {name}", file=sys.stderr)
    if failed:
        return 1
    print(f"All {len(cases)} self-check cases pass.")
    return 0


def main() -> int:
    """Checks the article, or runs the self-check; returns the exit status."""
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    if sys.argv[1:]:
        # The docstring is gone under `python -OO`, so the usage line has a fallback.
        usage = __doc__.split("Usage:")[1].strip() if __doc__ else "check-plugin-messages.py [--self-check]"
        print(usage, file=sys.stderr)
        return 2
    sources = {
        str(path.relative_to(ROOT)): path.read_text(encoding="utf-8")
        for place in PLACES
        for path in sorted((ROOT / place).rglob("*.swift"))
    }
    errors = problems((ROOT / ARTICLE).read_text(encoding="utf-8"), sources)
    for error in errors:
        print(f"error: {ARTICLE}: {error}", file=sys.stderr)
    if errors:
        return 1
    print("The article's table holds every message the spy plugin gives.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
