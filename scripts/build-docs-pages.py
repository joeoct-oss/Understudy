#!/usr/bin/env python3
#
#  build-docs-pages.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Writes the website's documentation pages from the data DocC made of the products' docs.

DocC reads the sources and the articles, resolves their links, and writes what each page says as
JSON, in the archive scripts/build-docs.sh builds. Its own pages show that JSON with an app, which
can't take the look of the approved "Docs" boards. This script writes the same pages as plain
HTML instead, at the same addresses, in the frame site/templates/documentation.html: the text,
code, topics and links from the data, the navigator from the archive's index, and the few words
the data doesn't hold from site/documentation/documentation.toml. It also writes
/documentation/filter.json, every page's title and address, for the navigator's filter.

It fails, naming the page, when the data holds a kind of content it doesn't know, or when a link
leads to no page of the archive, so nothing goes missing from a page unseen.

Usage: python3 -I scripts/build-docs-pages.py <archive> <site folder>
"""

import html
import importlib.util
import json
import re
import sys
import tomllib
from collections.abc import Iterator
from dataclasses import dataclass, field
from pathlib import Path
from types import ModuleType
from urllib.parse import quote

REPOSITORY = Path(__file__).resolve().parent.parent
WORDS = REPOSITORY / "site" / "documentation" / "documentation.toml"
FRAME = REPOSITORY / "site" / "templates" / "documentation.html"
PACKAGE_PATH = "/documentation"
# The kinds of symbol a list shows with a letter tile, and the letter.
KIND_LETTERS = {
    "class": "C",
    "struct": "S",
    "enum": "E",
    "protocol": "P",
    "macro": "M",
    "typealias": "T",
    "extension": "X",
}
PRODUCT_CLASSES = {
    "understudy": "us-product-core",
    "understudyhttp": "us-product-http",
    "understudysamples": "us-product-samples",
}
ASIDE_STYLES = ("note", "tip", "important", "warning")
# A longer declaration with parameters goes on several lines, one parameter each.
DECLARATION_WIDTH = 88
OPENING = "([{"
CLOSING = ")]}"
# What a browser leaves as it is in the path of an address, besides letters and digits.
URL_PATH_SAFE = "/:@!$&'()*+,;=-._~"
ICON = (
    '<svg width="{size}" height="{size}" viewBox="0 0 24 24" fill="none"'
    ' stroke="currentColor" stroke-width="{width}" aria-hidden="true">{shape}</svg>'
)
FILTER_ICON = ICON.format(size=16, width=2, shape='<path d="M4 6h16M7 12h10M10 18h4"></path>')
CLOSE_ICON = ICON.format(size=22, width=1.8, shape='<path d="M6 6l12 12M18 6 6 18"></path>')
ARTICLE_ICON = ICON.format(size=20, width=1.6, shape='<path d="M7 3h7l5 5v13H7zM14 3v5h5"></path>')
MASK = (
    '<svg class="docs-mask" viewBox="104 100 304 320" aria-hidden="true">'
    '<path d="M206 136 A16 16 0 0 1 222 120 H370 A16 16 0 0 1 386 136 V250 C386 330 336 380 296 380 '
    'C256 380 206 330 206 250 Z" fill="none" stroke="var(--us-product)" stroke-width="12" '
    'stroke-linejoin="round" pathLength="27" stroke-dasharray="0.6 0.4"></path>'
    '<path d="M126 150 H306 V280 C306 360 256 410 216 410 C176 410 126 360 126 280 Z" '
    'fill="var(--us-mark)" stroke="var(--us-bg)" stroke-width="18" paint-order="stroke"></path>'
    '<ellipse cx="180" cy="232" rx="26" ry="17" fill="var(--us-bg)"></ellipse>'
    '<ellipse cx="252" cy="232" rx="26" ry="17" fill="var(--us-bg)"></ellipse></svg>'
)


def load_examples_module() -> ModuleType:
    """Loads build-examples.py, whose code colouring and icons these pages share.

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


class DocsError(Exception):
    """Documentation the site can't show; the message names the page."""


@dataclass(eq=False)
class Entry:
    """One row of the navigator, and the page it leads to.

    Attributes:
        title: The row's text.
        path: The page's address, without the slash at its end.
        kind: DocC's word for the page, such as class, article or project.
        group: The heading the row stands under; empty when there is none.
        parent: The row this one is inside; None for a product.
        children: The rows inside this one.
    """

    title: str
    path: str
    kind: str
    group: str
    parent: "Entry | None"
    children: list["Entry"] = field(default_factory=list)

    @property
    def module(self) -> str:
        """The product the page belongs to, as in its address."""
        root = self
        while root.parent is not None:
            root = root.parent
        return root.path.rsplit("/", 1)[-1]

    def ancestors(self) -> list["Entry"]:
        """Returns the rows this one is inside, the product first."""
        found: list[Entry] = []
        above = self.parent
        while above is not None:
            found.insert(0, above)
            above = above.parent
        return found

    def flat(self) -> Iterator["Entry"]:
        """Yields this row and every row inside it, in order."""
        yield self
        for child in self.children:
            yield from child.flat()


@dataclass
class Docs:
    """Everything the pages are written from.

    Attributes:
        pages: Each page's data, by its address without the slash at its end.
        modules: The products' rows, in the navigator's order.
        entries: Every row, by its page's address.
        words: What documentation.toml holds.
    """

    pages: dict[str, dict]
    modules: list[Entry]
    entries: dict[str, Entry]
    words: dict


def read_entries(nodes: list[dict], parent: Entry | None, titles: dict[str, str]) -> list[Entry]:
    """Returns the navigator's rows of one level, with the rows inside each.

    The tutorials' overview gives way to the tutorials in it, as on the boards.
    """
    entries: list[Entry] = []
    group = ""
    for node in nodes:
        if node["type"] == "groupMarker":
            group = node["title"]
        elif node["type"] == "overview":
            tutorials = [child for child in node.get("children", []) if child["type"] == "project"]
            entries += [Entry(child["title"], child["path"], child["type"], group, parent) for child in tutorials]
        else:
            path = node["path"]
            entry = Entry(titles[path] if path in titles else node["title"], path, node["type"], group, parent)
            entry.children = read_entries(node.get("children", []), entry, titles)
            entries.append(entry)
    return entries


def unlisted_entry(address: str, pages: dict[str, dict], entries: dict[str, Entry]) -> Entry:
    """Adds the row of a page that DocC's index leaves out, inside the page that lists it.

    The index leaves out a member of an extension with constraints, such as `freshSpies(_:)`.

    Returns:
        The new row.

    Raises:
        DocsError: The page is in no other page the navigator lists.
    """
    page = pages[address]
    above = page["references"][page["hierarchy"]["paths"][0][-1]]["url"]
    if above not in entries:
        message = f"{address}: neither it nor {above}, which it is in, is in DocC's navigator index"
        raise DocsError(message)
    parent = entries[above]
    identifier = page["identifier"]["url"]
    sections = pages[above].get("topicSections", [])
    group = next((section["title"] for section in sections if identifier in section["identifiers"]), "")
    metadata = page["metadata"]
    entry = Entry(metadata["title"], address, metadata.get("symbolKind", "article"), group, parent)
    places = [place for place, row in enumerate(parent.children) if row.group == group]
    parent.children.insert(places[-1] + 1 if places else len(parent.children), entry)
    return entry


def load_docs(archive: Path) -> Docs:
    """Reads the archive and documentation.toml.

    Raises:
        DocsError: The archive holds no docs, or its products aren't those of documentation.toml.
    """
    data = archive / "data"
    pages = {}
    for path in [data / "documentation.json", *sorted((data / "documentation").rglob("*.json"))]:
        if not path.is_file():
            message = f"{path} is missing: run scripts/build-site.sh docs first"
            raise DocsError(message)
        address = "/" + str(path.relative_to(data).with_suffix(""))
        pages[address] = json.loads(path.read_text(encoding="utf-8"))
    titles = {address: page["metadata"]["title"] for address, page in pages.items()}
    index = json.loads((archive / "index" / "index.json").read_text(encoding="utf-8"))
    roots = [node for node in index["interfaceLanguages"]["swift"] if node.get("path") == PACKAGE_PATH]
    modules = read_entries(roots[0].get("children", []), None, titles) if roots else []
    # A symbol can stand under two headings; its first row is the one its page marks.
    entries: dict[str, Entry] = {}
    for module in modules:
        for entry in module.flat():
            entries.setdefault(entry.path, entry)
    with WORDS.open("rb") as file:
        words = tomllib.load(file)
    names = [module.module for module in modules]
    if sorted(names) != sorted(words["products"]) or not set(names) <= set(PRODUCT_CLASSES):
        message = f"the archive's products are {names}: name the same ones in {WORDS.name} and PRODUCT_CLASSES"
        raise DocsError(message)
    for address in sorted(pages.keys() - entries.keys() - {PACKAGE_PATH}):
        entries[address] = unlisted_entry(address, pages, entries)
    return Docs(pages, modules, entries, words)


def page_link(path: str) -> str:
    """Returns a page's address as an href, with the slash the site serves it under."""
    address, mark, anchor = path.partition("#")
    return html.escape(quote(address.rstrip("/"), safe=URL_PATH_SAFE) + "/" + mark + anchor)


def element_id(anchor: str) -> str:
    """Returns the id attribute that a link to an anchor of DocC's finds."""
    return f'id="{html.escape(anchor)}"'


def is_type(kind: str) -> bool:
    """Returns whether a list shows this kind of page with a letter tile."""
    return kind in KIND_LETTERS


def tile(kind: str) -> str:
    """Returns the letter tile of a kind of symbol, or nothing for the kinds that have none."""
    return f'<span class="docs-tile" aria-hidden="true">{KIND_LETTERS[kind]}</span>' if is_type(kind) else ""


def breakable(title: str) -> str:
    """Returns a title that can wrap after each label of a long function's name."""
    return re.sub(r"(?<=\w):(?=\S)", ":<wbr>", html.escape(title, quote=False))


def product_name(title: str) -> str:
    """Returns a product's name, the part after Understudy in the product's colour."""
    suffix = title.removeprefix("Understudy")
    return f'Understudy<span class="us-product-name">{html.escape(suffix)}</span>' if suffix else html.escape(title)


class PageWriter:
    """Writes one page's HTML from its data.

    Attributes:
        docs: Everything the pages are written from.
        path: The page's address.
        data: The page's data.
    """

    def __init__(self, docs: Docs, path: str) -> None:
        """Starts the page at an address."""
        self.docs = docs
        self.path = path
        self.data = docs.pages[path]
        self.headings: list[tuple[int, str, str]] = []
        self.code_count = 0

    def fail(self, problem: str) -> DocsError:
        """Returns the error that stops the build, naming the page."""
        return DocsError(f"{self.path}: {problem}")

    # Text

    def reference(self, identifier: str) -> dict:
        """Returns what the data says about a page or name this page mentions.

        Raises:
            DocsError: The data says nothing about it, or its page isn't in the archive.
        """
        reference = self.data["references"].get(identifier)
        if reference is None:
            message = f"DocC has no reference for {identifier}"
            raise self.fail(message)
        url = reference.get("url", "")
        if url.startswith(f"{PACKAGE_PATH}/") and url.partition("#")[0] not in self.docs.pages:
            message = f"it links to {url}, which has no page"
            raise self.fail(message)
        return reference

    def inline_reference(self, item: dict) -> str:
        """Returns a link in a sentence: a symbol in the code font, a page by its title."""
        target = self.reference(item["identifier"])
        title = html.escape(target["title"])
        if target["type"] == "unresolvable":
            return f"<code>{title}</code>"
        if target["type"] == "link":
            return f'<a href="{html.escape(target["url"])}">{title}</a>'
        # A product's name reads as a name, not as code.
        if target.get("kind") == "symbol" and target.get("role") == "symbol":
            title = f"<code>{title}</code>"
        return f'<a href="{page_link(target["url"])}">{title}</a>'

    def inline(self, items: list[dict]) -> str:
        """Returns a run of text with its code, emphasis and links.

        Raises:
            DocsError: It holds a kind of text this script doesn't know.
        """
        pieces = []
        for item in items:
            match item["type"]:
                case "text":
                    pieces.append(html.escape(item["text"], quote=False))
                case "codeVoice":
                    pieces.append(f"<code>{html.escape(item['code'], quote=False)}</code>")
                case "strong":
                    pieces.append(f"<strong>{self.inline(item['inlineContent'])}</strong>")
                case "emphasis":
                    pieces.append(f"<em>{self.inline(item['inlineContent'])}</em>")
                case "reference":
                    pieces.append(self.inline_reference(item))
                case kind:
                    message = f"unknown text of kind {kind}"
                    raise self.fail(message)
        return "".join(pieces)

    def plain(self, items: list[dict]) -> str:
        """Returns a run of text without any markup, for the page's description."""
        return html.unescape(re.sub(r"<[^>]+>", "", self.inline(items))).strip()

    # Blocks

    def heading(self, level: int, text: str, anchor: str) -> str:
        """Returns a heading, and keeps it for the phone's list of what is on the page."""
        self.headings.append((level, text, anchor))
        return f"<h{level} {element_id(anchor)}>{html.escape(text, quote=False)}</h{level}>"

    def code_box(self, coloured: str, label: str) -> str:
        """Returns a box of code with its copy button, and a label over it when there is one."""
        self.code_count += 1
        code_id = f"code-{self.code_count}"
        header = f'<p class="docs-code-label">{html.escape(label)}</p>' if label else ""
        return (
            f'<div class="docs-code">{header}'
            f'<button class="us-copy-button docs-copy-button" type="button" data-copy-target="{code_id}">'
            f'<span class="us-copy-icons">{EXAMPLES.COPY_ICON}{EXAMPLES.COPIED_ICON}</span>'
            '<span class="us-copy-label us-visually-hidden">Copy the code</span></button>'
            # The box scrolls sideways when a line is wide, so the keyboard has to reach it.
            f'<pre class="us-code" tabindex="0" role="region" aria-label="Code"><code id="{code_id}">'
            f"{coloured}</code></pre></div>"
        )

    def table(self, rows: list[list[list[dict]]]) -> str:
        """Returns a table whose first row names its columns."""

        def row(cells: list[list[dict]], tag: str) -> str:
            filled = (" ".join(self.inline(block["inlineContent"]) for block in cell) for cell in cells)
            return "<tr>" + "".join(f"<{tag}>{text}</{tag}>" for text in filled) + "</tr>"

        body = "".join(row(cells, "td") for cells in rows[1:])
        return (
            '<div class="docs-table" tabindex="0" role="region" aria-label="Table"><table>'
            f"<thead>{row(rows[0], 'th')}</thead><tbody>{body}</tbody></table></div>"
        )

    def aside(self, block: dict) -> str:
        """Returns a note in its box, its label first and in the note's own sentence.

        Raises:
            DocsError: The note has a style the site has no colour for.
        """
        if block["style"] not in ASIDE_STYLES:
            message = f"unknown aside of style {block['style']}"
            raise self.fail(message)
        label = f'<b class="us-aside-label">{html.escape(block.get("name", block["style"].title()))}</b> '
        content = self.blocks(block["content"])
        if not content.startswith("<p>"):
            message = "an aside starts with something other than a paragraph"
            raise self.fail(message)
        return f'<div class="us-aside us-aside-{block["style"]}">{content.replace("<p>", f"<p>{label}", 1)}</div>'

    def blocks(self, content: list[dict]) -> str:
        """Returns paragraphs, code, lists and the rest, in order.

        Raises:
            DocsError: It holds a kind of block this script doesn't know.
        """
        pieces = []
        for block in content:
            match block["type"]:
                case "paragraph":
                    pieces.append(f"<p>{self.inline(block['inlineContent'])}</p>")
                case "heading":
                    pieces.append(self.heading(block["level"], block["text"], block["anchor"]))
                case "codeListing":
                    code = "\n".join(block["code"])
                    is_swift = block.get("syntax") == "swift"
                    coloured = EXAMPLES.highlight(code) if is_swift else html.escape(code, quote=False)
                    pieces.append(self.code_box(coloured, ""))
                case "unorderedList" | "orderedList" as kind:
                    tag = "ul" if kind == "unorderedList" else "ol"
                    items = "".join(f"<li>{self.blocks(item['content'])}</li>" for item in block["items"])
                    pieces.append(f"<{tag}>{items}</{tag}>")
                case "aside":
                    pieces.append(self.aside(block))
                case "table":
                    pieces.append(self.table(block["rows"]))
                case kind:
                    message = f"unknown content of kind {kind}"
                    raise self.fail(message)
        return "\n".join(pieces)

    # Declarations

    def token(self, token: dict) -> str:
        """Returns one piece of a declaration, coloured, and linked when it names a type here."""
        text = html.escape(token["text"], quote=False)
        if token["kind"] in {"keyword", "attribute"}:
            return f'<span class="us-code-keyword">{text}</span>'
        if "identifier" in token:
            target = self.reference(token["identifier"])
            if "url" in target:
                return f'<a href="{page_link(target["url"])}">{text}</a>'
        return text

    def declaration(self, tokens: list[dict]) -> str:
        """Returns a declaration as coloured code, one parameter a line when it is long."""
        length = sum(len(token["text"]) for token in tokens)
        if length <= DECLARATION_WIDTH:
            return "".join(self.token(token) for token in tokens)
        pieces = []
        depth = 0
        is_named = False
        is_open = False
        for token in tokens:
            starts_name = token["kind"] == "identifier" or token["text"] in {"init", "subscript"}
            is_named = is_named or starts_name
            if token["kind"] != "text" or not is_named:
                pieces.append(self.token(token))
                continue
            for character in token["text"]:
                if character in CLOSING:
                    depth -= 1
                    if depth == 0 and is_open:
                        pieces.append("\n")
                        is_open = False
                        is_named = False
                pieces.append(html.escape(character, quote=False))
                if character in OPENING:
                    depth += 1
                    if depth == 1 and character == "(" and is_named:
                        pieces.append("\n    ")
                        is_open = True
                elif character == "," and depth == 1 and is_open:
                    pieces.append("\n   ")
        return "".join(pieces)

    # Topics

    def short_declaration(self, target: dict, *, is_whole: bool) -> str:
        """Returns a symbol's declaration for a list of topics.

        A function shows its name with its labels, as in `func expect(_:times:) -> Bool`, unless
        two in the list would then read the same: those show their parameters' types.
        """
        tokens = target["fragments"]
        texts = [token["text"] for token in tokens]
        names = [
            position
            for position, token in enumerate(tokens)
            if token["kind"] == "identifier" or token["text"] in {"init", "subscript"}
        ]
        title = target["title"]
        start = names[0] if names else 0
        lead = "".join(self.keyword(token) for token in tokens[:start])
        if is_whole or not names or not title.endswith(")"):
            return lead + html.escape("".join(texts[start:]), quote=False)
        return lead + html.escape(title + self.after_parameters("".join(texts[start:])), quote=False)

    @staticmethod
    def keyword(token: dict) -> str:
        """Returns a word before a symbol's name, in the keyword colour."""
        text = html.escape(token["text"], quote=False)
        return f'<span class="us-code-keyword">{text}</span>' if token["kind"] != "text" else text

    @staticmethod
    def after_parameters(code: str) -> str:
        """Returns what follows a function's parameters, such as ` async -> Input?`."""
        depth = 0
        for position, character in enumerate(code):
            if character in OPENING:
                depth += 1
            elif character in CLOSING:
                depth -= 1
                if depth == 0 and character == ")":
                    return code[position + 1 :]
        return ""

    def topic(self, identifier: str, repeated: set[str]) -> str:
        """Returns one row of a list of topics: the page's name and what it is about."""
        target = self.reference(identifier)
        entry = self.docs.entries.get(target["url"])
        kind = entry.kind if entry else "article"
        text = self.inline(target.get("abstract", []))
        if target.get("required"):
            text = f'<span class="docs-flag">Required</span> {text}'
        if target.get("deprecated"):
            text = f'<span class="docs-flag">Deprecated</span> {text}'
        description = f'<div class="docs-topic-text">{text}</div>' if text else ""
        link = page_link(target["url"])
        if "fragments" not in target:
            title = html.escape(target["title"], quote=False)
            return (
                f'<li class="docs-topic"><span class="docs-topic-icon">{ARTICLE_ICON}</span>'
                f'<div><a href="{link}">{title}</a>{description}</div></li>'
            )
        code = self.short_declaration(target, is_whole=target["title"] in repeated)
        if is_type(kind):
            return (
                f'<li class="docs-topic"><span class="docs-topic-icon">{tile(kind)}</span>'
                f'<div><a href="{link}"><code>{code}</code></a>{description}</div></li>'
            )
        return f'<li class="docs-member"><a href="{link}"><code>{code}</code></a>{description}</li>'

    def topic_list(self, identifiers: list[str]) -> str:
        """Returns a list of topics."""
        titles = [self.reference(identifier)["title"] for identifier in identifiers]
        repeated = {title for title in titles if titles.count(title) > 1}
        rows = "\n".join(self.topic(identifier, repeated) for identifier in identifiers)
        return f'<ul class="docs-topics">\n{rows}\n</ul>'

    def topics(self) -> str:
        """Returns the Topics section, each group under its heading."""
        sections = self.data.get("topicSections", [])
        if not sections:
            return ""
        pieces = [self.heading(2, "Topics", "topics")]
        taken = {anchor for _, _, anchor in self.headings}
        for section in sections:
            anchor = section["anchor"]
            # A group can share its name with a heading of the text, which has the address already.
            anchor = f"topics-{anchor}" if anchor in taken else anchor
            pieces += [self.heading(3, section["title"], anchor), self.topic_list(section["identifiers"])]
        return "\n".join(pieces)

    def relationships(self) -> str:
        """Returns what the type conforms to, or who conforms to it."""
        sections = self.data.get("relationshipsSections", [])
        if not sections:
            return ""
        pieces = [self.heading(3, "Relationships", "relationships")]
        for section in sections:
            names = " ".join(self.inline_reference({"identifier": name}) for name in section["identifiers"])
            title = section["title"].capitalize()
            pieces.append(f'<p class="docs-relationships">{html.escape(title)} {names}</p>')
        return "\n".join(pieces)

    def see_also(self) -> str:
        """Returns the pages an author picked; the navigator already lists the page's neighbours."""
        sections = [section for section in self.data.get("seeAlsoSections", []) if not section.get("generated")]
        if not sections:
            return ""
        lists = [self.topic_list(section["identifiers"]) for section in sections]
        return "\n".join([self.heading(2, "See Also", "see-also"), *lists])

    # Sections

    def parameters(self, section: dict) -> str:
        """Returns the list of a function's parameters."""
        rows = "".join(
            f"<dt><code>{html.escape(parameter['name'])}</code></dt><dd>{self.blocks(parameter['content'])}</dd>"
            for parameter in section["parameters"]
        )
        return f'{self.heading(2, "Parameters", "parameters")}\n<dl class="docs-parameters">{rows}</dl>'

    def primary_sections(self) -> str:
        """Returns the page's own sections: declaration, parameters, mentions and text.

        Raises:
            DocsError: It holds a kind of section this script doesn't know.
        """
        pieces = []
        for section in self.data.get("primaryContentSections", []):
            match section["kind"]:
                case "declarations":
                    codes = [self.declaration(item["tokens"]) for item in section["declarations"]]
                    pieces.append(self.code_box("\n\n".join(codes), "Declaration"))
                case "parameters":
                    pieces.append(self.parameters(section))
                case "mentions":
                    links = [self.inline_reference({"identifier": name}) for name in section["mentions"]]
                    pieces.append(f'<p class="docs-mentions">Mentioned in {", ".join(links)}</p>')
                case "content":
                    pieces.append(self.blocks(section["content"]))
                case kind:
                    message = f"unknown section of kind {kind}"
                    raise self.fail(message)
        return "\n".join(pieces)

    def limits(self) -> str:
        """Returns the lines on where a symbol is there: systems, constraints and deprecation."""
        metadata = self.data["metadata"]
        pieces = []
        if metadata.get("platforms"):
            platforms = " · ".join(f"{item['name']} {item['introducedAt']}+" for item in metadata["platforms"])
            pieces.append(f'<p class="docs-platforms">{html.escape(platforms)}</p>')
        if "conformance" in metadata:
            conformance = metadata["conformance"]
            words = self.inline(conformance["availabilityPrefix"])
            pieces.append(f'<p class="docs-platforms">{words} {self.inline(conformance["constraints"])}</p>')
        if "deprecationSummary" in self.data:
            aside = {"style": "warning", "name": "Deprecated", "content": self.data["deprecationSummary"]}
            pieces.append(self.aside(aside))
        return "\n".join(pieces)

    def on_this_page(self) -> str:
        """Returns the phone's folded list of the page's headings, for a page with several."""
        if len(self.headings) < 2:
            return ""
        rows = "".join(
            f'<li class="docs-contents-{level}"><a href="#{quote(anchor, safe=URL_PATH_SAFE)}">'
            f"{html.escape(text, quote=False)}</a></li>"
            for level, text, anchor in self.headings
        )
        return f'<details class="docs-contents"><summary>On this page</summary><ul>{rows}</ul></details>'

    def breadcrumbs(self, entry: Entry) -> str:
        """Returns the links to what the page is in, then the group it stands under."""
        links = [
            f'<a href="{page_link(above.path)}">{html.escape(above.title, quote=False)}</a>'
            for above in entry.ancestors()
        ]
        if entry.group:
            links.append(f"<span>{html.escape(entry.group, quote=False)}</span>")
        crumbs = '<span aria-hidden="true"> / </span>'.join(links)
        return f'<nav class="docs-breadcrumbs" aria-label="Breadcrumbs">{crumbs}</nav>'

    def neighbours(self, entry: Entry) -> str:
        """Returns an article's links to the articles before and after it."""
        module = self.docs.modules[[item.module for item in self.docs.modules].index(entry.module)]
        reading = [item for item in module.children if item.kind in {"article", "project"}]
        if entry not in reading:
            return ""
        position = reading.index(entry)
        links = []
        for word, place in (("Previous", position - 1), ("Next", position + 1)):
            if 0 <= place < len(reading):
                neighbour = reading[place]
                links.append(
                    f'<a class="docs-{word.lower()}" href="{page_link(neighbour.path)}"><span>{word}</span>'
                    f"{html.escape(neighbour.title, quote=False)}</a>"
                )
        return f'<nav class="docs-neighbours" aria-label="Previous and next">{"".join(links)}</nav>' if links else ""

    # Pages

    def content(self) -> str:
        """Returns the page's content: its heading, its sections and the links at its end."""
        entry = self.docs.entries[self.path]
        metadata = self.data["metadata"]
        kind = f'<p class="docs-kind">{html.escape(metadata["roleHeading"])}</p>'
        title = f"<h1>{breakable(metadata['title'])}</h1>"
        abstract = self.data.get("abstract", [])
        summary = f'<p class="docs-summary">{self.inline(abstract)}</p>' if abstract else ""
        body = [self.primary_sections(), self.topics(), self.relationships(), self.see_also()]
        if entry.parent is None:
            platforms = html.escape(self.docs.words["platforms"])
            words = f'{kind}{title}{summary}<p class="docs-platforms">{platforms}</p>'
            head = [f'<header class="docs-intro"><div>{words}</div>{MASK}</header>']
        else:
            rule = '<span class="docs-rule" aria-hidden="true"></span>'
            head = [self.breadcrumbs(entry), kind, title, summary, self.limits(), rule]
        pieces = [*head, self.on_this_page(), *body, self.neighbours(entry)]
        return "\n".join(piece for piece in pieces if piece)


def package_content(docs: Docs) -> str:
    """Returns the content of /documentation/: where to start, and the three products."""
    package = docs.words["package"]
    tutorial = package["tutorial"]
    cards = []
    for module in docs.modules:
        words = docs.words["products"][module.module]
        title = html.escape(module.title)
        cards.append(
            f'<a class="docs-product {PRODUCT_CLASSES[module.module]}" href="{page_link(module.path)}">'
            f'<span class="docs-product-mark">{MASK}</span><span class="docs-product-body">'
            f'<code>import {title}</code><span class="docs-product-title">{product_name(module.title)}</span>'
            f'<span class="docs-product-text">{html.escape(words["text"])}</span>'
            '<span class="docs-product-more">View API collection&nbsp;&rsaquo;</span></span></a>'
        )
    return f"""<p class="docs-kind">Package</p>
<h1>{html.escape(package["title"])}</h1>
<p class="docs-summary">{html.escape(package["summary"])}</p>
<span class="docs-rule" aria-hidden="true"></span>
<a class="docs-start" href="{html.escape(tutorial["link"])}">
<span class="docs-start-label">Start here</span>
<span class="docs-start-title">{html.escape(tutorial["title"])}</span>
<span class="docs-start-note">{html.escape(tutorial["note"])}</span>
<span class="docs-start-more">Begin&nbsp;&rsaquo;</span></a>
<h2 id="topics">Topics</h2>
<div class="docs-products">
{chr(10).join(cards)}
</div>"""


def navigator_rows(entries: list[Entry], current: Entry) -> str:
    """Returns a level of the navigator, with what is inside the rows the current page is in."""
    pieces = []
    group = ""
    open_rows = current.ancestors()
    for entry in entries:
        if entry.group != group:
            group = entry.group
            pieces.append(f'<li class="docs-navigator-group">{html.escape(group, quote=False)}</li>')
        mark = ' aria-current="page"' if entry is current else ""
        inside = f"\n<ul>\n{navigator_rows(entry.children, current)}\n</ul>\n" if entry in open_rows else ""
        pieces.append(
            f'<li><a href="{page_link(entry.path)}"{mark}>{tile(entry.kind)}'
            f"<span>{breakable(entry.title)}</span></a>{inside}</li>"
        )
    return "\n".join(pieces)


def navigator(docs: Docs, current: Entry | None) -> str:
    """Returns the side list: the product's pages, or the three products on the package's page.

    Args:
        docs: Everything the pages are written from.
        current: The page's own row; None for the package's page.
    """
    close = (
        '<button class="us-bar-button docs-navigator-close" type="button" '
        f'aria-label="Close the navigator">{CLOSE_ICON}</button>'
    )
    switch = ""
    if current is None:
        title = html.escape(docs.words["package"]["title"])
        link = f"{PACKAGE_PATH}/"
        rows = "\n".join(
            f'<li class="docs-navigator-product {PRODUCT_CLASSES[module.module]}">'
            f'<a href="{page_link(module.path)}"><span class="docs-dot"></span>{html.escape(module.title)}</a></li>'
            for module in docs.modules
        )
    else:
        module = [*current.ancestors(), current][0]
        title = html.escape(module.title)
        link = page_link(module.path)
        rows = navigator_rows(module.children, current)
        current_mark = ' aria-current="true"'
        pills = "".join(
            f'<a class="{PRODUCT_CLASSES[item.module]}" href="{page_link(item.path)}"'
            f"{current_mark if item is module else ''}>"
            f"{html.escape(docs.words['products'][item.module]['short'])}</a>"
            for item in docs.modules
        )
        switch = f'<div class="docs-navigator-switch">{pills}</div>\n'
    return f"""<div class="docs-navigator-head"><a href="{link}"><span class="docs-dot"></span>{title}</a>{close}</div>
{switch}<ul class="docs-navigator-list">
{rows}
</ul>
<ul class="docs-navigator-list docs-navigator-results" aria-label="Pages the filter found" hidden></ul>
<p class="docs-navigator-status us-visually-hidden" role="status"></p>
<label class="docs-navigator-filter">{FILTER_ICON}
<input type="search" aria-label="Filter the navigator" placeholder="Filter" autocomplete="off" spellcheck="false">
<kbd aria-hidden="true">/</kbd></label>"""


def write_page(site: Path, path: str, parts: dict[str, str]) -> None:
    """Writes one page, in the frame, at its address in the site folder.

    Args:
        site: The site folder.
        path: The page's address, without the slash at its end.
        parts: What each {{name}} of the frame stands for.
    """
    frame = FRAME.read_text(encoding="utf-8")
    frame = frame[frame.index("<html") :]
    parts = {**parts, "canonical": page_link(path)}
    # One pass, so a page that shows {{braces}} in its text keeps them.
    filled = re.sub(r"\{\{([a-z]+)\}\}", lambda slot: parts[slot[1]], frame)
    folder = site / path.strip("/")
    folder.mkdir(parents=True, exist_ok=True)
    (folder / "index.html").write_text("<!doctype html>\n" + filled, encoding="utf-8")


def write_docs(docs: Docs, site: Path) -> int:
    """Writes every documentation page, and the list the navigator's filter reads.

    Returns:
        How many pages it wrote.

    Raises:
        DocsError: A page holds something this script doesn't know.
    """
    package = docs.words["package"]
    write_page(
        site,
        PACKAGE_PATH,
        {
            "title": "Documentation · Understudy",
            "description": html.escape(package["summary"]),
            "product": "us-product-core",
            "navigator": navigator(docs, None),
            "content": package_content(docs),
        },
    )
    rows = []
    for path, data in docs.pages.items():
        if path == PACKAGE_PATH:
            continue
        entry = docs.entries[path]
        writer = PageWriter(docs, path)
        title = data["metadata"]["title"]
        module = [*entry.ancestors(), entry][0].title
        summary = writer.plain(data.get("abstract", [])) or f"{title}, in the documentation of {module}."
        write_page(
            site,
            path,
            {
                "title": html.escape(f"{title} · {module}" if entry.parent else f"{title} documentation"),
                "description": html.escape(summary),
                "product": PRODUCT_CLASSES[entry.module],
                "navigator": navigator(docs, entry),
                "content": writer.content(),
            },
        )
    for entry in (row for module in docs.modules for row in module.flat()):
        inside = " / ".join(above.title for above in entry.ancestors())
        rows.append(
            {
                "title": entry.title,
                "link": html.unescape(page_link(entry.path)),
                "letter": KIND_LETTERS.get(entry.kind, ""),
                "inside": inside,
                "product": PRODUCT_CLASSES[entry.module],
            }
        )
    listing = json.dumps(rows, ensure_ascii=False, separators=(",", ":"))
    (site / PACKAGE_PATH.strip("/") / "filter.json").write_text(listing, encoding="utf-8")
    return len(docs.pages)


def main() -> int:
    """Writes the pages of the archive into the site folder, both named on the command line.

    Returns:
        0 when every page is written, 1 when one can't be.
    """
    if len(sys.argv) != 3:
        print("usage: build-docs-pages.py <archive> <site folder>", file=sys.stderr)
        return 1
    try:
        count = write_docs(load_docs(Path(sys.argv[1])), Path(sys.argv[2]))
    except DocsError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(f"Wrote {count} documentation pages.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
