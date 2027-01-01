#!/usr/bin/env python3
#
#  build-examples.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Writes the website's examples pages from the tests they show.

site/examples/examples.toml lists the examples; each names a test in this repository by its file
and function. This script reads each test's code from its file, from its @Test line to its
closing brace, so a page always shows the test as CI runs it, and writes /examples/ (the cards,
with a filter and a search) and /examples/<slug>/ (the story, the test, the code it tests, the
API it uses) into the site folder, in the frame site/templates/page.html. It fails, naming the
example, when a test or a declaration it tests is gone, when the test no longer holds the card's
line or a spotlit line, or when a link to the docs leads to no page the docs build made.

Usage: python3 -I scripts/build-examples.py <site folder>
       python3 -I scripts/build-examples.py --self-check  runs its own cases and exits
"""

import html
import re
import sys
import tomllib
from dataclasses import dataclass
from pathlib import Path

REPOSITORY = Path(__file__).resolve().parent.parent
MANIFEST = REPOSITORY / "site" / "examples" / "examples.toml"
FRAME = REPOSITORY / "site" / "templates" / "page.html"
SOURCE_LINK = "https://github.com/joeoct-oss/Understudy/blob/main/"
SAMPLE_APP = "https://github.com/joeoct-oss/Understudy/tree/main/Examples/Bookshop"
FILTERS = ("All", "Spies", "Clock", "Network", "Samples")
INDEX_LEAD = (
    "Each example is one whole test that builds and passes, beside the code it tests. Read the short story of what it "
    "checks, then copy it."
)
# Packages of their own in the repository, whose tests run with a path.
EXAMPLE_PACKAGES = ("Examples/Bookshop",)
# The folder such a package keeps its doubles in, one file each, which a page shows together, apart
# from the code it tests.
DOUBLES_FOLDER = "Doubles"
PRODUCT_CLASSES = {
    "Understudy": "us-product-core",
    "UnderstudyHTTP": "us-product-http",
    "UnderstudySamples": "us-product-samples",
}
SWIFT_KEYWORDS = frozenset((
    "let", "var", "func", "async", "await", "throws", "throw", "try", "in", "for", "if", "else",
    "return", "struct", "class", "final", "private", "import", "nil", "true", "false", "some",
    "any", "guard", "where", "as", "is", "public", "protocol", "init", "self", "static", "enum", "case",
))  # fmt: skip
# Spy and clock calls take the call colour, as on the landing page.
SPY_CALLS = frozenset((
    "willReturn", "willThrow", "willGiveNext", "willAnswer", "expect", "verify", "holdNextCall",
    "arrived", "resume", "nextCall", "advance", "sample", "samples", "calls", "callCount",
    "lastCall", "wasCalled",
))  # fmt: skip
ICON_START = '<svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor"'
SEARCH_ICON = (
    f'{ICON_START} stroke-width="2" aria-hidden="true">'
    '<circle cx="11" cy="11" r="7"></circle><path d="M20 20l-4-4"></path></svg>'
)
COPY_ICON = (
    f'{ICON_START} class="us-copy-icon" stroke-width="1.8" aria-hidden="true">'
    '<rect x="9" y="9" width="11" height="11" rx="2"></rect>'
    '<path d="M5 15V5a2 2 0 0 1 2-2h8"></path></svg>'
)
COPIED_ICON = (
    f'{ICON_START} class="us-copied-icon" stroke-width="2" aria-hidden="true">'
    '<path d="M5 12.5l4.5 4.5L19 7.5"></path></svg>'
)
SWIFT_TOKEN = re.compile(
    r"(?P<comment>//[^\n]*)"
    r'|(?P<string>"(?:[^"\\\n]|\\.)*")'
    r"|(?P<attribute>[@#]\w+)"
    r"|(?P<word>[A-Za-z_]\w*)"
    r"|(?P<other>[^A-Za-z_@#\"/]+|[/#])"
)


@dataclass(frozen=True)
class Example:
    """One example from the manifest, with the test code it shows.

    Attributes:
        settings: The example's table from examples.toml.
        code: The test, from its @Test line to its closing brace, dedented. When the example asks
            for its suite, the suite's stored values come before it and its helpers after it.
        subjects: The code the test is for, as (file, declaration) pairs, in the page's order.
    """

    settings: dict
    code: str
    subjects: list[tuple[str, str]]

    @property
    def slug(self) -> str:
        """The example's address part, as in /examples/<slug>/."""
        return self.settings["slug"]


class ExampleError(Exception):
    """An example the site can't show as the manifest asks."""


def swift_source(file: str) -> str:
    """Returns the text of a Swift file the manifest names.

    Args:
        file: The file's path from the repository's root.

    Raises:
        ExampleError: There is no such file.
    """
    path = REPOSITORY / file
    if not path.is_file():
        message = f"there is no file {file}"
        raise ExampleError(message)
    return path.read_text(encoding="utf-8")


def first_attribute_line(lines: list[str], declaration: int) -> int:
    """Returns the line the attributes right above a declaration start on.

    An attribute may take several lines, such as `@Test(` with its arguments below it. Without an
    attribute it is the declaration's own line.

    Args:
        lines: The Swift file's lines.
        declaration: The index of the declaration's own line.
    """
    first = declaration
    while first > 0:
        start = first - 1
        depth = 0
        while start >= 0 and not lines[start].strip().startswith("@"):
            code = re.sub(r'"(?:\\.|[^"\\])*"', "", lines[start])
            depth += code.count(")") - code.count("(")
            if depth <= 0:
                return first
            start -= 1
        if start < 0:
            return first
        first = start
    return first


def declaration_lines(lines: list[str], pattern: re.Pattern[str], name: str) -> range:
    """Returns where one declaration is, from its attributes to its closing brace.

    Args:
        lines: The Swift file's lines.
        pattern: What the declaration's own line matches.
        name: The declaration's name, for the error.

    Raises:
        ExampleError: The file has no such declaration, or more than one, or its braces don't
            close.
    """
    starts = [index for index, line in enumerate(lines) if pattern.match(line)]
    if len(starts) != 1:
        message = f"found {len(starts)} declarations of {name}, not one"
        raise ExampleError(message)
    first = first_attribute_line(lines, starts[0])
    depth = 0
    for index in range(starts[0], len(lines)):
        depth += lines[index].count("{") - lines[index].count("}")
        if depth == 0 and "{" in "".join(lines[starts[0] : index + 1]):
            return range(first, index + 1)
    message = f"the braces of {name} never close"
    raise ExampleError(message)


def test_code(source: str, function: str, *, with_suite: bool = False) -> str:
    """Returns one test from a Swift file, from its attributes to its closing brace.

    Args:
        source: The Swift file's text.
        function: The test function's name.
        with_suite: Whether to put the test in its suite, after the suite's stored values and
            init, which are the lines before the suite's first test, and before the suite's
            private functions the test calls.

    Returns:
        The test's lines, with the indentation they share removed.

    Raises:
        ExampleError: The file has no such function, its braces don't close, it has no
            `@Test` of its own, or it is in no suite.
    """
    lines = source.splitlines()
    pattern = re.compile(rf"^\s*(?:@\w+\s+)*func {re.escape(function)}\(")
    test = declaration_lines(lines, pattern, function)
    test_lines = lines[test.start : test.stop]
    if not any(line.strip().startswith("@Test") for line in test_lines):
        message = f"{function} has no @Test of its own, so it never runs"
        raise ExampleError(message)
    if not with_suite:
        return dedent(test_lines)
    suites = [index for index in range(test.start) if re.match(r"^\s*(?:\w+ )*struct \w+ \{$", lines[index])]
    if not suites:
        message = f"{function} is in no suite"
        raise ExampleError(message)
    opening = suites[-1]
    first = first_attribute_line(lines, opening)
    first_test = next(index for index in range(opening, test.stop) if lines[index].strip().startswith("@Test"))
    closing = lines[opening][: len(lines[opening]) - len(lines[opening].lstrip())] + "}"
    helpers = called_helpers(lines, "\n".join(test_lines))
    return dedent([*lines[first:first_test], *test_lines, *helpers, closing])


def called_helpers(lines: list[str], test: str) -> list[str]:
    """Returns the lines of each private function the test calls, a blank line before each.

    Args:
        lines: The Swift file's lines.
        test: The test's code.
    """
    helpers = []
    for line in lines:
        helper = re.match(r"^\s*private func (\w+)\(", line)
        if not helper or not re.search(rf"\b{helper[1]}\(", test):
            continue
        pattern = re.compile(rf"^\s*private func {helper[1]}\(")
        found = declaration_lines(lines, pattern, helper[1])
        start = found.start
        while lines[start - 1].strip().startswith("//"):
            start -= 1
        helpers += ["", *lines[start : found.stop]]
    return helpers


def subject_code(source: str, name: str) -> str:
    """Returns the code of one type or function from a Swift file, doc comments included.

    Args:
        source: The Swift file's text.
        name: The type's or the function's name.

    Returns:
        Its lines, with the indentation they share removed. A top-level `private` is left out,
        since only the test's file needs it.

    Raises:
        ExampleError: The file has no such declaration, or its braces don't close.
    """
    lines = source.splitlines()
    pattern = re.compile(
        rf"^\s*(?:[\w()]+ )*(?:struct|class|enum|protocol|actor|func) {re.escape(name)}\b",
    )
    found = declaration_lines(lines, pattern, name)
    first = found.start
    while first > 0 and lines[first - 1].strip().startswith("///"):
        first -= 1
    return re.sub(r"^private ", "", dedent(lines[first : found.stop]), flags=re.MULTILINE)


def is_word_character(character: str) -> bool:
    """Returns whether the character can be part of a Swift name or number."""
    return character.isalnum() or character == "_"


def end_of_gap(code: str, position: int) -> int:
    """Returns where the run of spaces, line breaks and comments that starts at position ends.

    A comment counts as a gap between tokens, like a space, so it never joins two parts of a name.
    """
    length = len(code)
    while position < length:
        if code[position].isspace():
            position += 1
        elif code.startswith("//", position):
            closing = code.find("\n", position)
            position = length if closing == -1 else closing
        elif code.startswith("/*", position):
            position = end_of_block_comment(code, position)
        else:
            break
    return position


def end_of_block_comment(code: str, position: int) -> int:
    """Returns where the block comment that starts at position ends.

    Swift block comments nest, so `/* outer /* inner */ still outer */` is one comment.
    """
    length = len(code)
    depth = 0
    while position < length:
        if code.startswith("/*", position):
            depth += 1
            position += 2
        elif code.startswith("*/", position):
            depth -= 1
            position += 2
            if depth == 0:
                return position
        else:
            position += 1
    return length


def without_spaces(code: str) -> str:
    """Returns the code with the spaces and line breaks between its tokens taken out.

    A run of spaces between two names, such as `let product`, becomes one space, so a name split
    in two never matches the whole name. String literals are kept as they are, since the spaces
    in "check out" are part of the code's meaning. Comments count as spaces, so a card may leave
    out a test's comments, a quote inside a comment starts no string, and a comment never joins
    two parts of a name.

    Returns:
        The code, so two splits of the same code compare equal.
    """
    kept: list[str] = []
    position = 0
    length = len(code)
    while position < length:
        character = code[position]
        if character == '"':
            closing = position + 1
            while closing < length and code[closing] != '"':
                closing += 2 if code[closing] == "\\" else 1
            kept.append(code[position : closing + 1])
            position = closing + 1
        elif character.isspace() or code.startswith(("//", "/*"), position):
            following = end_of_gap(code, position)
            between_words = (
                kept and following < length and is_word_character(kept[-1][-1]) and is_word_character(code[following])
            )
            if between_words:
                kept.append(" ")
            position = following
        else:
            kept.append(character)
            position += 1
    return "".join(kept)


def dedent(lines: list[str]) -> str:
    """Removes the indentation every non-blank line shares.

    Returns:
        The lines joined with newlines.
    """
    indents = [len(line) - len(line.lstrip(" ")) for line in lines if line.strip()]
    shared = min(indents, default=0)
    return "\n".join(line[shared:] for line in lines)


def highlight(code: str) -> str:
    """Escapes Swift code for HTML and colours its keywords, strings, comments and spy calls.

    Returns:
        The code as HTML, with the design system's us-code-* classes.
    """
    pieces = []
    for match in SWIFT_TOKEN.finditer(code):
        kind = match.lastgroup
        text = html.escape(match.group(), quote=False)
        # In `willReturn(.lamp, for: 1)`, for is an argument's label.
        is_label = code.startswith(":", match.end())
        if kind == "comment":
            pieces.append(f'<span class="us-code-comment">{text}</span>')
        elif kind == "string":
            pieces.append(f'<span class="us-code-string">{text}</span>')
        elif kind == "attribute" or (kind == "word" and text in SWIFT_KEYWORDS and not is_label):
            pieces.append(f'<span class="us-code-keyword">{text}</span>')
        elif kind == "word" and text in SPY_CALLS:
            pieces.append(f'<span class="us-code-call">{text}</span>')
        else:
            pieces.append(text)
    return "".join(pieces)


def code_block(example: Example) -> str:
    """Returns the test as HTML, each spotlit line marked.

    Returns:
        The lines of the test, highlighted, joined with newlines.
    """
    return marked_code(example.code, example.settings.get("spotlight", []))


def marked_code(code: str, spotlights: list[str]) -> str:
    """Returns Swift code as HTML, each line that holds a spotlit piece marked."""
    marked = []
    for line in code.split("\n"):
        coloured = highlight(line)
        if any(piece in line for piece in spotlights):
            # The newline goes inside the block, so it adds no blank line on screen and the
            # copy button's text keeps the line break.
            marked.append(f'<span class="us-code-spotlight">{coloured}\n</span>')
        else:
            marked.append(coloured + "\n")
    return "".join(marked).rstrip("\n")


def load_examples() -> list[Example]:
    """Reads the manifest and each example's test.

    Returns:
        The examples, in the manifest's order.

    Raises:
        ExampleError: An example's file or test is gone, or the test no longer holds its card
            or spotlit lines.
    """
    with MANIFEST.open("rb") as manifest:
        tables = tomllib.load(manifest)["examples"]
    examples = []
    for settings in tables:
        try:
            source = swift_source(settings["file"])
            code = test_code(source, settings["function"], with_suite=settings.get("suite", False))
            subjects = [(file, subject_code(swift_source(file), name)) for file, name in settings.get("tests", [])]
        except ExampleError as error:
            message = f"{settings['slug']}: {error}, for the test in {settings['file']}"
            raise ExampleError(message) from error
        # The card's code is split by hand for the card, so it may break lines where the test
        # doesn't: it only has to match the test word for word. A spotlight marks one line of
        # the test on the page, so it must match that line exactly.
        lines = code.split("\n")
        pieces = [
            (settings["line"], without_spaces(settings["line"]) in without_spaces(code)),
            *((piece, any(piece in line for line in lines)) for piece in settings.get("spotlight", [])),
        ]
        for piece, found in pieces:
            if not found:
                message = f"{settings['slug']}: {settings['function']} no longer holds {piece!r}"
                raise ExampleError(message)
        examples.append(Example(settings, code, subjects))
    return examples


def meta_line(settings: dict, tag: str) -> str:
    """Returns the product and tool line of a card or a page, in the given element."""
    escape = html.escape
    return (
        f'<{tag} class="examples-card-meta">'
        f'<span class="examples-card-product">{escape(settings["product"])}</span>'
        f'<span aria-hidden="true">·</span><span>{escape(settings["tool"])}</span></{tag}>'
    )


def card(example: Example) -> str:
    """Returns the example's card for the examples index."""
    settings = example.settings
    escape = html.escape
    product = PRODUCT_CLASSES[settings["product"]]
    tool = escape(settings["tool"])
    return f"""        <a class="examples-card {product}" href="/examples/{example.slug}/" data-tool="{tool}">
          <span class="examples-card-body">
            {meta_line(settings, "span")}
            <span class="examples-card-title">{escape(settings["title"])}</span>
            <span class="examples-card-text">{escape(settings["text"])}</span>
          </span>
          <code class="examples-card-line">{highlight(settings["line"])}</code>
        </a>"""


def index_page(examples: list[Example]) -> str:
    """Returns the content of /examples/: the intro, the filter and the cards."""
    filters = "\n".join(
        f'        <button class="examples-filter" type="button" data-filter="{name}" '
        f'aria-pressed="{"true" if name == "All" else "false"}">{name}</button>'
        for name in FILTERS
    )
    cards = "\n".join(card(example) for example in examples)
    return f"""      <section class="us-container examples-intro" aria-labelledby="examples-heading">
        <p class="us-eyebrow">Examples</p>
        <h1 id="examples-heading">Real tests, start to finish</h1>
        <p class="us-lead">{INDEX_LEAD}</p>
        <p><a class="us-more-link" href="{SAMPLE_APP}">Read a whole sample app with its tests</a></p>
      </section>
      <section class="us-container examples-tools" aria-label="Filter examples">
        <div class="examples-filters" role="group" aria-label="Tool">
{filters}
        </div>
        <label class="examples-search">
          {SEARCH_ICON}
          <span class="us-visually-hidden">Search examples</span>
          <input type="search" placeholder="Search examples" data-examples-search>
        </label>
      </section>
      <section class="us-container examples-grid" aria-label="Examples" aria-live="polite">
{cards}
        <p class="examples-empty" hidden>No example matches. Try another word or tool.</p>
      </section>"""


def code_panel(identifier: str, heading: str, copy_label: str, code: str) -> str:
    """Returns one part of an example's code block: its heading, copy button and code.

    Args:
        identifier: The code's id, which the copy button names.
        heading: The words over the code.
        copy_label: The copy button's accessible name.
        code: The code, as HTML.
    """
    return f"""          <div class="us-code-tabs">
            <span class="us-code-file-name">{html.escape(heading)}</span>
            <button class="us-copy-button" type="button" data-copy-target="{identifier}" aria-label="{copy_label}">
              <span class="us-copy-icons" aria-hidden="true">{COPY_ICON}{COPIED_ICON}</span>
              <span class="us-copy-label" aria-live="polite"></span>
            </button>
          </div>
<pre class="us-code" id="{identifier}" tabindex="0">{code}</pre>"""


def subject_panels(example: Example) -> list[str]:
    """Returns a panel for each file the test's subjects are in, and one for all its doubles."""
    tested: dict[str, list[str]] = {}
    doubles = []
    for file, code in example.subjects:
        path = Path(file)
        if path.parent.name == DOUBLES_FOLDER:
            doubles.append(code)
        else:
            tested.setdefault(path.name, []).append(code)
    panels = [
        code_panel(
            f"tested-code-{number}",
            f"The code it tests · {name}",
            f"Copy the code in {name}",
            marked_code("\n\n".join(codes), []),
        )
        for number, (name, codes) in enumerate(tested.items(), start=1)
    ]
    if doubles:
        panels.append(
            code_panel("doubles-code", "The doubles", "Copy the doubles", marked_code("\n\n".join(doubles), []))
        )
    return panels


def detail_page(example: Example, examples: list[Example]) -> str:
    """Returns the content of /examples/<slug>/: the story, the test and its neighbours."""
    settings = example.settings
    escape = html.escape
    steps = "".join(
        f'<li><span class="examples-step-label">{number} · {escape(label)}</span><span>{escape(text)}</span></li>'
        for number, (label, text) in enumerate(settings.get("steps", []), start=1)
    )
    steps_list = f'<ol class="examples-steps">{steps}</ol>' if steps else ""
    uses = "".join(f'<a class="us-badge" href="{escape(href)}">{escape(name)}</a>' for name, href in settings["uses"])
    panels = "\n".join(
        [
            code_panel(
                "example-code", f"The test · {Path(settings['file']).name}", "Copy the test", code_block(example)
            ),
            *subject_panels(example),
        ]
    )
    package = next((part for part in EXAMPLE_PACKAGES if settings["file"].startswith(f"{part}/")), None)
    run = f"swift test --package-path {package}" if package else "swift test"
    related = [other for other in examples if other.settings["tool"] == settings["tool"] and other is not example]
    related_cards = "\n".join(card(other) for other in related[:2])
    related_section = (
        f"""      <section class="us-container examples-related" aria-labelledby="related-heading">
        <h2 id="related-heading">More {escape(settings["tool"].lower())} examples</h2>
        <div class="examples-grid">
{related_cards}
        </div>
      </section>"""
        if related
        else ""
    )
    product = PRODUCT_CLASSES[settings["product"]]
    return f"""      <section class="us-container examples-intro {product}" aria-labelledby="example-heading">
        <p class="examples-back"><a href="/examples/">All examples</a></p>
        {meta_line(settings, "p")}
        <h1 id="example-heading">{escape(settings["title"])}</h1>
        <p class="us-lead">{escape(settings["story"])}</p>
      </section>
      <section class="us-container examples-detail">
        <div class="examples-detail-notes">
          {steps_list}
          <div class="examples-detail-group">
            <p class="examples-detail-label">Uses</p>
            <div class="examples-uses">{uses}</div>
          </div>
          <div class="examples-detail-group">
            <p class="examples-detail-label">Run it</p>
            <code class="examples-run">{run} --filter {escape(settings["function"])}</code>
          </div>
          <a class="us-more-link" href="{SOURCE_LINK}{escape(settings["file"])}">The whole file on GitHub</a>
        </div>
        <div class="us-code-block examples-code">
{panels}
        </div>
      </section>
{related_section}"""


def write_page(site: Path, address: str, title: str, description: str, content: str) -> None:
    """Writes one page, in the frame, at an address in the site folder.

    The address's first part, examples or tutorials, is the page's section: the page loads
    /css/<section>.css and /js/<section>.js.

    Args:
        site: The site folder.
        address: The page's address, such as /examples/.
        title: The page's title, before " · Understudy".
        description: The page's description for search results.
        content: The page's main content, as HTML.
    """
    section = address.strip("/").split("/")[0]
    frame = FRAME.read_text(encoding="utf-8")
    frame = frame[frame.index("<html") :]
    filled = (
        frame.replace("{{title}}", html.escape(title))
        .replace("{{description}}", html.escape(description))
        .replace("{{canonical}}", address)
        .replace("{{section}}", section)
        .replace("{{content}}", content)
    )
    folder = site / address.strip("/")
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "index.html").write_text("<!doctype html>\n" + filled, encoding="utf-8")


def check_docs_links(site: Path, examples: list[Example]) -> None:
    """Checks that each docs link of each example leads to a page the docs build made.

    Raises:
        ExampleError: A link leads to no page in the site folder.
    """
    for example in examples:
        for name, href in example.settings["uses"]:
            if href.startswith("/") and not (site / href.strip("/") / "index.html").is_file():
                message = f"{example.slug}: the link for {name}, {href}, leads to no page"
                raise ExampleError(message)


def self_check() -> int:
    """Runs the script's own cases, for which lines belong to a test; returns the exit status."""
    body = ["func opens() {", "    run()", "}"]
    long_attribute = ["@Test(", '    "Opens :)",', "    arguments: [(1, 2)]", ")"]
    cases = {
        "an attribute on one line": ["@Test", *body],
        "an attribute over several lines": [*long_attribute, *body],
        "several attributes, one of them long": ["@MainActor", *long_attribute, "@available(macOS 13, *)", *body],
    }
    failures = [
        name
        for name, test in cases.items()
        if test_code("\n".join(["let door = Door()", *test, ""]), "opens") != "\n".join(test)
    ]
    for name, above in {
        "a call above a function that is no test": ["prepare(", "    door", ")"],
        "another test's attribute above": [*long_attribute, "func closes() {", "}"],
    }.items():
        try:
            test_code("\n".join([*above, *body]), "opens")
        except ExampleError:
            continue
        failures.append(name)
    for name in failures:
        print(f"self-check failed: {name}", file=sys.stderr)
    if not failures:
        print("All self-check cases pass.")
    return 1 if failures else 0


def main() -> int:
    """Writes the examples pages into the site folder named on the command line.

    Returns:
        0 when every page was written or the self-check passed, 1 when an example can't be shown
        or a case failed.
    """
    if sys.argv[1:] == ["--self-check"]:
        return self_check()
    if len(sys.argv) != 2:
        print("usage: build-examples.py <site folder> | --self-check", file=sys.stderr)
        return 1
    site = Path(sys.argv[1])
    try:
        examples = load_examples()
        check_docs_links(site, examples)
    except ExampleError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    write_page(
        site,
        "/examples/",
        "Examples",
        "Real Understudy tests, start to finish: spies, the test clock, network stubs and samples.",
        index_page(examples),
    )
    for example in examples:
        write_page(
            site,
            f"/examples/{example.slug}/",
            example.settings["title"],
            example.settings["story"],
            detail_page(example, examples),
        )
    print(f"Wrote the examples index and {len(examples)} examples into {site / 'examples'}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
