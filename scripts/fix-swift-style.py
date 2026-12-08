#!/usr/bin/env python3
#
#  fix-swift-style.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Fixes the shared Swift style rules that swift-format and `swiftlint --fix` can't fix.

This is a shared file. Its home is engineering-standards' swift/ folder, and each Swift repository
holds an unchanged copy at scripts/fix-swift-style.py, so change it only in engineering-standards.

A repository's format script runs it after `swift format format` and before
`swiftlint lint --fix`, from the repository root. Each fix runs on the places one SwiftLint rule
reports, one rule at a time and in this order, since a fix moves the places the next rule reports:

- `empty_braces_spaced`: `{}`, which swift-format writes, becomes `{ }` (Layout, "Empty braces
  have one space inside");
- `no_end_of_line_comment`: a comment at the end of a line of code moves to its own line above
  it, at the code's indent (Layout, "A comment goes on its own line above the code it explains").
  A comment stays where it is, for a person to move, when moving it could break the code: on a
  line that holds a `/*` or `*/`, even one in a string, or after the closing quotes of a multiline
  string;
- `blank_line_before_member_with_body` and `blank_line_between_member_groups`: a blank line goes
  in where the rule asks for one.

The places come from SwiftLint's JSON report, so a `//` or `{}` in a string or a comment is never
touched, and a place that no longer points at what its rule reports is left alone. The engineering
standards plugin's Swift hook runs the repository's copy on each Swift file a Claude Code session
writes.

It runs the SwiftLint that $SWIFTLINT names, or the one on the PATH when it is unset, and reads
file names from stdin, never from its arguments, so no argument reaches a command it runs.

Usage: python3 -I scripts/fix-swift-style.py                     fixes every file SwiftLint lints
       python3 -I scripts/fix-swift-style.py --files-from-stdin  fixes only the files named on
                                                                 stdin, one a line
       python3 -I scripts/fix-swift-style.py --self-check        runs the fixes' own cases
"""

import json
import os
import shutil
import subprocess
import sys
from collections.abc import Callable
from pathlib import Path

Places = list[tuple[int, int]]
# The marks that open and close a block comment.
BLOCK_COMMENT_MARKS = ("/*", "*/")


def utf16_index(text: str, column: int) -> int:
    """Returns the string index of a 1-based column counted in UTF-16 units, as SwiftLint counts."""
    units = 0
    index = 0
    while index < len(text) and units < column - 1:
        units += 2 if ord(text[index]) > 0xFFFF else 1
        index += 1
    return index


def space_empty_braces(source: str, places: Places) -> str:
    """Returns the source with `{}` written as `{ }` at each (line, column) place."""
    lines = source.split("\n")
    # From the end of each line, so an earlier fix never moves a later column.
    for line, column in sorted(places, reverse=True):
        if not 1 <= line <= len(lines):
            continue
        text = lines[line - 1]
        index = utf16_index(text, column)
        if text[index : index + 2] == "{}":
            lines[line - 1] = text[:index] + "{ }" + text[index + 2 :]
    return "\n".join(lines)


def move_end_of_line_comments(source: str, places: Places) -> str:
    """Returns the source with each end-of-line comment moved to its own line above its code.

    Args:
        source: the file's text.
        places: (line, column) of each comment's `//`, as `no_end_of_line_comment` reports it.

    Returns:
        The fixed source.
    """
    lines = source.split("\n")
    # From the last line up, so a line added above never moves a later place.
    for line, column in sorted(places, reverse=True):
        if not 1 <= line <= len(lines):
            continue
        text = lines[line - 1]
        index = utf16_index(text, column)
        code = text[:index].rstrip()
        # A `swiftlint:` directive belongs on its line, and the rule doesn't report one.
        directive = text[index:].lstrip("/ ").startswith("swiftlint:")
        # On a line with a `"""`, such as a closing `"""#)`, the line above may be in the string,
        # so the comment stays.
        closes_string = '"""' in code
        # A line that opens an interpolation it doesn't close, such as `\(items.map { // note`,
        # may sit inside a multi-line string, so the line above would be the string's text and
        # the comment would become part of its value. Such a line stays.
        opens_interpolation = "\\(" in code and code.count("(") > code.count(")")
        # A `/*` or `*/` on the line, before or after the `//`, can mean the `//` is inside a
        # block comment, or that the line above is. One line can't tell which, since block
        # comments nest and a quote inside one hides nothing, so every such line stays, even when
        # the mark is in a string.
        has_block_comment_mark = any(mark in text for mark in BLOCK_COMMENT_MARKS)
        stays = directive or closes_string or opens_interpolation or has_block_comment_mark
        if not text.startswith("//", index) or not code.strip() or stays:
            continue
        indent = text[: len(text) - len(text.lstrip())]
        lines[line - 1 : line] = [indent + text[index:], code]
    return "\n".join(lines)


def add_blank_lines_after(source: str, places: Places) -> str:
    """Returns the source with a blank line after each reported line, unless one is there.

    The blank-line rules report the line above the member that needs the blank line.
    """
    lines = source.split("\n")
    for line in sorted({line for line, _ in places}, reverse=True):
        if 1 <= line < len(lines) and lines[line - 1].strip() and lines[line].strip():
            lines.insert(line, "")
    return "\n".join(lines)


FIXES: list[tuple[str, Callable[[str, Places], str]]] = [
    ("empty_braces_spaced", space_empty_braces),
    ("no_end_of_line_comment", move_end_of_line_comments),
    ("blank_line_before_member_with_body", add_blank_lines_after),
    ("blank_line_between_member_groups", add_blank_lines_after),
]


def rule_places(swiftlint: str, rule: str, files: list[str]) -> dict[str, Places]:
    """Returns the (line, column) of each finding of one SwiftLint rule, by file.

    Args:
        swiftlint: the SwiftLint to run.
        rule: the one rule to report.
        files: the files to lint, or none for every file the repository's settings include.

    Returns:
        The places by file path, as SwiftLint names the file.

    Raises:
        RuntimeError: SwiftLint failed or its report isn't JSON.
    """
    arguments = [swiftlint, "lint", "--quiet", "--lenient", "--reporter", "json", "--only-rule", rule]
    if files:
        # A named file the repository's settings exclude stays excluded.
        arguments += ["--force-exclude", *files]
    result = subprocess.run(
        arguments,
        capture_output=True,
        text=True,
        check=False,
    )
    # --lenient keeps findings from failing the run, so any failure is SwiftLint's own.
    # Without SourceKit, SwiftLint skips the custom rules with only a warning and no findings.
    if "requires SourceKit" in result.stderr:
        message = f"SwiftLint can't reach SourceKit, so it skipped the {rule} rule."
        raise RuntimeError(message)
    if result.returncode != 0:
        message = f"SwiftLint failed on the {rule} report: {result.stderr.strip()}"
        raise RuntimeError(message)
    try:
        findings = json.loads(result.stdout or "[]")
    except json.JSONDecodeError as error:
        message = f"SwiftLint's {rule} report couldn't be read: {error}\n{result.stderr}"
        raise RuntimeError(message) from error
    places: dict[str, Places] = {}
    for finding in findings:
        if finding.get("file") and finding.get("line"):
            places.setdefault(finding["file"], []).append((finding["line"], finding["character"] or 1))
    return places


def fix_all(swiftlint: str, files: list[str]) -> None:
    """Runs each fix in FIXES on every file its rule reports, and prints the count per file."""
    for rule, fix in FIXES:
        for name, places in rule_places(swiftlint, rule, files).items():
            path = Path(name)
            source = path.read_text(encoding="utf-8")
            fixed = fix(source, places)
            if fixed != source:
                path.write_text(fixed, encoding="utf-8")
                print(f"{rule}: {name}: {len(places)}")


def comment_cases() -> list[str]:
    """Runs the cases for the comment mover and returns what failed."""
    problems: list[str] = []
    moved = move_end_of_line_comments('    let limit = 3  // the limit\nlet url = "a//b"', [(1, 20), (2, 12)])
    if moved != '    // the limit\n    let limit = 3\nlet url = "a//b"':
        problems.append(f"an end-of-line comment moves above its code: got {moved!r}")
    # Each comment here stays where it is: moving it would split a block comment or a string.
    unmoved = [
        ("let count = 1  /* see // note */", 1, 23, "a `//` inside a block comment"),
        ('    """  // the end', 1, 10, 'a comment after a closing `"""`'),
        ('    """#  // the end', 1, 11, 'a comment after a raw closing `"""#`'),
        ('    """)  // the end', 1, 10, 'a comment after a closing `""")`'),
        ("    \\(names.map {  // each name", 1, 20, "a comment on a line that opens an interpolation"),
        ("/* opened\n   closed */ let count = 1  // note", 2, 29, "a comment on a block comment's closing line"),
        ("let count = 1 /* outer /* inner */ // note */", 1, 36, "a `//` inside a nested block comment"),
        ('/* start\n   " */ let count = 1 /* " // note */', 2, 28, "a `//` after quotes inside block comments"),
        ('let marker = "*/"  // note', 1, 20, "a comment after a string that holds `*/`"),
        ("/* one */ let count = 1  // note", 1, 26, "a comment after a block comment closed on its line"),
        ("/*\nlet count = 1 // note */", 2, 15, "a `//` before the `*/` that closes a block comment"),
    ]
    for text, line, column, case in unmoved:
        if move_end_of_line_comments(text, [(line, column)]) != text:
            problems.append(f"{case} stays where it is")
    return problems


def self_check() -> int:
    """Runs the fixes' own cases and returns the exit status."""
    problems: list[str] = []
    if utf16_index("a😀b", 4) != 2:
        problems.append("an emoji counts as two UTF-16 units")
    braces = space_empty_braces("let a = {}\nfunc f() {}", [(1, 9), (2, 10), (9, 1)])
    if braces != "let a = { }\nfunc f() { }":
        problems.append(f"`{{}}` becomes `{{ }}` and a line past the end is skipped: got {braces!r}")
    if space_empty_braces("let a = b", [(1, 5)]) != "let a = b":
        problems.append("a place that isn't `{}` is left alone")
    problems += comment_cases()
    spaced = add_blank_lines_after("let name: String\nfunc load() {\n}\n\nfunc save() {", [(1, 1), (4, 1)])
    if spaced != "let name: String\n\nfunc load() {\n}\n\nfunc save() {":
        problems.append(f"a blank line goes in once: got {spaced!r}")
    for problem in problems:
        print(f"::error::self-check: {problem}", file=sys.stderr)
    if problems:
        return 1
    print("fix-swift-style self-check: passed")
    return 0


def find_swiftlint() -> str | None:
    """Returns the SwiftLint to run: the one $SWIFTLINT names, or the PATH's when it is unset.

    $SWIFTLINT is a file's path or a command on the PATH. One that names neither gives None, never
    another SwiftLint, so a wrong setting is reported and not replaced.
    """
    from_environment = os.environ.get("SWIFTLINT")
    if not from_environment:
        return shutil.which("swiftlint")
    if Path(from_environment).is_file():
        # The full path, since a bare file name would be looked up on the PATH when it runs.
        return str(Path(from_environment).absolute())
    return shutil.which(from_environment)


def main() -> int:
    """Parses the arguments and runs."""
    arguments = sys.argv[1:]
    if arguments == ["--self-check"]:
        return self_check()
    if arguments not in ([], ["--files-from-stdin"]):
        print("usage: scripts/fix-swift-style.py [--files-from-stdin | --self-check]", file=sys.stderr)
        return 2
    swiftlint = find_swiftlint()
    if swiftlint is None:
        named = os.environ.get("SWIFTLINT")
        reason = f"SWIFTLINT names {named!r}, which isn't a file or a command" if named else "it isn't on the PATH"
        print(f"error: SwiftLint wasn't found: {reason}.", file=sys.stderr)
        return 1
    files = [name for name in sys.stdin.read().splitlines() if name.strip()] if arguments else []
    if arguments and not files:
        print("error: --files-from-stdin got no file name on stdin.", file=sys.stderr)
        return 2
    try:
        fix_all(swiftlint, files)
    except (RuntimeError, OSError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
