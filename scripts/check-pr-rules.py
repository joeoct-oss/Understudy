#!/usr/bin/env python3
#
#  check-pr-rules.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Fails a pull request that breaks one of the yes-or-no pull request rules.

The rules (Yousef, 2026-11-26), each as one check:
- Template, `template`: every "## " section of .github/pull_request_template.md is in the body,
  and the sections `author_text_sections` names hold text of the author's own. Where the
  repository turns on `merge_method`, the "Merge method" section names squash or a merge commit,
  never a rebase.
- One issue, `one_issue`: at most one "Closes", "Fixes" or "Resolves" line, with one reference, and
  at least one closing or "Part of" line.
- CHANGELOG, `changelog`: a line added to an entry file, changelog/<issue number>-<plain
  words>.md, which join-changelog.py joins into CHANGELOG.md at a release, or an added line
  under "## Unreleased" (or a new version heading, for a release). With neither, nothing under
  Sources/ or in Package.swift may change, and the body's "Docs and CHANGELOG" section says why
  in a line of its own.
- No private references, `private_references`: no added line cites a private planning issue, a
  planning repo or a numbered decision.
- No attribution: no AI or tool credit in the title, the body, the commit messages or the added
  lines. Credit means a "Generated", "Written", "Created" or "Made" with, by or using line
  naming an AI tool, a Co-Authored-By trailer naming one, a Claude-Session trailer, any claude.ai
  link (a session, a project or thread, an artifact, a chat or a share), and the hidden project
  credit comment. Nothing is exempt, so the credit lines a tool puts at the top of a body fail
  too (Yousef, 2026-11-28: text posted from the cloud is cleaned after, and this check is the
  net that holds the merge until it is).
- Title, where the repository turns on `title_purpose`: the title starts with its purpose in
  brackets and one space, such as "[Fix] [Clock] Stop the hop" (Yousef, 2026-11-30), using the
  purpose words of the project's thread titles. Its area follows in brackets and one space,
  naming the epic or feature the pull request belongs to (Yousef, 2026-12-17), unless the
  repository turns off `title_area`. Each purpose maps to the type label of the same name in
  lowercase, which a repository's Pull request type label workflow can set from the title
  (--type-label), so this file is the one home of the purposes and their labels.
- Branch name: <type>/<issue number>-<plain words>, such as fix/462-wishlist-child-flow. The type
  is one lowercase plain word for the kind of work, and the list is open. A tool's own prefix
  fails even with an issue number (Yousef, 2026-11-21 and 2026-11-25).
- No text to publish: nothing under .github/text-to-publish/ changes. Those files carry the text
  scripts/publish-github-text.py publishes, and that script never moves them onto a pull
  request's branch, so one there was pushed by hand and must be taken out before the merge.
- Commits tell the story, where the repository turns on `commit_story`: each commit must say
  why, so the branch reads as a story under review, and on main too where pull requests land as
  merge commits rather than one squashed commit. A commit whose subject starts with "fixup!",
  "squash!" or "amend!", or is only "WIP" or a review chore such as "Address review" or "Apply
  suggestions from code review", fails: a review fix is a commit that says what it fixes and
  why. So does a merge commit on the branch: merging main in is never needed, since the pull
  request merges as it is.

Each repository's .github/pr-rules.toml says which of its rules are on, so every repository runs
this same file. Attribution, the branch name and the text to publish are checked everywhere. The
file says true or false for `merge_method`, `title_purpose` and `commit_story`, and any other rule
named here with its key is on unless the file turns it off. This is a shared file. Its home is
engineering-standards' workflows/ folder, and each repository holds an unchanged copy at
scripts/check-pr-rules.py, so change it only in engineering-standards.

Pull requests Dependabot opened from its own dependabot/ branch carry no template and pass; their
grouped titles and their branch names can't be changed either.
CodeRabbit's pre-merge checks of the same names, where one exists, explain a failure in words;
this script decides.
It needs Python 3.12 and git.

Usage: check-pr-rules.py             reads PR_TITLE, PR_BODY, PR_AUTHOR, HEAD_REF, BASE_SHA,
                                     HEAD_SHA
       check-pr-rules.py --self-check  runs its own cases and exits
       check-pr-rules.py --type-label  prints the type label PR_TITLE's purpose names, or
                                       nothing when it names no known purpose
       check-pr-rules.py --type-labels prints every type label, one per line
"""

import contextlib
import io
import os
import re
import shutil
import subprocess
import sys
import tempfile
import tomllib
from collections.abc import Mapping, Sequence
from dataclasses import dataclass
from pathlib import Path
from unittest.mock import patch

TEMPLATE = ".github/pull_request_template.md"
# Which of the rules the repository turns on: see Rules.
SETTINGS = ".github/pr-rules.toml"
CHANGELOG = "CHANGELOG.md"
UNRELEASED = "## Unreleased"
# A pull request's own changelog entry; join-changelog.py is the home of the files' form.
ENTRY_FILE = re.compile(r"^changelog/\d+-[a-z0-9]+(-[a-z0-9]+)*\.md$")
# A release heading, such as "## 1.2.0 - 2026-12-01".
# A Markdown heading: up to three spaces, one to six #, then a space or the line's end.
MARKDOWN_HEADING = re.compile(r"^ {0,3}#{1,6}(\s|$)")
VERSION_HEADING = re.compile(r"^## \d+\.\d+\.\d+\b")
WHAT = "What changed and why"
MERGE = "Merge method"
TESTS = "Tests"
DOCS = "Docs and CHANGELOG"
# These files hold the patterns below, so their own lines would always match.
PATTERN_FILES = {"scripts/check-pr-rules.py", "scripts/check-public-text.sh", ".coderabbit.yaml"}
# CodeRabbit's attribution check names the credit lines it looks for, so its added lines skip the
# credit check; they are still checked for private references, since nothing there needs one.
CREDIT_PATTERN_FILES = {".coderabbit/pre-merge-checks/no-attribution.md"}

# The tool's name can't run on into a letter or digit, so "cursors" or "Devinder" is plain text.
# An underscore may follow it, as in Markdown emphasis, so "_Made using ChatGPT_" still fails.
AI_TOOLS = r"(claude|anthropic|copilot|codex|cursor|chatgpt|openai|gemini|devin)(?![a-z0-9])"
ATTRIBUTION = [
    re.compile(r"co-authored-by:.*" + AI_TOOLS, re.IGNORECASE),
    re.compile(r"\bclaude-session\s*:", re.IGNORECASE),
    re.compile(
        r"(generated|written|created|made)[*_]*\s+[*_]*(with|by|using)[\W_]*(github[\W_]+)?" + AI_TOOLS,
        re.IGNORECASE,
    ),
    # Any claude.ai link: a session, a project or thread, an artifact, a chat or a share. The
    # "Requested by" credit line at the top of a body carries a project link, so it fails here.
    # The host must be claude.ai or one of its subdomains: a bare site link ("https://claude.ai",
    # or the same with a full stop after it) fails, while a longer host such as
    # claude.ai.example.com or one that only ends in the name, such as not-claude.ai, passes. A
    # link's user information, which ends before any "?" or "#", is skipped, so the host after an
    # "@" is the one that counts, and a path on another host, such as example.com/claude.ai/docs,
    # isn't the site. A link with no scheme, such as //claude.ai/code, is the site too, but only
    # where a link starts: after a space, an opening bracket or quote, or an "=". A // inside
    # another link's path, such as example.com/docs;//claude.ai, is part of that link.
    re.compile(
        r"(?<![\w.@/-])([\w-]+\.)*claude\.ai/"
        r"|https?://([^\s/?#@]*@)?([\w-]+\.)*claude\.ai(?![\w@-]|\.\w)"
        r"|(?<![^\s(<\[\"'`=])//([^\s/?#@]*@)?([\w-]+\.)*claude\.ai(?![\w@-]|\.\w)",
        re.IGNORECASE,
    ),
    # The hidden credit comment at the top of a generated body.
    re.compile(r"claude-projects-attribution", re.IGNORECASE),
]
PRIVATE_REFS = [
    re.compile(r"planning\s*#\s*\d+", re.IGNORECASE),
    re.compile(r"\b[A-Za-z]+-planning\b"),
    re.compile(r"\bdecisions?\s+\d{3,4}\b", re.IGNORECASE),
]
TEXT_FOLDER = ".github/text-to-publish/"
CLOSING = re.compile(r"^\s*(closes|fixes|resolves)\b", re.IGNORECASE)
PART_OF = re.compile(r"^\s*part of\b", re.IGNORECASE)
# A reference is "#n" or "owner/repo#n"; counting the "#n" part is enough.
REFERENCE = re.compile(r"#\d+")
# Each purpose a title may start with, and the type label it maps to.
PURPOSE_LABELS = {
    "Feature": "feature",
    "Fix": "fix",
    "Docs": "docs",
    "Test": "test",
    "Refactor": "refactor",
    "CI": "ci",
    "Chore": "chore",
    "Setup": "setup",
    "Planning": "planning",
    "Analysis": "analysis",
    "Release": "release",
}
# A bracketed word, one space, then the title's own text.
TITLE_PREFIX = re.compile(r"^\[([^\]]*)\] \S")
# The purpose, one space, the bracketed area, one space, then the title's own text.
TITLE_AREA = re.compile(r"^\[[^\]]*\] \[([^\[\]]*)\] \S")
TITLE_EXAMPLE = "[Fix] [Clock] Stop the hop"
# The same where the repository turns off the area.
PLAIN_TITLE_EXAMPLE = "[Fix] Stop the clock hop"
# What a branch is called, such as "fix/462-wishlist-child-flow".
BRANCH_NAME = re.compile(r"[a-z]+/[0-9]+-[a-z][a-z0-9]*(-[a-z0-9]+)*")
TOOL_BRANCH = re.compile(r"(claude|codex|copilot|dependabot)/")
# A commit subject that only marks work in progress or a review round says nothing of why: a
# fixup!, squash! or amend! subject, or a whole subject such as "WIP", "Address review comments",
# "Fix review findings", "Review fixes" or GitHub's "Apply suggestions from code review".
AUTOSQUASH = re.compile(r"^(fixup|squash|amend)!", re.IGNORECASE)
CHORE_SUBJECT = re.compile(
    r"^\s*("
    r"wip"
    r"|(address|addressed|fix|fixed|fixes|apply|applied)( the)?"
    r" (review|code review|feedback|comments?|suggestions?)"
    r"( (comments?|findings?|feedback|suggestions?|fixes))?( from code review)?"
    r"|review (fix|fixes|comments?|feedback|changes)"
    r")[\s.!]*$",
    re.IGNORECASE,
)


# The errors of each rule that was checked, by the rule's name.
type Checks = dict[str, list[str]]


@dataclass(frozen=True)
class Rules:
    """The rules a repository turns on in .github/pr-rules.toml.

    Attributes:
        author_text_sections: the template sections that must hold text of the author's own.
        merge_method: whether "## Merge method" must name squash or a merge commit.
        title_purpose: whether the title must start with its purpose in brackets.
        commit_story: whether each commit must say why, with no merge commit on the branch.
        template: whether the body must fill in the pull request template.
        one_issue: whether the body must name the one issue it closes or is part of.
        changelog: whether the pull request needs a changelog entry, or the reason it has none.
        private_references: whether an added line may not cite a private planning issue.
        title_area: whether the title's purpose is followed by its area.
    """

    author_text_sections: tuple[str, ...]
    merge_method: bool
    title_purpose: bool
    commit_story: bool
    template: bool = True
    one_issue: bool = True
    changelog: bool = True
    private_references: bool = True
    title_area: bool = True


def parse_rules(text: str) -> Rules:
    """Returns the rules a .github/pr-rules.toml text turns on.

    Raises:
        ValueError: the text isn't TOML, or a key is missing, unknown or of the wrong type.
    """
    data = tomllib.loads(text)
    switches = ("merge_method", "title_purpose", "commit_story")
    # A file may leave these out, which leaves them on.
    optional = ("template", "one_issue", "changelog", "private_references", "title_area")
    known = {"author_text_sections", *switches, *optional}
    unknown = sorted(set(data) - known)
    if unknown:
        message = f"{SETTINGS}: unknown keys {', '.join(unknown)}"
        raise ValueError(message)
    sections_list = data.get("author_text_sections")
    if not isinstance(sections_list, list) or not all(isinstance(name, str) for name in sections_list):
        message = f"{SETTINGS}: author_text_sections must be a list of section names"
        raise ValueError(message)
    if not all(isinstance(data.get(name), bool) for name in switches):
        message = f"{SETTINGS}: {', '.join(switches)} must each be true or false"
        raise ValueError(message)
    named = {name: data[name] for name in optional if name in data}
    if not all(isinstance(value, bool) for value in named.values()):
        message = f"{SETTINGS}: {', '.join(named)} must each be true or false"
        raise ValueError(message)
    if named.get("template") is False and (sections_list or data["merge_method"]):
        message = f"{SETTINGS}: author_text_sections and merge_method read the template, which is off"
        raise ValueError(message)
    return Rules(
        tuple(sections_list),
        merge_method=data["merge_method"],
        title_purpose=data["title_purpose"],
        commit_story=data["commit_story"],
        **named,
    )


def strip_comments(text: str) -> str:
    """The text with its HTML comments removed."""
    return re.sub(r"<!--.*?-->", "", text, flags=re.DOTALL)


def sections(markdown: str) -> dict[str, list[str]]:
    """Maps each "## " heading to the lines under it, HTML comments removed."""
    found = {}
    current = None
    for line in strip_comments(markdown).splitlines():
        if line.startswith("## "):
            current = line[3:].strip()
            found[current] = []
        elif current is not None:
            found[current].append(line)
    return found


def normalized(line: str) -> str:
    """A line as the template compares it: trimmed, with any checkbox unticked."""
    return re.sub(r"^\s*- \[[ xX]\]", "- [ ]", line).strip()


def author_lines(body_lines: list[str], template_lines: list[str]) -> list[str]:
    """The lines of a section that the author wrote, not ones copied from the template."""
    template = {normalized(line) for line in template_lines}
    return [line for line in body_lines if line.strip() and normalized(line) not in template]


def template_errors(body: str, template: str, rules: Rules) -> list[str]:
    """What the body is missing from the pull request template."""
    body_sections = sections(body)
    template_sections = sections(template)
    errors = [f'the "## {name}" section is missing' for name in template_sections if name not in body_sections]
    for name in rules.author_text_sections:
        if name in body_sections:
            own = author_lines(body_sections[name], template_sections.get(name, []))
            if not own:
                errors.append(f'"## {name}" holds no text of your own')
    method = " ".join(body_sections.get(MERGE, [])).lower()
    if rules.merge_method and MERGE in body_sections and method.strip():
        if "rebase" in method:
            errors.append(f'"## {MERGE}" names a rebase merge, which is never used')
        elif "squash" not in method and "merge commit" not in method:
            errors.append(f'"## {MERGE}" names neither squash nor a merge commit')
    return errors


def issue_errors(body: str) -> list[str]:
    """What is wrong with the lines that close an issue or name the issue a change is part of."""
    errors = []
    lines = strip_comments(body).splitlines()
    closing = [line for line in lines if CLOSING.match(line) and REFERENCE.search(line)]
    part_of = [line for line in lines if PART_OF.match(line) and REFERENCE.search(line)]
    if len(closing) > 1:
        errors.append(f"{len(closing)} closing lines: a pull request closes one issue")
    errors.extend(
        f'"{line.strip()}" closes more than one issue' for line in closing if len(REFERENCE.findall(line)) > 1
    )
    if not closing and not part_of:
        errors.append('no "Closes <owner/repo>#<n>" or "Part of <owner/repo>#<n>" line')
    return errors


def heading_above(lines: list[str], number: int) -> int | None:
    """The line number of the nearest "## " heading at or above a line, or None."""
    return next((n for n in range(number, 0, -1) if lines[n - 1].startswith("## ")), None)


def added_changelog_errors(changelog: str, added_lines: list[int], *, has_entry_file: bool) -> list[str]:
    """What is wrong with the lines a pull request adds to the changelog.

    With its entry in a file of its own, the added lines need to hold none.
    """
    lines = changelog.split("\n")
    new_headings = {number for number in added_lines if VERSION_HEADING.match(lines[number - 1])}
    headings = [heading_above(lines, number) for number in added_lines if lines[number - 1].strip()]
    # Only an entry counts, never a heading: editing "## Unreleased" itself adds no entry.
    unreleased = any(
        (heading := heading_above(lines, number)) is not None and lines[heading - 1].strip() == UNRELEASED
        for number in added_lines
        if lines[number - 1].strip() and not MARKDOWN_HEADING.match(lines[number - 1])
    )
    errors = [
        f'{CHANGELOG} adds a line under "{lines[heading - 1].strip()}", which is already released'
        for heading in sorted({heading for heading in headings if heading is not None})
        if lines[heading - 1].strip() != UNRELEASED and heading not in new_headings
    ]
    if not unreleased and not new_headings and not has_entry_file:
        errors.append(f'{CHANGELOG} gains no line under "{UNRELEASED}"')
    return errors


def changelog_errors(
    changelog: str, numbers: dict[str, list[int]], changed_files: list[str], body: str, template: str
) -> list[str]:
    """Numbers holds, by file, the 1-based numbers of the lines the PR adds."""
    has_entry_file = any(ENTRY_FILE.match(path) for path in numbers)
    if added_lines := numbers.get(CHANGELOG):
        return added_changelog_errors(changelog, added_lines, has_entry_file=has_entry_file)
    if has_entry_file:
        return []
    if CHANGELOG in changed_files:
        return [f'{CHANGELOG} changes but gains no line under "{UNRELEASED}"']
    package = [f for f in changed_files if f.startswith("Sources/") or f == "Package.swift"]
    if package:
        return [f"{CHANGELOG} has no entry, and the package changes ({package[0]})"]
    own = author_lines(sections(body).get(DOCS, []), sections(template).get(DOCS, []))
    if not own:
        return [f'{CHANGELOG} has no entry, and "## {DOCS}" doesn\'t say why']
    return []


def credits_a_tool(line: str) -> bool:
    """Whether the line credits an AI or a tool."""
    return any(pattern.search(line) for pattern in ATTRIBUTION)


def credit_errors(where: str, text: str) -> list[str]:
    """Each line of the text that credits a tool, or the wrapped part of a credit.

    A credit can be wrapped over several lines, as in a Markdown paragraph.
    """
    errors = [
        f'{where} credits an AI or tool: "{line.strip()[:80]}"' for line in text.splitlines() if credits_a_tool(line)
    ]
    if errors:
        return errors
    for pattern in ATTRIBUTION:
        match = pattern.search(text)
        if match:
            wrapped = " ".join(match.group(0).split())
            return [f'{where} credits an AI or tool over several lines: "{wrapped[:80]}"']
    return []


def added_blocks(lines: Sequence[str], numbers: Sequence[int]) -> list[str]:
    """The added lines joined into blocks of consecutive lines.

    A credit wrapped over two added lines is seen whole, while lines from separate hunks are never
    joined. Without numbers, the lines count as one block.
    """
    if not numbers:
        return ["\n".join(lines)] if lines else []
    blocks = []
    block = []
    # The block is still empty at the first line, so the first number never ends one.
    previous = numbers[0]
    for number, line in zip(numbers, lines, strict=True):
        if block and number != previous + 1:
            blocks.append("\n".join(block))
            block = []
        block.append(line)
        previous = number
    if block:
        blocks.append("\n".join(block))
    return blocks


def attribution_errors(
    title: str,
    body: str,
    commit_messages: list[str],
    added: Mapping[str, Sequence[str]],
    added_numbers: Mapping[str, Sequence[int]] | None = None,
) -> list[str]:
    """The attribution errors in a pull request's text and added lines.

    `added` maps each changed file to its added lines, and `added_numbers` maps it to their line
    numbers.
    """
    errors = []
    if credits_a_tool(title):
        errors.append(f'the title credits an AI or tool: "{title.strip()[:80]}"')
    errors += credit_errors("the body", body)
    for message in commit_messages:
        errors += credit_errors("a commit message", message)
    for path, lines in added.items():
        if path in PATTERN_FILES:
            continue
        numbers = (added_numbers or {}).get(path, [])
        checks_credits = path not in CREDIT_PATTERN_FILES
        if checks_credits and any(credits_a_tool(block) for block in added_blocks(lines, numbers)):
            errors.append(f"{path} adds AI or tool attribution")
    return sorted(set(errors))


def private_reference_errors(added: Mapping[str, Sequence[str]]) -> list[str]:
    """Each changed file whose added lines cite a private planning issue, repo or decision."""
    return [
        f"{path} adds a private planning or decision reference"
        for path, lines in added.items()
        if path not in PATTERN_FILES and any(pattern.search(line) for line in lines for pattern in PRIVATE_REFS)
    ]


def branch_errors(branch: str) -> list[str]:
    """Returns why the branch's name doesn't follow the rule, or nothing when it does."""
    advice = "Push the work to a branch with a correct name and open the pull request from it."
    if TOOL_BRANCH.match(branch):
        reason = "starts with a tool's own prefix, and the type names the kind of work, such as feature or fix"
        return [f"'{branch}' {reason}. {advice}"]
    if not BRANCH_NAME.fullmatch(branch):
        form = "<type>/<issue number>-<plain words>, such as fix/462-wishlist-child-flow"
        return [f"'{branch}' doesn't follow {form}. The type is one lowercase word for the kind of work. {advice}"]
    return []


def title_purpose(title: str) -> str | None:
    """Returns the purpose a title starts with, or None when it starts with no known purpose.

    The purpose of "[Fix] Stop the clock hop" is "Fix".
    """
    match = TITLE_PREFIX.match(title)
    if match and match.group(1) in PURPOSE_LABELS:
        return match.group(1)
    return None


def title_errors(title: str, *, with_area: bool = True) -> list[str]:
    """Returns why the title doesn't start with a known purpose and an area, or nothing."""
    if title_purpose(title):
        return area_errors(title) if with_area else []
    purposes = ", ".join(PURPOSE_LABELS)
    match = TITLE_PREFIX.match(title)
    if match:
        return [f'"[{match.group(1)}]" isn\'t a purpose; the purposes are {purposes}']
    example = TITLE_EXAMPLE if with_area else PLAIN_TITLE_EXAMPLE
    return [f'the title doesn\'t start with "[Purpose] ", such as "{example}"; the purposes are {purposes}']


def area_errors(title: str) -> list[str]:
    """Returns why the area after a known purpose is missing or malformed, or nothing."""
    match = TITLE_AREA.match(title)
    if not match:
        return [f'after the purpose, name the area in brackets and one space, such as "{TITLE_EXAMPLE}"']
    area = match.group(1)
    starts_well = area[:1].isupper() or area[:1].isdigit()
    if area != area.strip() or not starts_well:
        return [f'"[{area}]" isn\'t an area; start it with a capital letter or a digit, with no space at its ends']
    return []


def commit_errors(commits: list[tuple[str, int]]) -> list[str]:
    """Returns why each commit fails the story rule.

    Args:
        commits: (subject, number of parents) pairs, one per commit the pull request adds.
    """
    errors = []
    for subject, parents in commits:
        if parents > 1:
            errors.append(f'"{subject[:80]}" is a merge commit; the pull request merges as it is, so drop it')
        elif AUTOSQUASH.match(subject) or CHORE_SUBJECT.match(subject):
            errors.append(f'"{subject[:80]}" doesn\'t say why; reword it to say what it changes and why')
    return errors


def type_label(title: str) -> str:
    """Returns the type label the title's purpose names, or "" when it names no known one."""
    purpose = title_purpose(title)
    return PURPOSE_LABELS[purpose] if purpose else ""


def unpublished_text_errors(changed: list[str]) -> list[str]:
    """The changed files under the text folder, which never merge."""
    return [
        f"{path} is text to publish, which never merges; remove it from the branch"
        for path in changed
        if path.startswith(TEXT_FOLDER)
    ]


GIT = shutil.which("git") or "git"


def git(*args: str) -> str:
    """Runs git with every path taken literally.

    The output is decoded without newline translation, so a carriage return inside a line stays in
    that line.
    """
    # The arguments are this script's own, plus commit ids from the pull request event.
    output = subprocess.run([GIT, "--literal-pathspecs", *args], check=True, capture_output=True).stdout
    return output.decode("utf-8", "replace")


def base_file(base: str, path: str) -> str | None:
    """The file at path in the base commit, or None when the base commit has no such file.

    Raises:
        subprocess.CalledProcessError: git can't read the base commit or its trees, so a failed read
            is never taken for a missing file.
    """
    # A tree listing that succeeds and names nothing is the only proof the file is missing; a
    # listing that fails, such as for a tree git doesn't have, raises.
    if not git("ls-tree", "--name-only", base, "--", path).strip():
        return None
    return git("show", f"{base}:{path}")


def base_or_checkout(base: str, path: str) -> str:
    """The file at path in the base commit, or the checkout's copy when the base has none.

    A pull request can't turn off a rule it breaks: only a base that has no such file yet, as when
    a repository first adds it, reads the pull request's. A failed read of the base raises.
    """
    text = base_file(base, path)
    if text is None:
        text = Path(path).read_text(encoding="utf-8")
    return text


def added_lines(patch: str) -> list[tuple[int, str]]:
    """The lines a -U0 patch of one file adds, each with its line number in the new file.

    Lines inside a hunk are content, even when they look like a header, so the hunk's own
    counts decide where it ends.
    """
    added = []
    number = 0
    old_left = new_left = 0
    # Only a line feed ends a patch line; other separators are part of the content.
    for line in patch.split("\n"):
        if old_left == 0 and new_left == 0:
            hunk = re.match(r"@@ -\d+(?:,(\d+))? \+(\d+)(?:,(\d+))? @@", line)
            if hunk:
                old_left = int(hunk.group(1) or 1)
                number = int(hunk.group(2))
                new_left = int(hunk.group(3) or 1)
            continue
        if line.startswith("+"):
            added.append((number, line[1:]))
            number += 1
            new_left -= 1
        elif line.startswith("-"):
            old_left -= 1
    return added


def added_by_file(base: str, head: str, changed: list[str]) -> tuple[dict[str, list[str]], dict[str, list[int]]]:
    """Maps each changed file to its added lines and their numbers.

    Names come from git's NUL-separated list, so no quoted name is lost.
    """
    added = {}
    added_numbers = {}
    for path in changed:
        patch = git("diff", "--unified=0", "--no-color", f"{base}...{head}", "--", path)
        lines = added_lines(patch)
        if lines:
            added_numbers[path] = [number for number, _ in lines]
            added[path] = [text for _, text in lines]
    return added, added_numbers


def body_checks(rules: Rules, base: str, head: str, changed: list[str], numbers: dict[str, list[int]]) -> Checks:
    """Returns the errors of each rule on the pull request's body the repository leaves on."""
    body = os.environ.get("PR_BODY", "")
    template = base_or_checkout(base, TEMPLATE) if rules.template else ""
    checks: Checks = {}
    if rules.template:
        checks["PR template filled in"] = template_errors(body, template, rules)
    if rules.one_issue:
        checks["One issue per PR"] = issue_errors(body)
    if rules.changelog:
        changelog = git("show", f"{head}:{CHANGELOG}") if CHANGELOG in changed else ""
        checks["CHANGELOG under Unreleased"] = changelog_errors(changelog, numbers, changed, body, template)
    return checks


def commits_between(base: str, head: str) -> list[tuple[str, int]]:
    """Returns the subject and the number of parents of each commit the pull request adds."""
    log = git("log", "--format=%P%x1f%s%x00", f"{base}..{head}")
    return [
        (subject, len(parents.split()))
        for record in log.split("\0")
        if record.strip()
        for parents, subject in [record.strip("\n").split("\x1f", 1)]
    ]


def run() -> int:
    """Checks the pull request the environment describes; returns the exit status."""
    author = os.environ.get("PR_AUTHOR", "")
    head_ref = os.environ.get("HEAD_REF", "")
    if author == "dependabot[bot]" and head_ref.startswith("dependabot/"):
        print("Opened by Dependabot from its own branch, which carries no template.")
        return 0
    base = os.environ["BASE_SHA"]
    head = os.environ["HEAD_SHA"]
    # The base's settings and template, so a pull request can't turn off a rule it breaks.
    rules = parse_rules(base_or_checkout(base, SETTINGS))
    changed = [f for f in git("diff", "--name-only", "-z", f"{base}...{head}").split("\0") if f]
    added, numbers = added_by_file(base, head, changed)
    messages = git("log", "--format=%B%x00", f"{base}..{head}").split("\0")
    title = os.environ.get("PR_TITLE", "")
    checks = body_checks(rules, base, head, changed, numbers)
    checks["No attribution"] = attribution_errors(title, os.environ.get("PR_BODY", ""), messages, added, numbers)
    checks["Branch name"] = branch_errors(head_ref)
    checks["No text to publish"] = unpublished_text_errors(changed)
    if rules.private_references:
        checks["No private references"] = private_reference_errors(added)
    if rules.title_purpose:
        name = "Title starts with its purpose and area" if rules.title_area else "Title starts with its purpose"
        checks[name] = title_errors(title, with_area=rules.title_area)
    if rules.commit_story:
        checks["Commits tell the story"] = commit_errors(commits_between(base, head))
    return report_checks(checks)


def report_checks(checks: Checks) -> int:
    """Prints each rule's errors, or that it passes; returns the exit status."""
    failed = False
    for name, errors in checks.items():
        if errors:
            failed = True
            for error in errors:
                print(f"::error title={name}::{error}", file=sys.stderr)
        else:
            print(f"{name}: passes")
    if failed:
        print(
            "Fix the title, the body or the branch, as the lines above ask. Editing the title or the body reruns this.",
            file=sys.stderr,
        )
    return 1 if failed else 0


SAMPLE_TEMPLATE = """<!-- Fill in every section. -->

Closes <owner/repo>#<issue>

## What changed and why

<!-- Each change and why. -->

## Merge method

<!-- Squash or merge commit. Never rebase. -->

## Tests

- [ ] Each test names its promise

## Docs and CHANGELOG

- [ ] `CHANGELOG.md` updated under **Unreleased**, or no entry because ...

## Checklist

- [ ] Code follows the shared rules
"""

FILLED = """Closes owner/repo#12
Part of owner/repo#10

## What changed and why

Adds a check, because nothing held the merge.

## Merge method

Squash, because it has one purpose.

## Tests

- [x] Each test names its promise
The new case pins that an empty body fails.

## Docs and CHANGELOG

- [x] `CHANGELOG.md` updated under **Unreleased**, or no entry because ...

## Checklist

- [x] Code follows the shared rules
"""

# The private reference samples are built in pieces, so this file doesn't match them itself.
PLANNING_ISSUE = "planning" + " #12"
PLANNING_REPO = "Waypoint-" + "planning"
DECISION = "decision" + " 0012"
# The attribution samples are built in pieces too, so the file adds no attribution itself.
CLAUDE_CODE = "Claude" + " Code"
CLAUDE_AI = "https://claude" + ".ai"
FOOTER = "_Generated " + f"by [{CLAUDE_CODE}]({CLAUDE_AI}/code)_"
ROBOT_FOOTER = "🤖 Generated " + f"with [{CLAUDE_CODE}](https://claude.com/claude-code)"
COPILOT = "Generated " + "by GitHub Copilot"
TRAILER = "Co-Authored-" + "By: Claude <noreply@anthropic.com>"
ANTHROPIC_TRAILER = "Co-authored-" + "by: someone <noreply@anthropic.com>"
SESSION = "Claude-" + "Session: x"
INDENTED_SESSION = "  Claude-" + "Session: x"
SESSION_LINK = f"See {CLAUDE_AI}/code/session_01ABC"
PROJECT_LINK = f"[project thread]({CLAUDE_AI}/code/project/chan_01?thread=cmsg_01)"
REQUESTED_BY = f"_Requested by **Someone** · {PROJECT_LINK}_"
CREDIT_COMMENT = "<!-- claude-projects-" + 'attribution: {"github_login":"someone"} -->'
ARTIFACT_LINK = f"{CLAUDE_AI}/code/artifact/abc"
SHARE_LINK = f"{CLAUDE_AI}/share/abc"
ROOT_LINK = f"See {CLAUDE_AI}."
SUBDOMAIN_LINK = "See https://www.claude" + ".ai"
LONGER_HOST = "See https://claude" + ".ai.example.com/docs and https://notclaude" + ".ai/x"
HYPHENATED_HOST = "See https://not-claude" + ".ai/docs and docs.not-claude" + ".ai/x"
BARE_SUBDOMAIN_PATH = "See www.claude" + ".ai/x"
SCHEME_RELATIVE_LINK = "See [session](//claude" + ".ai/code/session_01ABC)"
DOUBLE_SLASH_PATH = "See [docs](https://example.com//claude" + ".ai/docs)"
PATH_PARAMETER_DOUBLE_SLASH = "See https://example.com/docs;//claude" + ".ai/help"
QUERY_ADDRESS = "Mail https://example.com?contact=reader@claude" + ".ai or https://example.com#reader@claude" + ".ai"
USER_INFO_LINK = "See https://reader@claude" + ".ai"
OTHER_HOST_USER_INFO = "See https://claude" + ".ai@example.com/docs"
OTHER_HOST_PATH = "See https://example.com/claude" + ".ai/docs and example.com/www.claude" + ".ai/x"
WRITTEN_WITH = "Written " + f"with {CLAUDE_CODE}"
MADE_USING = "Made " + "using ChatGPT"
WRAPPED_CREDIT = "Written " + "with\nClaude Code"
WRAPPED_LINES = WRAPPED_CREDIT.split("\n")
PLAIN_LINES = {"a.md": ["Plan the route, then decide.", "Made with care by hand."]}
TOOL_AS_WORD_PART = "Made with cursors instead of arrays."
EMPHASIZED_CREDIT = "_Made " + "using ChatGPT_"
EMPHASIZED_TOOL = "Made " + "with _ChatGPT_"
EMPHASIZED_VERB = "**Written** " + f"with {CLAUDE_CODE}"

CHANGELOG_SAMPLE = """# Changelog

## Unreleased

### Added

- New thing.

## 1.0.0 - 2026-11-26

- Old thing.
"""


# A self-check case: (name, the errors found, how many are expected).
type Case = tuple[str, list[str], int]


# A repository's settings with every rule on, and one with the switches off and only "What changed
# and why" held to the author's own text.
ALL_RULES = Rules((WHAT, MERGE, TESTS), merge_method=True, title_purpose=True, commit_story=True)
FEW_RULES = Rules((WHAT,), merge_method=False, title_purpose=False, commit_story=False)
SAMPLE_SETTINGS = """# Which rules are on.
author_text_sections = ["What changed and why", "Merge method", "Tests"]
merge_method = true
title_purpose = true
commit_story = true
"""
# A planning repository's: no template, no changelog, and planning references are its own.
PLAIN_SETTINGS = """author_text_sections = []
merge_method = false
title_purpose = true
title_area = false
commit_story = false
template = false
one_issue = false
changelog = false
private_references = false
"""


def template_cases() -> list[Case]:
    """The template and one-issue cases."""
    return [
        ("a filled-in body passes the template", template_errors(FILLED, SAMPLE_TEMPLATE, ALL_RULES), 0),
        ("the bare template fails", template_errors(SAMPLE_TEMPLATE, SAMPLE_TEMPLATE, ALL_RULES), 3),
        ("fewer own-text sections fail less", template_errors(SAMPLE_TEMPLATE, SAMPLE_TEMPLATE, FEW_RULES), 1),
        (
            "a missing section fails",
            template_errors(FILLED.replace("## Checklist", "## Notes"), SAMPLE_TEMPLATE, ALL_RULES),
            1,
        ),
        (
            "a rebase merge fails",
            template_errors(FILLED.replace("Squash, because", "Rebase, because"), SAMPLE_TEMPLATE, ALL_RULES),
            1,
        ),
        (
            "a rebase merge passes with merge_method off",
            template_errors(FILLED.replace("Squash, because", "Rebase, because"), SAMPLE_TEMPLATE, FEW_RULES),
            0,
        ),
        ("one Closes and a Part of pass", issue_errors(FILLED), 0),
        ("Part of alone passes", issue_errors("Part of #3\n"), 0),
        ("two closing lines fail", issue_errors("Closes #1\nFixes #2\n"), 1),
        ("one line closing two issues fails", issue_errors("Closes #1, closes #2\n"), 1),
        ("the template's placeholder fails", issue_errors(SAMPLE_TEMPLATE), 1),
    ]


def changelog_entry_cases() -> list[Case]:
    """The CHANGELOG cases about where an added entry sits."""
    return [
        (
            "a line under Unreleased passes",
            changelog_errors(CHANGELOG_SAMPLE, {CHANGELOG: [7]}, [CHANGELOG], FILLED, SAMPLE_TEMPLATE),
            0,
        ),
        (
            "a line under a released version fails",
            changelog_errors(CHANGELOG_SAMPLE, {CHANGELOG: [11]}, [CHANGELOG], FILLED, SAMPLE_TEMPLATE),
            2,
        ),
        (
            "an entry that starts with an issue number passes",
            changelog_errors(
                CHANGELOG_SAMPLE.replace("- New thing.", "#12: New thing."),
                {CHANGELOG: [7]},
                [CHANGELOG],
                FILLED,
                SAMPLE_TEMPLATE,
            ),
            0,
        ),
    ]


def changelog_release_heading_cases() -> list[Case]:
    """The CHANGELOG cases about a new release heading."""
    return [
        (
            "a release heading passes",
            changelog_errors(
                CHANGELOG_SAMPLE.replace("## Unreleased", "## 1.1.0 - 2026-12-01"),
                {CHANGELOG: [3, 7]},
                [CHANGELOG],
                FILLED,
                SAMPLE_TEMPLATE,
            ),
            0,
        ),
        (
            "a heading that isn't a version doesn't pass as a release",
            changelog_errors(
                CHANGELOG_SAMPLE.replace("### Added", "## Notes"),
                {CHANGELOG: [5]},
                [CHANGELOG],
                FILLED,
                SAMPLE_TEMPLATE,
            ),
            2,
        ),
    ]


def changelog_heading_cases() -> list[Case]:
    """The CHANGELOG cases about editing a heading."""
    return [
        (
            "an edited Unreleased heading alone fails",
            changelog_errors(CHANGELOG_SAMPLE, {CHANGELOG: [3, 5]}, [CHANGELOG], FILLED, SAMPLE_TEMPLATE),
            1,
        ),
        (
            "an edited title with an entry passes",
            changelog_errors(CHANGELOG_SAMPLE, {CHANGELOG: [1, 7]}, [CHANGELOG], FILLED, SAMPLE_TEMPLATE),
            0,
        ),
        (
            "an indented heading alone fails",
            changelog_errors(
                CHANGELOG_SAMPLE.replace("### Added", " ### Added"),
                {CHANGELOG: [5]},
                [CHANGELOG],
                FILLED,
                SAMPLE_TEMPLATE,
            ),
            1,
        ),
    ]


def changelog_file_cases() -> list[Case]:
    """The CHANGELOG cases about an entry file of the pull request's own."""

    def errors(numbers: dict[str, list[int]], *more: str) -> list[str]:
        return changelog_errors(CHANGELOG_SAMPLE, numbers, [*numbers, *more], FILLED, SAMPLE_TEMPLATE)

    return [
        ("an entry file passes", errors({"changelog/12-new-thing.md": [1, 3]}, "Sources/A.swift"), 0),
        ("so does one beside an edit of the title", errors({"changelog/12-new-thing.md": [1], CHANGELOG: [1]}), 0),
        ("a deleted entry file is no entry", errors({}, "changelog/12-new-thing.md", "Sources/A.swift"), 1),
        ("a name join-changelog.py refuses is no entry", errors({"changelog/12-new-.md": [1]}, "Sources/A.swift"), 1),
        ("the folder's README is no entry", errors({"changelog/README.md": [1]}, "Sources/A.swift"), 1),
        (
            "an entry file doesn't cover a line under a released version",
            errors({"changelog/12-new-thing.md": [1], CHANGELOG: [11]}),
            1,
        ),
    ]


def changelog_without_entry_cases() -> list[Case]:
    """The CHANGELOG cases where the pull request adds no entry."""
    return [
        (
            "no entry with a package change fails",
            changelog_errors("", {}, ["Sources/A.swift"], FILLED, SAMPLE_TEMPLATE),
            1,
        ),
        (
            "a changelog that only loses lines fails",
            changelog_errors(CHANGELOG_SAMPLE, {}, [CHANGELOG], FILLED, SAMPLE_TEMPLATE),
            1,
        ),
        (
            "no entry and no reason fails",
            changelog_errors("", {}, ["scripts/a.sh"], FILLED, SAMPLE_TEMPLATE),
            1,
        ),
        (
            "no entry with a reason passes",
            changelog_errors(
                "",
                {},
                ["scripts/a.sh"],
                FILLED.replace("## Checklist", "No entry: CI only.\n\n## Checklist"),
                SAMPLE_TEMPLATE,
            ),
            0,
        ),
    ]


def body_attribution_cases() -> list[Case]:
    """Each credit form in the body, and the credit lines at its top."""
    in_body = [
        ("a footer", FOOTER),
        ("a robot footer", ROBOT_FOOTER),
        ("a vendor-first footer", COPILOT),
        ("a session link", SESSION_LINK),
        ("a project link", PROJECT_LINK),
        ("a Requested by credit line", REQUESTED_BY),
        ("the hidden credit comment", CREDIT_COMMENT),
        ("an artifact link", ARTIFACT_LINK),
        ("a share link", SHARE_LINK),
        ("a site root link", ROOT_LINK),
        ("a subdomain link", SUBDOMAIN_LINK),
        ("a written-with line", WRITTEN_WITH),
        ("a made-using line", MADE_USING),
    ]
    cases = [
        ("a plain body passes", attribution_errors("Add a check", FILLED, ["Add a check"], {}), 0),
    ]
    cases += [
        (
            f"{name} in the body fails",
            attribution_errors("", FILLED + f"\n{line}\n", [], {}),
            1,
        )
        for name, line in in_body
    ]
    cases += [
        (
            "the credit lines at the top of a body fail",
            attribution_errors("", f"{CREDIT_COMMENT}\n{REQUESTED_BY}\n\n{FILLED}", [], {}),
            2,
        ),
    ]
    return cases


def title_and_host_cases() -> list[Case]:
    """Credit in the title, and which host names count as the site."""
    return [
        ("a credit in the title fails", attribution_errors(WRITTEN_WITH, "", [], {}), 1),
        ("a link in the title fails", attribution_errors(SESSION_LINK, "", [], {}), 1),
        ("a longer host name passes", attribution_errors(LONGER_HOST, LONGER_HOST, [], {}), 0),
        (
            "a credit wrapped over two lines fails",
            attribution_errors("", WRAPPED_CREDIT, [], {}),
            1,
        ),
        (
            "a credit wrapped in a commit fails",
            attribution_errors("", "", [f"Fix\n\n{WRAPPED_CREDIT}"], {}),
            1,
        ),
        (
            "a tool name inside a longer word passes",
            attribution_errors(TOOL_AS_WORD_PART, TOOL_AS_WORD_PART, [TOOL_AS_WORD_PART], {}),
            0,
        ),
        ("a credit in emphasis fails", attribution_errors(EMPHASIZED_CREDIT, "", [], {}), 1),
        ("a tool name in emphasis fails", attribution_errors(EMPHASIZED_TOOL, "", [], {}), 1),
        ("a verb in emphasis fails", attribution_errors(EMPHASIZED_VERB, "", [], {}), 1),
        ("a hyphenated host name passes", attribution_errors(HYPHENATED_HOST, "", [], {}), 0),
        ("a subdomain path fails", attribution_errors(BARE_SUBDOMAIN_PATH, "", [], {}), 1),
        ("a link with no scheme fails", attribution_errors(SCHEME_RELATIVE_LINK, "", [], {}), 1),
        ("a // in another link's path passes", attribution_errors(DOUBLE_SLASH_PATH, "", [], {}), 0),
        (
            "a // after a path parameter in another link passes",
            attribution_errors(PATH_PARAMETER_DOUBLE_SLASH, "", [], {}),
            0,
        ),
        ("an address in another link's query passes", attribution_errors(QUERY_ADDRESS, "", [], {}), 0),
        ("a link with user information fails", attribution_errors(USER_INFO_LINK, "", [], {}), 1),
        (
            "user information naming the site passes",
            attribution_errors(OTHER_HOST_USER_INFO, "", [], {}),
            0,
        ),
        ("a path naming the site on another host passes", attribution_errors(OTHER_HOST_PATH, "", [], {}), 0),
    ]


def commit_attribution_cases() -> list[Case]:
    """Credit in commit messages."""
    return [
        (
            "a co-author trailer fails",
            attribution_errors("", "", [f"Fix\n\n{TRAILER}"], {}),
            1,
        ),
        (
            "an anthropic co-author fails",
            attribution_errors("", "", [f"Fix\n\n{ANTHROPIC_TRAILER}"], {}),
            1,
        ),
        ("a session line fails", attribution_errors("", "", [f"Fix\n\n{SESSION}"], {}), 1),
        (
            "an indented session line fails",
            attribution_errors("", "", [f"Fix\n\n{INDENTED_SESSION}"], {}),
            1,
        ),
        (
            "a link in a commit fails",
            attribution_errors("", "", [f"Fix\n\n{SESSION_LINK}"], {}),
            1,
        ),
    ]


RULES_CHECK = ".coderabbit/pre-merge-checks/no-attribution.md"


def added_line_cases() -> list[Case]:
    """Credit in the lines a pull request adds."""
    return [
        (
            "a footer in a file fails",
            attribution_errors("", "", [], {"README.md": [FOOTER]}),
            1,
        ),
        (
            "a project link in a file fails",
            attribution_errors("", "", [], {"docs/notes.md": [PROJECT_LINK]}),
            1,
        ),
        (
            "a credit wrapped over two added lines fails",
            attribution_errors("", "", [], {"README.md": WRAPPED_LINES}, {"README.md": [4, 5]}),
            1,
        ),
        (
            "a credit split across two hunks passes",
            attribution_errors("", "", [], {"README.md": WRAPPED_LINES}, {"README.md": [4, 9]}),
            0,
        ),
        (
            "this file's own patterns pass",
            attribution_errors("", "", [], {"scripts/check-pr-rules.py": [FOOTER]}),
            0,
        ),
        (
            "CodeRabbit's attribution check may name a credit line",
            attribution_errors("", "", [], {RULES_CHECK: [FOOTER]}),
            0,
        ),
        (
            "CodeRabbit's attribution check still can't cite a planning issue",
            private_reference_errors({RULES_CHECK: [f"See {PLANNING_ISSUE}."]}),
            1,
        ),
    ]


def private_reference_cases() -> list[Case]:
    """Private planning references in added lines, and plain text that passes."""
    return [
        (
            "a planning reference in a file fails",
            private_reference_errors({"README.md": [f"See {PLANNING_ISSUE}."]}),
            1,
        ),
        (
            "a planning repo name in a file fails",
            private_reference_errors({"a.swift": [f"// in {PLANNING_REPO}"]}),
            1,
        ),
        (
            "a numbered decision in a file fails",
            private_reference_errors({"a.md": [f"As {DECISION} says."]}),
            1,
        ),
        (
            "this file's own reference patterns pass",
            private_reference_errors({"scripts/check-pr-rules.py": [f"See {PLANNING_ISSUE}."]}),
            0,
        ),
        (
            "plain text passes",
            attribution_errors("Plan the release", "", ["Add a plan"], PLAIN_LINES)
            + private_reference_errors(PLAIN_LINES),
            0,
        ),
    ]


def patch_cases() -> list[Case]:
    """How a patch's added lines are read."""
    cases = []
    patch = "--- a/n.md\n+++ b/n.md\n@@ -0,0 +1,2 @@\n+++ looks like a header\n+second\n"
    for name, separator in (("a line separator", "\u2028"), ("a carriage return", "\r")):
        odd = f"--- a/n.md\n+++ b/n.md\n@@ -0,0 +1,2 @@\n+one{separator}two\n+filler\n"
        cases.append(
            (
                f"an added line holding {name} stays one line",
                [] if added_lines(odd) == [(1, f"one{separator}two"), (2, "filler")] else ["x"],
                0,
            )
        )
    cases.append(
        (
            "an added line that looks like a header is still content",
            [] if added_lines(patch) == [(1, "++ looks like a header"), (2, "second")] else ["x"],
            0,
        )
    )
    return cases


def unpublished_text_cases() -> list[Case]:
    """The text folder never merges."""
    return [
        (
            "a text file to publish fails",
            unpublished_text_errors([".github/text-to-publish/pull-request.md", "README.md"]),
            1,
        ),
        (
            "a file merely named text-to-publish elsewhere passes",
            unpublished_text_errors(["docs/text-to-publish/notes.md"]),
            0,
        ),
    ]


def title_cases() -> list[Case]:
    """A title starts with a known purpose and an area, each bracketed, and names its label."""
    return [
        ("a title with a purpose and an area passes", title_errors(TITLE_EXAMPLE), 0),
        (
            "every purpose passes",
            [purpose for purpose in PURPOSE_LABELS if title_errors(f"[{purpose}] [Area] Work")],
            0,
        ),
        ("an area of several words passes", title_errors("[Fix] [Media Preview] Keep the zoom"), 0),
        ("an area starting with a digit passes", title_errors("[Release] [2026] Ship the year"), 0),
        ("a title without a purpose fails", title_errors("Stop the clock hop"), 1),
        ("an empty title fails", title_errors(""), 1),
        ("an unknown purpose fails", title_errors("[Bugfix] [Clock] Stop the hop"), 1),
        ("a purpose in another case fails", title_errors("[fix] [Clock] Stop the hop"), 1),
        ("a purpose with no space after it fails", title_errors("[Fix][Clock] Stop the hop"), 1),
        ("a purpose with two spaces after it fails", title_errors("[Fix]  [Clock] Stop the hop"), 1),
        ("a purpose with no text after it fails", title_errors("[Fix] "), 1),
        ("a purpose later in the title fails", title_errors("Stop the clock hop [Fix]"), 1),
        ("a title without an area fails", title_errors("[Fix] Stop the clock hop"), 1),
        ("an area with nothing after it fails", title_errors("[Fix] [Clock] "), 1),
        ("an area with no space after it fails", title_errors("[Fix] [Clock]Stop the hop"), 1),
        ("an area holding an opening bracket fails", title_errors("[Fix] [Clock [Display] Stop the hop"), 1),
        ("an empty area fails", title_errors("[Fix] [] Stop the hop"), 1),
        ("a lowercase area fails", title_errors("[Fix] [clock] Stop the hop"), 1),
        ("an area with a space at its end fails", title_errors("[Fix] [Clock ] Stop the hop"), 1),
        (
            "a title without an area passes where the area is off",
            title_errors("[Fix] Stop the clock hop", with_area=False),
            0,
        ),
        ("one with an area passes there too", title_errors(TITLE_EXAMPLE, with_area=False), 0),
        ("one without a purpose still fails there", title_errors("Stop the clock hop", with_area=False), 1),
        ("a purpose names its label", [] if type_label("[CI] Run the checks") == "ci" else ["ci"], 0),
        ("an unknown purpose names no label", [] if type_label("[Bugfix] Stop it") == "" else ["none"], 0),
    ]


def branch_cases() -> list[Case]:
    """A branch names its kind of work, its issue and what it does, and no tool."""
    good = ("fix/462-wishlist-child-flow", "ci/7-runner", "spike/31-a1-b2")
    bad = (
        "fix/wishlist-child-flow",
        "fix/462",
        "fix/462-",
        "fix/462-Wishlist",
        "fix/462-wishlist--flow",
        "fix/462-wishlist-",
        "fix/462-3d-view",
        "fix2/462-wishlist",
        "Fix/462-wishlist",
        "fix/462-wishlist/child",
        "fix/462-wishlist\n",
        "main",
        "",
    )
    tools = ("claude/462-wishlist", "codex/462-wishlist", "copilot/462-wishlist", "dependabot/462-wishlist")
    return [
        ("a branch named by the rule passes", [name for name in good if branch_errors(name)], 0),
        ("any other form fails", [name for name in bad if not branch_errors(name)], 0),
        ("a tool's prefix fails, whatever follows it", [name for name in tools if not branch_errors(name)], 0),
        (
            "and is named as the reason",
            [name for name in tools if "tool's own prefix" not in "".join(branch_errors(name))],
            0,
        ),
    ]


def commit_cases() -> list[Case]:
    """Each commit says why, and the branch holds no merge."""
    plain = ("Check the commits of a pull request", 1)
    chores = [
        "fixup! Check the commits",
        "squash! Check the commits",
        "amend! Check the commits",
        "WIP",
        "wip.",
        "Address review",
        "Address review comments",
        "Addressed the feedback",
        "Fix review findings",
        "Review fixes",
        "Apply suggestions from code review",
    ]
    return [
        ("a commit that says why passes", commit_errors([plain]), 0),
        ("every chore subject fails", commit_errors([(subject, 1) for subject in chores]), len(chores)),
        ("a merge commit fails", commit_errors([plain, ("Merge branch 'main' into fix/1-x", 2)]), 1),
        (
            "a subject that only starts like a chore passes",
            commit_errors([("Address review threads before the merge queue reads them", 1)]),
            0,
        ),
        ("a subject naming WIP later passes", commit_errors([("Drop the WIP label check", 1)]), 0),
    ]


def settings_errors(text: str, expected: Rules | None) -> list[str]:
    """Returns a problem when the settings text doesn't read as expected; None expects a refusal."""
    try:
        found = parse_rules(text)
    except (ValueError, tomllib.TOMLDecodeError) as error:
        return [] if expected is None else [f"refused: {error}"]
    return [] if found == expected else [f"read as {found}"]


def settings_cases() -> list[Case]:
    """The settings file is read whole, and a wrong one is refused."""
    cases = [
        ("the sample settings are read", settings_errors(SAMPLE_SETTINGS, ALL_RULES), 0),
        ("an unknown key is refused", settings_errors(SAMPLE_SETTINGS + "squash = true\n", None), 0),
        ("a missing switch is refused", settings_errors(SAMPLE_SETTINGS.replace("commit_story = true\n", ""), None), 0),
        (
            "a switch that isn't true or false is refused",
            settings_errors(SAMPLE_SETTINGS.replace("= true", '= "yes"'), None),
            0,
        ),
        ("text that isn't TOML is refused", settings_errors("merge_method = ", None), 0),
        (
            "the rules a repository may leave out are read",
            settings_errors(
                PLAIN_SETTINGS,
                Rules(
                    author_text_sections=(),
                    merge_method=False,
                    title_purpose=True,
                    commit_story=False,
                    template=False,
                    one_issue=False,
                    changelog=False,
                    private_references=False,
                    title_area=False,
                ),
            ),
            0,
        ),
        (
            "one that isn't true or false is refused",
            settings_errors(PLAIN_SETTINGS.replace("changelog = false", 'changelog = "no"'), None),
            0,
        ),
        (
            "sections of the author's own without the template are refused",
            settings_errors(PLAIN_SETTINGS.replace("= []", '= ["Tests"]'), None),
            0,
        ),
        (
            "so is a merge method without the template",
            settings_errors(PLAIN_SETTINGS.replace("merge_method = false", "merge_method = true"), None),
            0,
        ),
    ]
    # The repository's own settings, where it has them, must read too.
    if Path(SETTINGS).is_file():
        try:
            parse_rules(Path(SETTINGS).read_text(encoding="utf-8"))
            problem = []
        except (ValueError, tomllib.TOMLDecodeError) as error:
            problem = [str(error)]
        cases.append((f"this repository's {SETTINGS} reads", problem, 0))
    return cases


def base_settings_cases() -> list[Case]:
    """Which copy of a settings file a check reads, in a scratch repository with no network."""
    cases: list[Case] = []
    start = Path.cwd()
    with tempfile.TemporaryDirectory() as folder:
        os.chdir(folder)
        try:
            git("init", "--quiet")
            Path("on-base.toml").write_text("commit_story = true\n", encoding="utf-8")
            git("add", "on-base.toml")
            git(
                "-c",
                "user.name=self-check",
                "-c",
                "user.email=self-check@example.com",
                "-c",
                "commit.gpgsign=false",
                "commit",
                "--quiet",
                "-m",
                "Base",
            )
            base = git("rev-parse", "HEAD").strip()
            Path("on-base.toml").write_text("commit_story = false\n", encoding="utf-8")
            Path("only-in-checkout.toml").write_text("commit_story = false\n", encoding="utf-8")
            read = base_or_checkout(base, "on-base.toml")
            cases.append(("the base's settings win over the checkout's", [] if "true" in read else [read], 0))
            read = base_or_checkout(base, "only-in-checkout.toml")
            cases.append(("a file the base lacks is read from the checkout", [] if "false" in read else [read], 0))
            try:
                base_or_checkout("0" * 40, "on-base.toml")
                problem = ["a base git can't read fell back to the checkout"]
            except subprocess.CalledProcessError:
                problem = []
            cases.append(("a base git can't read fails, never falling back", problem, 0))
        finally:
            os.chdir(start)
    return cases


def scratch_commit(subject: str) -> str:
    """Commits everything in the scratch repository with the given subject; returns its id."""
    git("add", "--all")
    git(
        "-c",
        "user.name=self-check",
        "-c",
        "user.email=self-check@example.com",
        "-c",
        "commit.gpgsign=false",
        "commit",
        "--quiet",
        "-m",
        subject,
    )
    return git("rev-parse", "HEAD").strip()


def story_errors_from_run(base_story: str, checkout_story: str) -> bool:
    """Whether run() reports the story rule for a "WIP" commit in a scratch repository.

    The base commit sets commit_story to base_story, and the pull request sets it to
    checkout_story.
    """
    settings = Path(SETTINGS)
    settings.parent.mkdir(parents=True, exist_ok=True)
    Path(TEMPLATE).write_text(SAMPLE_TEMPLATE, encoding="utf-8")
    settings.write_text(SAMPLE_SETTINGS.replace("commit_story = true", base_story), encoding="utf-8")
    base = scratch_commit("Add the settings")
    settings.write_text(SAMPLE_SETTINGS.replace("commit_story = true", checkout_story), encoding="utf-8")
    head = scratch_commit("WIP")
    event = {"BASE_SHA": base, "HEAD_SHA": head, "PR_BODY": "", "PR_TITLE": "", "PR_AUTHOR": "", "HEAD_REF": ""}
    report = io.StringIO()
    with patch.dict(os.environ, event), contextlib.redirect_stderr(report), contextlib.redirect_stdout(io.StringIO()):
        run()
    return "title=Commits tell the story" in report.getvalue()


def reported_by_run(settings: str, body: str, branch: str) -> str:
    """Returns what run() reports in a scratch repository with the settings and no template.

    Its one commit beside the base adds a file under Sources/ that cites a planning issue.
    """
    Path(SETTINGS).parent.mkdir(parents=True, exist_ok=True)
    Path(SETTINGS).write_text(settings, encoding="utf-8")
    if "template = false" not in settings:
        Path(TEMPLATE).write_text(SAMPLE_TEMPLATE, encoding="utf-8")
    base = scratch_commit("Add the settings")
    Path("Sources").mkdir()
    Path("Sources/notes.md").write_text(f"See {PLANNING_ISSUE}.\n", encoding="utf-8")
    head = scratch_commit("Add the notes")
    event = {"BASE_SHA": base, "HEAD_SHA": head, "PR_AUTHOR": "", "HEAD_REF": branch}
    event |= {"PR_TITLE": PLAIN_TITLE_EXAMPLE, "PR_BODY": body}
    report = io.StringIO()
    with patch.dict(os.environ, event), contextlib.redirect_stderr(report), contextlib.redirect_stdout(io.StringIO()):
        status = run()
    return f"{status}\n{report.getvalue()}"


def run_rule_cases() -> list[Case]:
    """Which rules run() itself checks, in scratch repositories with no network."""
    optional = {
        "PR template filled in",
        "One issue per PR",
        "CHANGELOG under Unreleased",
        "No private references",
        "Title starts with its purpose and area",
    }
    branch = "fix/12-clock-hop"
    cases: list[Case] = []
    start = Path.cwd()
    for name, settings, body, head_ref, expected in (
        ("run() checks every rule the settings leave on", SAMPLE_SETTINGS, "", branch, optional),
        ("run() leaves out the rules the settings turn off", PLAIN_SETTINGS, "", branch, set()),
        ("run() checks the branch name everywhere", PLAIN_SETTINGS, "", "claude/clock", {"Branch name"}),
        ("run() checks attribution everywhere", PLAIN_SETTINGS, FOOTER, branch, {"No attribution"}),
    ):
        with tempfile.TemporaryDirectory() as folder:
            os.chdir(folder)
            try:
                git("init", "--quiet")
                report = reported_by_run(settings, body, head_ref)
            finally:
                os.chdir(start)
        found = set(re.findall(r"^::error title=([^:]+)::", report, re.MULTILINE))
        wrong_status = report.startswith("0") == bool(expected)
        problem = [] if found == expected and not wrong_status else [f"reported: {report}"]
        cases.append((name, problem, 0))
    return cases


def run_settings_cases() -> list[Case]:
    """Which settings run() itself follows, in scratch repositories with no network."""
    cases: list[Case] = []
    start = Path.cwd()
    for base_story, checkout_story, expected, name in (
        ("commit_story = true", "commit_story = false", True, "run() keeps a rule the base turns on"),
        ("commit_story = false", "commit_story = true", False, "run() follows the base's switch, not the checkout's"),
    ):
        with tempfile.TemporaryDirectory() as folder:
            os.chdir(folder)
            try:
                git("init", "--quiet")
                found = story_errors_from_run(base_story, checkout_story)
            finally:
                os.chdir(start)
        problem = [] if found == expected else [f"story rule reported: {found}"]
        cases.append((name, problem, 0))
    return cases


def self_check_cases() -> list[Case]:
    """Each case is (name, errors found, errors expected): the table the self-check runs."""
    return (
        template_cases()
        + changelog_entry_cases()
        + changelog_release_heading_cases()
        + changelog_heading_cases()
        + changelog_file_cases()
        + changelog_without_entry_cases()
        + body_attribution_cases()
        + title_and_host_cases()
        + commit_attribution_cases()
        + added_line_cases()
        + private_reference_cases()
        + patch_cases()
        + unpublished_text_cases()
        + title_cases()
        + branch_cases()
        + commit_cases()
        + settings_cases()
        + base_settings_cases()
        + run_settings_cases()
        + run_rule_cases()
    )


def self_check() -> int:
    """Runs the script's own cases; returns the exit status."""
    failed = 0
    cases = self_check_cases()
    for name, errors, expected in cases:
        if len(errors) != expected:
            failed += 1
            print(
                f"self-check failed: {name}: expected {expected} errors, got {errors}",
                file=sys.stderr,
            )
    if failed:
        return 1
    print(f"self-check: {len(cases)} cases pass")
    return 0


def print_type_labels(only_the_title: bool) -> int:
    """Prints the type label PR_TITLE names, or with only_the_title False every type label."""
    if only_the_title:
        print(type_label(os.environ.get("PR_TITLE", "")))
    else:
        print("\n".join(PURPOSE_LABELS.values()))
    return 0


def main() -> int:
    """Runs the check, the self-check or the type label lookup the arguments ask for."""
    if "--self-check" in sys.argv:
        return self_check()
    if "--type-label" in sys.argv:
        return print_type_labels(only_the_title=True)
    if "--type-labels" in sys.argv:
        return print_type_labels(only_the_title=False)
    return run()


if __name__ == "__main__":
    sys.exit(main())
