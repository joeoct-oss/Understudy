#!/usr/bin/env python3
#
#  build-tutorials.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Writes the website's tutorial pages from the DocC tutorial files, in place of DocC's own.

DocC's tutorial player is heavy to scroll: every step carries a hidden copy of its whole file,
every step and listing has a CSS filter, and its code panel scrolls on its own. The approved
"Tutorials" boards replace it with two light pages of the site's own, which this script writes
over the ones DocC made, at the same addresses:

- /tutorials/<name>/, the overview: the intro, then each chapter with its tutorials, their
  sections and their steps.
- /tutorials/<name>/<tutorial>/, the steps page: one long page of sections and steps beside one
  code panel. The panel's code for each step is in a <template>, which the page doesn't render
  until the step is on screen, and each step also has its own short snippet, the part of the
  file that step changed, which phones show under the step instead of the panel.

The chapters, sections, step text and code come from the .tutorial files and their resources,
so the pages always match the tutorial DocC builds. The words DocC's files don't hold, such as a
short title for each step, come from site/tutorials/tutorials.toml. Code is coloured here, with
the examples pages' colouring, so the browser runs no highlighter. It fails, naming the file,
when a directive it needs is missing, when a code file is gone or lies outside Resources, when
a tutorial has no step, when Understudy.tutorial lists a tutorial with no .tutorial file, when
a catalog, tutorial or code file name holds anything but letters, digits, - and _, when a whole
number isn't one or runs past the digits Python reads, or when DocC made no page at an address
it would write.

Usage: python3 -I scripts/build-tutorials.py <site folder>
"""

import difflib
import html
import importlib.util
import re
import sys
import tomllib
from dataclasses import dataclass
from pathlib import Path
from types import ModuleType

REPOSITORY = Path(__file__).resolve().parent.parent
CATALOG = REPOSITORY / "Sources" / "Understudy" / "Understudy.docc"
TUTORIALS = CATALOG / "Tutorials"
RESOURCES = CATALOG / "Resources"
WORDS = REPOSITORY / "site" / "tutorials" / "tutorials.toml"
SOURCE_LINK = "https://github.com/joeoct-oss/Understudy/blob/main/"
# The panel shows a file whole up to this many lines; a longer one folds what the step didn't
# change, so the panel fits a laptop screen.
PANEL_LINES = 24
# Lines kept around a change, in the panel and in a step's snippet.
PANEL_CONTEXT = 2
SNIPPET_CONTEXT = 1
# A run of unchanged lines shorter than this stays open: a fold row would save little.
SHORTEST_FOLD = 3
DIRECTIVE = re.compile(r"@(?P<name>\w+)(?:\((?P<arguments>[^)]*)\))?")
# A name the pages put in addresses, ids and attributes: a file name without its extension.
PLAIN_NAME = re.compile(r"[A-Za-z0-9_-]+")
ARGUMENT = re.compile(r'(?P<key>\w+):\s*(?:"(?P<text>[^"]*)"|(?P<word>[^,\s]+))')


def load_examples_module() -> ModuleType:
    """Loads build-examples.py, whose colouring and page frame these pages share.

    Its file name has a hyphen, and -I keeps the scripts folder off the import path, so it loads
    from its path.
    """
    path = Path(__file__).resolve().parent / "build-examples.py"
    spec = importlib.util.spec_from_file_location("build_examples", path)
    if spec is None or spec.loader is None:
        message = f"can't load {path}"
        raise ImportError(message)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


EXAMPLES = load_examples_module()


class TutorialError(Exception):
    """A tutorial file the site can't show as its pages need."""


@dataclass
class Directive:
    """One DocC directive, such as @Step { ... }.

    Attributes:
        name: The directive's name, without the @.
        arguments: Its arguments, such as name and file for @Code.
        text: The Markdown between its child directives, one paragraph per item.
        children: The directives inside its braces, in order.
        source: The .tutorial file it is in, which its errors name.
    """

    name: str
    arguments: dict[str, str]
    text: list[str]
    children: list["Directive"]
    source: Path

    def child(self, name: str) -> "Directive":
        """Returns the one child directive with this name.

        Raises:
            TutorialError: It has none, or more than one.
        """
        found = self.all(name)
        if len(found) != 1:
            message = f"{self.source.name}: @{self.name} has {len(found)} @{name}, not one"
            raise TutorialError(message)
        return found[0]

    def argument(self, key: str) -> str:
        """Returns one of its arguments, such as the file of a @Code.

        Raises:
            TutorialError: It has no such argument.
        """
        if key not in self.arguments:
            message = f"{self.source.name}: @{self.name} has no {key} argument"
            raise TutorialError(message)
        return self.arguments[key]

    def number(self, key: str) -> int:
        """Returns one of its arguments as a whole number, such as the time of a @Tutorial.

        Raises:
            TutorialError: It has no such argument, or it isn't a whole number.
        """
        value = self.argument(key)
        message = f"{self.source.name}: @{self.name}'s {key} is {value!r}, not a whole number"
        if not (value.isascii() and value.isdigit()):
            raise TutorialError(message)
        try:
            return int(value)
        except ValueError as error:  # Past Python's limit on the digits int() reads.
            raise TutorialError(message) from error

    def all(self, name: str) -> list["Directive"]:
        """Returns the child directives with this name, in order."""
        return [child for child in self.children if child.name == name]


@dataclass
class Step:
    """One step of a tutorial, with its code at that step.

    Attributes:
        number: The step's number across the whole tutorial, from 1.
        title: Its short title, from tutorials.toml.
        text: Its paragraphs, in Markdown.
        file_name: The name the step gives its code, such as DishScreenTests.swift.
        resource: The code file in the catalog's Resources folder.
        lines: The code at this step, without the file's licence header.
        header: The file's lines that header took, as a range; empty when it has none.
        changed: The indexes in lines that this step added or changed.
        is_new: Whether this is the first step to show this file name.
    """

    number: int
    title: str
    text: list[str]
    file_name: str
    resource: Path
    lines: list[str]
    header: range
    changed: set[int]
    is_new: bool

    @property
    def change_note(self) -> str:
        """The panel's note on what this step did to the file."""
        if self.is_new:
            return "New file"
        if not self.changed:
            return f"Step {self.number} removes lines"
        count = len(self.changed)
        return f"Step {self.number} changes {count} line{'' if count == 1 else 's'}"

    @property
    def file_key(self) -> str:
        """The resource's name without its extension, which names its whole-file view."""
        return self.resource.stem


@dataclass
class Section:
    """One section of a tutorial: its number, title, text and steps."""

    number: int
    title: str
    text: list[str]
    steps: list[Step]


@dataclass
class Tutorial:
    """One tutorial: its file, intro, time, sections and the words from tutorials.toml."""

    source: Path
    title: str
    intro: list[str]
    minutes: int
    sections: list[Section]
    words: dict

    @property
    def slug(self) -> str:
        """Its address part, as DocC names it: the file name, lowercased."""
        return self.source.stem.lower()

    @property
    def steps(self) -> list[Step]:
        """Every step, across its sections, in order."""
        return [step for section in self.sections for step in section.steps]


def parse(text: str, source: Path) -> list[Directive]:
    """Reads DocC directives and the Markdown between them.

    Returns:
        The top-level directives, each with its children.

    Raises:
        TutorialError: A directive's braces don't close.
    """
    root = Directive("root", {}, [], [], source)
    parse_body(text, 0, root, source)
    return root.children


def parse_body(text: str, position: int, parent: Directive, source: Path) -> int:
    """Reads directives and text into parent until a closing brace or the end of the text.

    Returns:
        The position after the closing brace, or the text's length.
    """
    loose: list[str] = []
    length = len(text)
    while position < length:
        line_end = text.find("\n", position)
        line_end = length if line_end == -1 else line_end
        line = text[position:line_end]
        stripped = line.strip()
        match = DIRECTIVE.match(stripped)
        if stripped == "}":
            parent.text = paragraphs(loose)
            return line_end + 1
        if match is None:
            loose.append(stripped)
            position = line_end + 1
            continue
        loose.append("")
        arguments = {
            found["key"]: found["text"] if found["text"] is not None else found["word"]
            for found in ARGUMENT.finditer(match["arguments"] or "")
        }
        directive = Directive(match["name"], arguments, [], [], source)
        parent.children.append(directive)
        if stripped[match.end() :].strip() == "{":
            position = parse_body(text, line_end + 1, directive, source)
        elif "{" in stripped[match.end() :]:
            message = f"{source.name}: put @{directive.name}'s content on the lines after its brace"
            raise TutorialError(message)
        else:
            position = line_end + 1
    if parent.name != "root":
        message = f"{source.name}: the braces of @{parent.name} never close"
        raise TutorialError(message)
    parent.text = paragraphs(loose)
    return length


def paragraphs(lines: list[str]) -> list[str]:
    """Joins lines into paragraphs, split at blank lines."""
    found: list[str] = []
    current: list[str] = []
    for line in [*lines, ""]:
        if line:
            current.append(line)
        elif current:
            found.append(" ".join(current))
            current = []
    return found


def inline(markdown: str) -> str:
    """Returns one paragraph's Markdown as HTML: `code` and **strong**, the rest escaped."""
    pieces = re.split(r"(`[^`]+`)", markdown)
    rendered = []
    for piece in pieces:
        if piece.startswith("`") and piece.endswith("`") and len(piece) > 1:
            rendered.append(f"<code>{html.escape(piece[1:-1], quote=False)}</code>")
        else:
            escaped = html.escape(piece, quote=False)
            rendered.append(re.sub(r"\*\*(.+?)\*\*", r"<strong>\1</strong>", escaped))
    return "".join(rendered)


def licence_header(lines: list[str]) -> range:
    """Returns the lines of the file's licence header, with the blank after it.

    The header is the comment block at the top that holds the copyright line. A Package.swift
    keeps its first line, the tools version, which SwiftPM needs, so the header starts after it.
    """
    first = 1 if lines and lines[0].startswith("// swift-tools-version") else 0
    end = first
    while end < len(lines) and lines[end].startswith("//"):
        end += 1
    if not any("Copyright" in line for line in lines[first:end]):
        return range(0)
    while end < len(lines) and not lines[end].strip():
        end += 1
    return range(first, end)


def plain_name(source: Path, what: str, value: str) -> str:
    """Returns the name when the pages can use it as it is in an address, an id or an attribute.

    Raises:
        TutorialError: It holds anything but letters, digits, hyphens and underscores.
    """
    if not PLAIN_NAME.fullmatch(value):
        message = f"{source.name}: {what} {value!r} may hold only letters, digits, - and _"
        raise TutorialError(message)
    return value


def load_step(source: Path, number: int, step: Directive, shown: dict[str, list[str]]) -> Step:
    """Reads one step's code, and finds the lines it changed since the file last showed.

    Raises:
        TutorialError: Its code file is gone, or isn't in the catalog's Resources folder.
    """
    code = step.child("Code")
    resource = RESOURCES / code.argument("file")
    if not resource.resolve().is_relative_to(RESOURCES.resolve()):
        message = f"{source.name}: step {number}'s code file {resource.name} is outside Resources"
        raise TutorialError(message)
    if not resource.is_file():
        message = f"{source.name}: step {number}'s code file {resource.name} is gone"
        raise TutorialError(message)
    plain_name(source, f"step {number}'s code file name", resource.stem)
    all_lines = resource.read_text(encoding="utf-8").rstrip("\n").split("\n")
    header = licence_header(all_lines)
    lines = all_lines[: header.start] + all_lines[header.stop :]
    file_name = code.argument("name")
    previous = shown.get(file_name)
    changed = set()
    if previous is not None:
        matcher = difflib.SequenceMatcher(a=previous, b=lines, autojunk=False)
        for tag, _, _, start, end in matcher.get_opcodes():
            if tag in {"replace", "insert"}:
                changed.update(range(start, end))
    shown[file_name] = lines
    return Step(number, "", step.text, file_name, resource, lines, header, changed, previous is None)


def load_tutorial(source: Path, words: dict) -> Tutorial:
    """Reads one .tutorial file and its code files.

    Raises:
        TutorialError: It lacks a directive the pages need or has no step, a code file is gone,
            or its step titles in tutorials.toml don't match its steps one for one.
    """
    tutorial = parse(source.read_text(encoding="utf-8"), source)
    if len(tutorial) != 1 or tutorial[0].name != "Tutorial":
        message = f"{source.name}: holds no single @Tutorial"
        raise TutorialError(message)
    root = tutorial[0]
    intro = root.child("Intro")
    titles = words.get("steps", [])
    sections = []
    shown: dict[str, list[str]] = {}
    number = 0
    for section_number, section in enumerate(root.all("Section"), start=1):
        steps = []
        for step in section.child("Steps").all("Step"):
            number += 1
            steps.append(load_step(source, number, step, shown))
        content = section.child("ContentAndMedia")
        sections.append(Section(section_number, section.argument("title"), content.text, steps))
    if number == 0:
        message = f"{source.name}: has no step"
        raise TutorialError(message)
    if len(titles) != number:
        message = f"{source.name}: tutorials.toml gives {len(titles)} step titles for {number} steps"
        raise TutorialError(message)
    for section in sections:
        for step in section.steps:
            step.title = titles[step.number - 1]
    return Tutorial(source, intro.argument("title"), intro.text, root.number("time"), sections, words)


def kept_lines(step: Step, context: int, limit: int | None) -> list[bool]:
    """Returns, for each line, whether it shows when the code opens; the rest fold.

    A new file shows whole. Otherwise, past the limit, only the changed lines and context lines
    around them show, and a run of unchanged lines shorter than SHORTEST_FOLD stays open.
    """
    count = len(step.lines)
    if step.is_new or (limit is not None and count <= limit):
        return [True] * count
    keep = [any(abs(index - changed) <= context for changed in step.changed) for index in range(count)]
    index = 0
    while index < count:
        if keep[index]:
            index += 1
            continue
        end = index
        while end < count and not keep[end]:
            end += 1
        if end - index < SHORTEST_FOLD:
            keep[index:end] = [True] * (end - index)
        index = end
    return keep


def code_lines(step: Step, keep: list[bool]) -> str:
    """Returns the step's code as line elements, with folds for the lines that don't show.

    Each line carries its number for the gutter, which CSS draws, so the numbers add no
    elements and are never copied. A fold is a <details> element: it opens in place, without the
    script.
    """
    rendered = []
    index = 0
    count = len(step.lines)
    while index < count:
        end = index
        while end < count and keep[end] == keep[index]:
            end += 1
        lines = "".join(line_html(step, line_index) for line_index in range(index, end))
        if keep[index]:
            rendered.append(lines)
        else:
            folded = end - index
            label = f"{folded} line{'' if folded == 1 else 's'} that didn't change"
            rendered.append(
                f'<details class="tutorial-fold"><summary><span aria-hidden="true">⋯</span> {label}</summary>'
                f"{lines}</details>"
            )
        index = end
    return "".join(rendered)


def line_html(step: Step, index: int) -> str:
    """Returns one line of the step's code, marked when the step changed it."""
    changed = " is-changed" if index in step.changed and not step.is_new else ""
    return (
        f'<span class="tutorial-line{changed}" data-line="{index + 1}">{EXAMPLES.highlight(step.lines[index])}</span>'
    )


def whole_file(step: Step) -> str:
    """Returns the step's whole code file, licence header included, as a template."""
    source = step.resource.read_text(encoding="utf-8").rstrip("\n").split("\n")
    lines = "".join(
        f'<span class="tutorial-line" data-line="{index}">{EXAMPLES.highlight(line)}</span>'
        for index, line in enumerate(source, start=1)
    )
    return (
        f'<template id="file-{step.file_key}" data-file-name="{html.escape(step.file_name)}" '
        f'data-header-start="{step.header.start}" data-header-end="{step.header.stop}">{lines}</template>'
    )


def file_link(step: Step) -> str:
    """Returns the Whole file link: the file on GitHub, or with the script a view over the page."""
    address = SOURCE_LINK + str(step.resource.relative_to(REPOSITORY))
    return (
        f'<a class="tutorial-whole-file" href="{html.escape(address)}" data-file="{step.file_key}" '
        f'data-step-link="{step.number}">Whole file</a>'
    )


def page_text(paragraph_list: list[str], css_class: str = "") -> str:
    """Returns paragraphs as HTML paragraphs, each with the class when one is given."""
    opening = f'<p class="{css_class}">' if css_class else "<p>"
    return "".join(f"{opening}{inline(paragraph)}</p>" for paragraph in paragraph_list)


def title_html(title: str) -> str:
    """Returns the overview's title, the words from "with" on in Cue, as the boards draw it."""
    head, separator, tail = title.partition(" with ")
    if not separator:
        return html.escape(title)
    return f'{html.escape(head)}<br><span class="tutorial-title-accent">with {html.escape(tail)}</span>'


def count_text(tutorial: Tutorial) -> str:
    """Returns the tutorial's time, sections and steps, as one line."""
    sections = len(tutorial.sections)
    steps = len(tutorial.steps)
    return (
        f"{tutorial.minutes} min · {sections} section{'' if sections == 1 else 's'}"
        f" · {steps} step{'' if steps == 1 else 's'}"
    )


def overview_page(name: str, intro: Directive, chapters: list[tuple[Directive, list[Tutorial]]], words: dict) -> str:
    """Returns the content of /tutorials/<name>/: the intro, then each chapter's tutorials."""
    escape = html.escape
    first = chapters[0][1][0]
    start = f"/tutorials/{name}/{first.slug}/"
    needs = "".join(
        f'<li><span class="tutorial-check" aria-hidden="true">✓</span>{inline(need)}</li>'
        for need in words.get("needs", [])
    )
    chapter_parts = []
    for chapter_number, (chapter, tutorials) in enumerate(chapters, start=1):
        cards = "".join(tutorial_card(name, tutorial) for tutorial in tutorials)
        chapter_name = escape(chapter.argument("name"))
        chapter_parts.append(f"""      <section class="us-container tutorial-chapter"
          aria-labelledby="chapter-{chapter_number}">
        <div class="tutorial-chapter-head">
          <h2 id="chapter-{chapter_number}">
            <span class="tutorial-chapter-number">Chapter {chapter_number} ·</span> {chapter_name}
          </h2>
          {page_text(chapter.text)}
        </div>
{cards}
      </section>""")
    return f"""      <section class="tutorial-hero" aria-labelledby="tutorials-heading">
        <div class="us-container tutorial-hero-inner">
          <div class="tutorial-hero-text">
            <p class="us-eyebrow">Tutorials · {escape(name.capitalize())}</p>
            <h1 id="tutorials-heading">{title_html(intro.argument("title"))}</h1>
            {page_text(intro.text, "us-lead")}
            <div class="tutorial-start">
              <a class="us-button us-button-primary" href="{start}">
                Start the tutorial <span aria-hidden="true">→</span>
              </a>
              <span class="tutorial-time">{CLOCK_ICON}{count_text(first)}</span>
            </div>
          </div>
          <div class="tutorial-needs">
            <p class="tutorial-needs-label">You need</p>
            <ul>{needs}</ul>
            <p class="tutorial-needs-label">You'll build</p>
            <p>{inline(words.get("builds", ""))}</p>
          </div>
        </div>
      </section>
{"".join(chapter_parts)}"""


CLOCK_ICON = (
    '<svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" '
    'aria-hidden="true"><circle cx="12" cy="12" r="9"></circle><path d="M12 7v5l3 2"></path></svg>'
)


def step_range(section: Section) -> str:
    """Returns the section's steps as a range, such as Step 1 or Steps 2&ndash;4, for phones."""
    first = section.steps[0].number
    last = section.steps[-1].number
    return f"Step {first}" if first == last else f"Steps {first}&ndash;{last}"


def tutorial_card(name: str, tutorial: Tutorial) -> str:
    """Returns one tutorial's card on the overview: its intro, then a row for each section."""
    escape = html.escape
    address = f"/tutorials/{name}/{tutorial.slug}/"
    rows = []
    for section in tutorial.sections:
        steps = "".join(
            f'<li><span class="tutorial-row-step">Step {step.number}</span><span>{escape(step.title)}</span></li>'
            for step in section.steps
        )
        rows.append(f"""          <a class="tutorial-row" href="{address}#section-{section.number}">
            <span class="tutorial-row-number">{section.number}</span>
            <span class="tutorial-row-body">
              <span class="tutorial-row-title">{escape(section.title)}</span>
              <span class="tutorial-row-range">{step_range(section)}</span>
              <span class="tutorial-row-text">{inline(" ".join(section.text))}</span>
              <ol class="tutorial-row-steps">{steps}</ol>
            </span>
            <span class="tutorial-row-start" aria-hidden="true">Start here &rsaquo;</span>
          </a>""")
    return f"""        <div class="tutorial-card">
          <div class="tutorial-card-head">
            <span class="tutorial-card-mark" aria-hidden="true">{MARK_ICON}</span>
            <span class="tutorial-card-body">
              <a class="tutorial-card-title" href="{address}">{escape(tutorial.title)}</a>
              <span class="tutorial-card-text">{inline(" ".join(tutorial.intro))}</span>
            </span>
            <span class="tutorial-card-time">{tutorial.minutes} min</span>
          </div>
{chr(10).join(rows)}
        </div>"""


MARK_ICON = (
    '<svg width="26" height="28" viewBox="104 100 304 320">'
    '<path d="M206 120 H386 V250 C386 330 336 380 296 380 C256 380 206 330 206 250 Z" fill="none" '
    'stroke="currentColor" stroke-width="22" stroke-linejoin="round" pathLength="9" stroke-dasharray="0.6 0.4"></path>'
    '<path d="M126 150 H306 V280 C306 360 256 410 216 410 C176 410 126 360 126 280 Z" fill="currentColor"></path>'
    "</svg>"
)


def step_html(step: Step, section: Section, total: int) -> str:
    """Returns one step: its label, text, file name and its own snippet of the code."""
    escape = html.escape
    snippet = code_lines(step, kept_lines(step, SNIPPET_CONTEXT, None))
    file_name = escape(step.file_name)
    return f"""          <li class="tutorial-step" id="step-{step.number}"
              data-step="{step.number}" data-section="{section.number}" data-file="{step.file_key}"
              data-file-name="{file_name}" data-change="{escape(step.change_note)}">
            <p class="tutorial-step-label">
              <span class="tutorial-step-mark" aria-hidden="true"></span>Step {step.number}<span
                class="us-visually-hidden"> of {total}</span>
            </p>
            <div class="tutorial-step-text">{page_text(step.text)}</div>
            <p class="tutorial-step-file">{file_name}</p>
            <div class="tutorial-snippet">
              <div class="tutorial-code-head"><span class="tutorial-code-name">{file_name}</span>{file_link(step)}</div>
              <div class="tutorial-code">{snippet}</div>
            </div>
          </li>"""


def steps_page(name: str, tutorial: Tutorial) -> str:
    """Returns the content of /tutorials/<name>/<tutorial>/: the bar, the steps and the panel."""
    escape = html.escape
    steps = tutorial.steps
    total = len(steps)
    sections_count = len(tutorial.sections)
    bar_links = "".join(
        f'<li><a href="#section-{section.number}" data-section-link="{section.number}">'
        f'<span class="tutorial-bar-number">{section.number}</span>{escape(section.title)}</a></li>'
        for section in tutorial.sections
    )
    section_parts = []
    for section in tutorial.sections:
        step_parts = "\n".join(step_html(step, section, total) for step in section.steps)
        section_parts.append(f"""        <section class="tutorial-section" id="section-{section.number}"
            aria-labelledby="section-{section.number}-title">
          <p class="us-eyebrow">Section {section.number} of {sections_count}</p>
          <h2 id="section-{section.number}-title">{escape(section.title)}</h2>
          {page_text(section.text, "tutorial-section-text")}
          <ol class="tutorial-step-list">
{step_parts}
          </ol>
        </section>""")
    next_links = "".join(
        f'<a class="us-button {"us-button-primary" if index == 0 else "us-button-secondary"}" '
        f'href="{escape(href)}">{escape(label)}</a>'
        for index, (label, href) in enumerate(tutorial.words.get("next", []))
    )
    panel_codes = [code_lines(step, kept_lines(step, PANEL_CONTEXT, PANEL_LINES)) for step in steps]
    panel_templates = "".join(
        f'<template id="step-{step.number}-code">{code}</template>'
        for step, code in zip(steps, panel_codes, strict=True)
    )
    files = {step.file_key: whole_file(step) for step in steps}
    first = steps[0]
    return f"""      <div class="tutorial-bar">
        <div class="us-container tutorial-bar-inner">
          <a class="tutorial-back" href="/tutorials/{name}/">
            <span aria-hidden="true">&lsaquo;</span>
            <span class="tutorial-back-long">{escape(tutorial.title)}</span>
            <span class="tutorial-back-short">Overview</span>
          </a>
          <ol class="tutorial-bar-sections" aria-label="Sections">{bar_links}</ol>
          <span class="tutorial-bar-position" data-step-position></span>
        </div>
        <span class="tutorial-progress" aria-hidden="true">
          <span class="tutorial-progress-fill" data-progress></span>
        </span>
      </div>
      <div class="us-container tutorial-layout" data-tutorial data-steps="{total}">
        <div class="tutorial-column">
          <header class="tutorial-intro">
            <p class="us-eyebrow">Tutorial · {tutorial.minutes} min</p>
            <h1>{escape(tutorial.title)}</h1>
            {page_text(tutorial.intro, "us-lead")}
          </header>
{chr(10).join(section_parts)}
          <section class="tutorial-done" aria-labelledby="tutorial-done-title">
            <p class="tutorial-done-label"><span aria-hidden="true">✓</span> Tutorial complete</p>
            <h2 id="tutorial-done-title">{escape(tutorial.words.get("done_title", ""))}</h2>
            <p>{escape(tutorial.words.get("done_text", ""))}</p>
            <div class="tutorial-done-links">{next_links}</div>
          </section>
        </div>
        <aside class="tutorial-panel" aria-label="Code for the step on screen" data-panel>
          <div class="tutorial-code-head">
            <span class="tutorial-code-name" data-panel-file>{escape(first.file_name)}</span>
            <span class="tutorial-change" data-panel-change>{escape(first.change_note)}</span>
            {file_link(first).replace('class="tutorial-whole-file"', 'class="tutorial-whole-file" data-panel-link')}
            <button class="us-copy-button tutorial-copy" type="button" aria-label="Copy the code" data-panel-copy>
              <span class="us-copy-icons" aria-hidden="true">{EXAMPLES.COPY_ICON}{EXAMPLES.COPIED_ICON}</span>
              <span class="us-copy-label" aria-live="polite"></span>
            </button>
          </div>
          <div class="tutorial-code" data-panel-code>{panel_codes[0]}</div>
        </aside>
      </div>
      <dialog class="tutorial-file" aria-labelledby="tutorial-file-name" data-file-view>
        <div class="tutorial-code-head">
          <span class="tutorial-code-name" id="tutorial-file-name" data-file-view-name></span>
          <button class="us-button us-button-secondary tutorial-file-close" type="button" data-file-view-close>
            Close
          </button>
        </div>
        <div class="tutorial-code" data-file-view-code></div>
      </dialog>
      {panel_templates}{"".join(files.values())}"""


def check_address(site: Path, address: str) -> None:
    """Checks that DocC made a page at the address, so links DocC writes to it keep working.

    Raises:
        TutorialError: The docs build made no page there.
    """
    if not (site / address.strip("/") / "index.html").is_file():
        message = f"DocC made no page at {address}, and the tutorial pages only replace DocC's own"
        raise TutorialError(message)


def build(site: Path) -> int:
    """Writes the overview and each tutorial's steps page.

    Returns:
        How many tutorials it wrote.

    Raises:
        TutorialError: A tutorial can't be shown as its pages need.
    """
    with WORDS.open("rb") as file:
        words = tomllib.load(file)
    overview_source = TUTORIALS / "Understudy.tutorial"
    parsed = parse(overview_source.read_text(encoding="utf-8"), overview_source)
    if len(parsed) != 1 or parsed[0].name != "Tutorials":
        message = f"{overview_source.name}: holds no single @Tutorials"
        raise TutorialError(message)
    overview = parsed[0]
    name = plain_name(overview_source, "the @Tutorials name", overview.argument("name").lower())
    chapters = []
    for chapter in overview.all("Chapter"):
        tutorials = []
        for reference in chapter.all("TutorialReference"):
            stem = plain_name(overview_source, "the tutorial", reference.argument("tutorial").removeprefix("doc:"))
            if not (TUTORIALS / f"{stem}.tutorial").is_file():
                message = f"{overview_source.name}: lists {stem}, which has no .tutorial file"
                raise TutorialError(message)
            tutorial_words = words.get("tutorials", {}).get(stem, {})
            tutorials.append(load_tutorial(TUTORIALS / f"{stem}.tutorial", tutorial_words))
        if not tutorials:
            message = f"{overview_source.name}: chapter {chapter.argument('name')} lists no tutorial"
            raise TutorialError(message)
        chapters.append((chapter, tutorials))
    if not chapters:
        message = f"{overview_source.name}: has no chapter"
        raise TutorialError(message)
    overview_address = f"/tutorials/{name}/"
    check_address(site, overview_address)
    every_tutorial = [tutorial for _, tutorials in chapters for tutorial in tutorials]
    for tutorial in every_tutorial:
        check_address(site, f"/tutorials/{name}/{tutorial.slug}/")
    intro = overview.child("Intro")
    EXAMPLES.write_page(
        site,
        overview_address,
        "Tutorials",
        " ".join(intro.text),
        overview_page(name, intro, chapters, words.get("overview", {})),
    )
    for tutorial in every_tutorial:
        EXAMPLES.write_page(
            site,
            f"/tutorials/{name}/{tutorial.slug}/",
            tutorial.title,
            " ".join(tutorial.intro),
            steps_page(name, tutorial),
        )
    return len(every_tutorial)


def main() -> int:
    """Writes the tutorial pages into the site folder named on the command line.

    Returns:
        0 when every page was written, 1 when a tutorial can't be shown.
    """
    if len(sys.argv) != 2:
        print("usage: build-tutorials.py <site folder>", file=sys.stderr)
        return 1
    site = Path(sys.argv[1])
    try:
        count = build(site)
    except TutorialError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(f"Wrote the tutorials overview and {count} tutorial{'' if count == 1 else 's'} into {site / 'tutorials'}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
