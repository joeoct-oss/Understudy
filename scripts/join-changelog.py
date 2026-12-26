#!/usr/bin/env python3
#
#  join-changelog.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Joins the changelog entry files into CHANGELOG.md when a version is released.

Every pull request that added its entry to CHANGELOG.md touched the same lines, so each merge gave
the others a conflict (Yousef, 2026-12-25). Now each adds a small file of its own instead:

- An entry file is changelog/<issue number>-<plain words>.md. It holds one or more of the headings
  in SECTIONS, such as "### Added", each with a list of entries under it, as CHANGELOG.md does:

      ### Fixed

      - A pushed screen keeps its title.

- `--check` fails on an entry file with another name, another heading, text above the first
  heading, a heading with no entry, or a link that isn't a full address: the text moves to another
  folder and the file goes away, so a path or a #heading would lead nowhere. Code that looks like a
  link goes in backticks or a fence: an indented block of it is refused, since it can't be told
  from a paragraph in a list. The repository's fast checks run this, and its Pull request rules
  (check-pr-rules.py) take an added entry file as the changelog entry.
- `--release` moves what stands under "## Unreleased" and every entry file under a new heading for
  the version, in the order of SECTIONS and of the issue numbers, and deletes the files. The pull
  request that releases a version runs it once and commits the result, so whatever reads
  CHANGELOG.md for a release still finds the notes there. One that stopped halfway runs again
  once git has put CHANGELOG.md and the folder back.
- changelog/README.md, which keeps the folder and says how to add an entry, is left alone.

This is a shared file. Its home is engineering-standards' workflows/ folder, and each repository
holds an unchanged copy at scripts/join-changelog.py, so change it only in engineering-standards.
Python 3.12.

Usage: join-changelog.py --check
       join-changelog.py --release <version> [--date YYYY-MM-DD]   the date is today's unless given
       join-changelog.py --self-check
Run it from the repository's root.
"""

import argparse
import re
import sys
import tempfile
from datetime import UTC, date, datetime
from pathlib import Path

CHANGELOG = "CHANGELOG.md"
FOLDER = "changelog"
KEPT = "README.md"
UNRELEASED = "## Unreleased"
SECTIONS = ("Added", "Changed", "Deprecated", "Removed", "Fixed", "Security")
ENTRY_NAME = re.compile(r"^(\d+)-[a-z0-9]+(-[a-z0-9]+)*\.md$")
VERSION = re.compile(r"^\d+\.\d+\.\d+$")
# Two entries with a blank line between them: the end of one, then the next.
BLANK_LINE_BETWEEN = re.compile(r"^(?:- |  ).*\n\n- ", re.MULTILINE)
# What may stand between a link's parts: spaces and at most one line's end, so no blank line.
GAP = r"[ \t]*+(?:\n[ \t]*+)?"
# A link in the text up to its target, and a reference's own line up to its target.
LINK, REFERENCE = r"\]\(", r"^ {0,3}\[[^\]\n]+\]:"
# How a full address starts.
FULL = r"(?:(?i:[a-z][a-z0-9+.-]*:)|//)"
# A target in <>, or one with no space, whose brackets come in pairs, three deep at most.
PAIR = r"\((?:\\\S|[^\s()\\])*+\)"
for _ in range(2):
    PAIR = rf"\((?:\\\S|[^\s()\\]|{PAIR})*+\)"
TARGET = rf"(?:<[^<>\n]*+>|(?!<)(?:\\\S|[^\s()\\]|{PAIR})++)"
# The title after a target. It ends before the next entry or a blank line.
ESCAPED = r"\\."
GOES_ON = r"(?!\n *(?:- |\n))"
TITLE = (
    rf"(?=\s){GAP}(?:"
    rf'"(?:{ESCAPED}|{GOES_ON}[^"\\])*+"'
    rf"|'(?:{ESCAPED}|{GOES_ON}[^'\\])*+'"
    rf"|\((?:{ESCAPED}|{GOES_ON}[^()\\])*+\))"
)
# A whole link to a full address. Brackets in its target or its title are text, not a link.
FULL_ADDRESS = rf"{GAP}(?=<?{FULL}){TARGET}(?:{TITLE})?"
FULL_LINK = re.compile(rf"{LINK}{FULL_ADDRESS}{GAP}\)|{REFERENCE}{FULL_ADDRESS}(?=[ \t]*$)", re.DOTALL | re.MULTILINE)
# A target that isn't a full address, once the whole links to one are gone. An empty one, "()" or
# "<>", counts too, and so does one that starts with a space in its angle brackets: the link would
# lead nowhere.
SHORT_LINK = re.compile(
    rf"(?:{LINK}|{REFERENCE}){GAP}<?+(?!{FULL})([^\s)>]+|(?<=<)[ \t]++[^>\n]*|(?=[)>]))", re.MULTILINE
)
# A fenced block, then code in a line, which ends before the next entry or a blank line. Backticks
# right after a link's "](" are part of its target.
FENCE = re.compile(r"^ *(`{3,}|~{3,})[^\n]*\n.*?^ *\1[`~]* *$", re.DOTALL | re.MULTILINE)
CODE = re.compile(r"(?<!`)(?<!\]\()(`+)(?!`)(?:(?!\n *(?:- |\n)).)+?(?<!`)\1(?!`)", re.DOTALL)
LIST_ITEM = re.compile(r"^- \S", re.MULTILINE)
# Any Markdown heading: up to three spaces, one to six #, then a space or the line's end.
HEADING = re.compile(r"^ {0,3}#{1,6}(\s|$)", re.MULTILINE)


class ChangelogError(Exception):
    """An entry file or a changelog that can't be read, with a reason a person can act on."""


def read_sections(text: str, where: str, *, needs_list: bool = True) -> dict[str, str]:
    """Returns the text under each "### " heading, by the heading's word.

    An entry file needs a list there. CHANGELOG.md may hold any text, as check-pr-rules.py takes it.

    Raises:
        ChangelogError: text above the first heading, a heading SECTIONS doesn't have, one that
            is there twice, or one with no entry.
    """
    above, *parts = re.split(r"^### (.*)$", text, flags=re.MULTILINE)
    if above.strip():
        raise ChangelogError(f'{where} has text above its first "### " heading')
    found: dict[str, str] = {}
    for name, body in zip(map(str.strip, parts[::2]), parts[1::2], strict=True):
        if name not in SECTIONS:
            raise ChangelogError(f'{where} has the heading "### {name}"; it must be one of {", ".join(SECTIONS)}')
        if name in found:
            raise ChangelogError(f'{where} has the heading "### {name}" twice')
        if not (LIST_ITEM.match(body.strip()) if needs_list else body.strip()):
            raise ChangelogError(f'{where} has no list of entries right under "### {name}"')
        # It would end the version's notes early once it is joined into the changelog.
        if HEADING.search(body):
            raise ChangelogError(f'{where} has another heading among the entries under "### {name}"')
        found[name] = body.strip()
    return found


def entry_files(root: Path) -> list[Path]:
    """Returns the entry files in the order of their issue numbers.

    Raises:
        ChangelogError: a file in the folder isn't named like an entry.
    """
    folder = root / FOLDER
    if not folder.is_dir():
        return []
    numbered = []
    for path in folder.iterdir():
        if path.name == KEPT:
            continue
        name = ENTRY_NAME.match(path.name)
        if name is None or not path.is_file():
            raise ChangelogError(f"{FOLDER}/{path.name} isn't named <issue number>-<plain words>.md")
        numbered.append((int(name.group(1)), path.name, path))
    return [path for _, _, path in sorted(numbered)]


def read_entries(root: Path) -> list[tuple[Path, dict[str, str]]]:
    """Returns each entry file with its sections.

    Raises:
        ChangelogError: a file has another name or another form, is empty, or has a link that
            isn't a full address.
    """
    entries = []
    for path in entry_files(root):
        where = f"{FOLDER}/{path.name}"
        text = path.read_text(encoding="utf-8")
        found = read_sections(text, where)
        if not found:
            raise ChangelogError(f"{where} has no entry")
        if link := SHORT_LINK.search(FULL_LINK.sub("", CODE.sub("", FENCE.sub("", text)))):
            raise ChangelogError(
                f"{where} links to '{link.group(1)}'; write the full address, since the text moves, "
                "or put it in backticks if it is code"
            )
        entries.append((path, found))
    return entries


def joined_bodies(bodies: list[str], gap: str) -> str:
    """Returns a section's texts as one, with a blank line after one that isn't only a list."""
    plain = all(LIST_ITEM.match(body) for body in bodies)
    return (gap if plain else "\n\n").join(bodies)


def released(changelog: str, entries: list[dict[str, str]], heading: str) -> str:
    """Returns the changelog with everything unreleased under the new version's heading.

    Raises:
        ChangelogError: the changelog has no "## Unreleased", has the version already, or there is
            nothing to release.
    """
    lines = changelog.split("\n")
    if UNRELEASED not in lines:
        raise ChangelogError(f'{CHANGELOG} has no "{UNRELEASED}" heading')
    version = heading.partition(" - ")[0]
    if any(line == version or line.startswith(f"{version} ") for line in lines):
        raise ChangelogError(
            f'{CHANGELOG} has the heading "{version}" already. If a release stopped halfway, '
            f"put {CHANGELOG} and {FOLDER}/ back with git restore, then run it again"
        )
    start = lines.index(UNRELEASED)
    end = next((index for index in range(start + 1, len(lines)) if lines[index].startswith("## ")), len(lines))
    unreleased = "\n".join(lines[start + 1 : end])
    texts = [read_sections(unreleased, f'{CHANGELOG} under "{UNRELEASED}"', needs_list=False), *entries]
    # Entries stand apart as they already do in this changelog: with a blank line between or none.
    gap = "\n\n" if BLANK_LINE_BETWEEN.search(changelog) else "\n"
    named = [(name, [text[name] for text in texts if name in text]) for name in SECTIONS]
    parts = [f"### {name}\n\n{joined_bodies(bodies, gap)}" for name, bodies in named if bodies]
    if not parts:
        raise ChangelogError("There is nothing to release: no entry file, and nothing under Unreleased")
    joined = "\n\n".join([UNRELEASED, heading, *parts])
    above = "\n".join(lines[:start]).rstrip("\n")
    below = "\n".join(lines[end:]).strip("\n")
    return "\n\n".join(part for part in (above, joined, below) if part) + "\n"


def release(root: Path, version: str, day: date) -> list[str]:
    """Writes the changelog with the new version, deletes the entry files and returns their names.

    Raises:
        ChangelogError: the version isn't X.Y.Z, or the files or the changelog can't be read.
    """
    if not VERSION.match(version):
        raise ChangelogError(f"The version must be X.Y.Z, not {version!r}")
    entries = read_entries(root)
    path = root / CHANGELOG
    if not path.is_file():
        raise ChangelogError(f"There is no {CHANGELOG} here")
    text = released(path.read_text(encoding="utf-8"), [found for _, found in entries], f"## {version} - {day}")
    path.write_text(text, encoding="utf-8")
    for entry, _ in entries:
        entry.unlink()
    return [entry.name for entry, _ in entries]


# The rest is the self-check: it releases a version in a scratch folder and reads wrong files.

CASE_CHANGELOG = """# Changelog

What this is.

## Unreleased

### Fixed

- An old fix.

## 1.0.0 - 2026-11-26

### Added

- The start.
"""
CASE_RELEASED = """# Changelog

What this is.

## Unreleased

## 1.1.0 - 2026-12-25

### Added

- Part nine.
- Part ten,
  on two lines.

### Fixed

- An old fix.
- Fix nine.

## 1.0.0 - 2026-11-26

### Added

- The start.
"""
CASE_ENTRIES = {
    "10-later-words.md": "### Added\n\n- Part ten,\n  on two lines.\n",
    "9-more.md": "### Fixed\n\n- Fix nine.\n\n### Added\n\n- Part nine.\n",
    KEPT: "How to add an entry.\n",
}


def scratch(folder: str, changelog: str, entries: dict[str, str]) -> Path:
    """Writes a changelog and entry files into a scratch folder and returns it."""
    root = Path(folder)
    (root / CHANGELOG).write_text(changelog, encoding="utf-8")
    (root / FOLDER).mkdir()
    for name, text in entries.items():
        (root / FOLDER / name).write_text(text, encoding="utf-8")
    return root


def outcome(changelog: str, entries: dict[str, str], version: str = "1.1.0") -> tuple[str, list[str]]:
    """Releases in a scratch folder: the changelog and the files left, or the reason it refused."""
    with tempfile.TemporaryDirectory() as folder:
        root = scratch(folder, changelog, entries)
        try:
            release(root, version, date(2026, 12, 25))
        except ChangelogError as error:
            unchanged = (root / CHANGELOG).read_text(encoding="utf-8") == changelog
            return "refused" if unchanged else f"refused after a write: {error}", sorted(entries)
        text = (root / CHANGELOG).read_text(encoding="utf-8")
        return text, sorted(path.name for path in (root / FOLDER).iterdir())


def self_check() -> int:
    """Runs the script's own cases and returns the exit status."""

    def refused(name: str, text: str) -> bool:
        return outcome(CASE_CHANGELOG, {name: text})[0] == "refused"

    good = "### Added\n\n- New.\n"
    spaced = CASE_CHANGELOG.replace("- An old fix.", "- An old fix.\n\n- Another.")
    worded = CASE_CHANGELOG.replace("- An old fix.", "Two fixes.\n\n- An old fix.")
    empty = CASE_CHANGELOG.replace("### Fixed\n\n- An old fix.\n\n", "")
    cases = [
        ("a release joins the files in order and keeps the README", outcome(CASE_CHANGELOG, CASE_ENTRIES)),
        (
            "entries apart by a blank line stay so",
            "- Another.\n\n- New." in outcome(spaced, {"1-new.md": good.replace("Added", "Fixed")})[0],
        ),
        ("files alone are enough", "### Added\n\n- New.\n\n## 1.0.0" in outcome(empty, {"1-new.md": good})[0]),
        (
            "text before the entries in the changelog is kept",
            "### Fixed\n\nTwo fixes.\n\n- An old fix.\n\n- Fix nine.\n\n## 1.0.0"
            in outcome(worded, {"9-more.md": "### Fixed\n\n- Fix nine.\n"})[0],
        ),
        ("a first release has nothing below", outcome("# Changelog\n\n## Unreleased\n", {"1-new.md": good})[0]),
        ("nothing to release is refused", outcome(empty, {})[0]),
        ("a version already there is refused", outcome(CASE_CHANGELOG, CASE_ENTRIES, "1.0.0")[0]),
        ("a version that isn't X.Y.Z is refused", outcome(CASE_CHANGELOG, CASE_ENTRIES, "1.1")[0]),
        ("a changelog without Unreleased is refused", outcome("# Changelog\n", CASE_ENTRIES)[0]),
        ("another name is refused", refused("new-thing.md", good)),
        ("another heading is refused", refused("1-new.md", good.replace("Added", "New"))),
        ("a heading among the entries is refused", refused("1-new.md", good + "\n## 2.0.0 - 2026-12-26\n")),
        ("spaces around a heading's word are fine", refused("1-new.md", good.replace(" Added", "  Added  "))),
        ("a heading twice is refused", refused("1-new.md", good + good)),
        ("text above the heading is refused", refused("1-new.md", "Hello.\n\n" + good)),
        ("a heading without entries is refused", refused("1-new.md", "### Added\n\nNew.\n")),
        ("an empty file is refused", refused("1-new.md", "\n")),
        ("a link to a file is refused", refused("1-new.md", good + "- See [it](../README.md).\n")),
        ("a link to a heading is refused", refused("1-new.md", good + "- See [it](#added).\n")),
        ("a reference to a file is refused", refused("1-new.md", good + "- See [it].\n\n[it]: ../README.md\n")),
        (
            "a full address is taken",
            refused("1-new.md", good + "- See [it](HTTPS://a.com) and [it](<https://a.com>).\n"),
        ),
        ("a full address of another kind is taken", refused("1-new.md", good + "- [it](x://a), [it](//a.b).\n")),
        (
            "a title that looks like a link is taken",
            refused(
                "1-new.md",
                good + '- [it](https://a.com/b_(c) "Use [0](cell) \\"well\\"").\n\n[it]: //a.b \'[0](cell)\'\n',
            ),
        ),
        ("a title on the next line is taken", refused("1-new.md", good + '\n[it]: //a.b\n  "Use [0](cell)"\n')),
        ("text after a blank line is no title", refused("1-new.md", good + '\n[it]: //a.b\n\n"See [it](a.md)."\n')),
        ("nor is it after an address below one", refused("1-new.md", good + '\n[it]:\n\n//a.b "See [it](a.md)"\n')),
        ("nor before a bracket below one", refused("1-new.md", good + '\n[it](//a.b "See [it](a.md)"\n\n)\n')),
        (
            "brackets in an address are part of it",
            refused("1-new.md", good + "- [it](//a.b?[c](d(e(f)))) [f](<//g?[h](i) j>)\n"),
        ),
        ("so is an escaped bracket", refused("1-new.md", good + "- [it](//a.b\\)[c](d))\n")),
        ("a path after such an address is refused", refused("1-new.md", good + "- [it](//a.b?[c](d)) [f](g.md)\n")),
        ("an empty address is refused", refused("1-new.md", good + "- [it]()\n")),
        ("so are empty angle brackets", refused("1-new.md", good + '- [it](< > "New")\n')),
        ("so is a reference to them", refused("1-new.md", good + "\n[it]:\n  <>\n")),
        ("a full address after a space in them is refused", refused("1-new.md", good + "- [it](< https://a.b>)\n")),
        ("a path after a space in angle brackets is refused", refused("1-new.md", good + "- [it](< a.md>)\n")),
        ("a paragraph after a colon is no target", refused("1-new.md", good + "\n[it]:\n\nNew.\n")),
        ("a path before a title is refused", refused("1-new.md", good + '- [it](a.md "[0](https://a.com)").\n')),
        ("a path between two titles is refused", refused("1-new.md", good + '- [a](//a "b") [c](d.md) [e](//f "g")\n')),
        ("a path in backticks is refused", refused("1-new.md", good + "- See [it](`a.md`) and `b`.\n")),
        ("code that looks like a link is taken", refused("1-new.md", good + "- Fix `rows[0](cell)`.\n")),
        ("so is a fenced block", refused("1-new.md", good + "- Fix:\n\n  ~~~swift\n  rows[0](cell)\n\n  ~~~\n")),
        ("a link between two lone backticks is refused", refused("1-new.md", good + "- A `.\n- [it](a.md)\n- B `.\n")),
        ("a link with a space before it is refused", refused("1-new.md", good + "- See [it]( a.md).\n")),
        ("a reference on two lines is refused", refused("1-new.md", good + "- See [it].\n\n[it]:\n  a.md\n")),
    ]
    first = "# Changelog\n\n## Unreleased\n\n## 1.1.0 - 2026-12-25\n\n### Added\n\n- New.\n"
    expected: list[object] = [
        (CASE_RELEASED, [KEPT]),
        True,
        True,
        True,
        first,
        *["refused"] * 4,
        *[True] * 3,
        False,
        *[True] * 7,
        *[False] * 4,
        *[True] * 3,
        *[False] * 2,
        *[True] * 6,
        False,
        *[True] * 3,
        *[False] * 2,
        *[True] * 3,
    ]
    failed = [
        f"{name}: expected {wanted!r}, got {found!r}"
        for (name, found), wanted in zip(cases, expected, strict=True)
        if found != wanted
    ]
    for line in failed:
        print(f"::error::self-check: {line}", file=sys.stderr)
    print(f"join-changelog self-check: {len(cases) - len(failed)} of {len(cases)} cases passed")
    return 1 if failed else 0


def main() -> int:
    """Checks the entry files, releases a version or runs the self-check."""
    parser = argparse.ArgumentParser(description=(__doc__ or "").splitlines()[0])
    mode = parser.add_mutually_exclusive_group(required=True)
    mode.add_argument("--check", action="store_true", help="fail on a wrong entry file")
    mode.add_argument("--release", metavar="VERSION", help="move everything unreleased under this version")
    mode.add_argument("--self-check", action="store_true", help="run the script's own cases")
    parser.add_argument("--date", type=date.fromisoformat, help="the release's date, today's unless given")
    options = parser.parse_args()
    if options.self_check:
        return self_check()
    try:
        if options.check:
            print(f"{len(read_entries(Path()))} changelog entry files, each in the right form.")
        else:
            names = release(Path(), options.release, options.date or datetime.now(UTC).date())
            print(f"{CHANGELOG} has {options.release} now, with {len(names)} entry files joined and deleted.")
    except ChangelogError as error:
        print(f"::error::{error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
