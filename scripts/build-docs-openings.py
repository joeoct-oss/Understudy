#!/usr/bin/env python3
#
#  build-docs-openings.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Puts the opening of each documentation page in the page itself, for scripts/build-site.sh.

A page DocC builds is empty until DocC's app has loaded and run, which takes a phone two to three
seconds. This writes what the reader comes for first into it: the title, the summary, the
declaration and the first blocks of text, from the same data the app shows. DocC's app then puts
the whole page in its place, with the same words in the same spots (.us-opening in
site/css/docc.css). A reader without scripts keeps the opening.

Usage: python3 -I scripts/build-docs-openings.py <site folder>
"""

import json
import re
import sys
from html import escape
from pathlib import Path
from typing import Any

EMPTY_APP = '<div id="app"></div>'
# Enough to fill a tall phone's screen; the rest waits for DocC's app.
MOST_BLOCKS = 5

# One of the objects in DocC's data.
Node = dict[str, Any]


def name_html(name: str) -> str:
    """Returns a name from the code, able to wrap between its words and before a dot."""
    return re.sub(r"(?<=[a-z0-9])(?=[A-Z])|(?<=\w)(?=\.)", "<wbr>", escape(name))


def inline_html(content: list[Node], references: dict[str, Node]) -> str:
    """Returns DocC's inline content (text, code, links, emphasis) as HTML."""
    parts = []
    for node in content:
        match node:
            case {"type": "text", "text": str(text)}:
                parts.append(escape(text))
            case {"type": "codeVoice", "code": str(code)}:
                parts.append(f"<code>{name_html(code)}</code>")
            case {"type": "emphasis" | "strong" as kind, "inlineContent": list(inner)}:
                tag = "em" if kind == "emphasis" else "strong"
                parts.append(f"<{tag}>{inline_html(inner, references)}</{tag}>")
            case {"type": "reference", "identifier": str(identifier)}:
                parts.append(reference_html(references.get(identifier, {})))
            case _:
                # An image or a kind DocC adds later: the app shows it a moment after.
                continue
    return "".join(parts)


def reference_html(reference: Node) -> str:
    """Returns a link to what a reference names, or its title alone when it has no address."""
    name = str(reference.get("title", ""))
    title = f"<code>{name_html(name)}</code>" if reference.get("kind") == "symbol" else escape(name)
    if "url" not in reference:
        return title
    return f'<a href="{escape(str(reference["url"]))}">{title}</a>'


def block_html(block: Node, references: dict[str, Node]) -> str | None:
    """Returns one of DocC's blocks as HTML, or None for a kind an opening stops before."""
    match block:
        case {"type": "paragraph", "inlineContent": list(content)}:
            return f"<p>{inline_html(content, references)}</p>"
        case {"type": "heading", "text": str(text), "level": int(level)}:
            return f"<h{level}>{escape(text)}</h{level}>"
        case {"type": "codeListing", "code": list(lines)}:
            return f"<pre><code>{escape(chr(10).join(lines))}</code></pre>"
        case {"type": "unorderedList", "items": list(items)}:
            texts = [
                "".join(filter(None, (block_html(part, references) for part in item["content"]))) for item in items
            ]
            return f"<ul>{''.join(f'<li>{text}</li>' for text in texts)}</ul>"
        case _:
            return None


def opening_html(data: Node) -> str:
    """Returns the opening of the page that DocC's data describes."""
    metadata = data["metadata"]
    references = data.get("references", {})
    parts = []
    if "roleHeading" in metadata:
        parts.append(f'<p class="us-opening-kind">{escape(metadata["roleHeading"])}</p>')
    parts.append(f"<h1>{name_html(metadata['title'])}</h1>")
    if data.get("abstract"):
        parts.append(f'<p class="us-opening-summary">{inline_html(data["abstract"], references)}</p>')
    blocks = []
    for section in data.get("primaryContentSections", []):
        if section["kind"] == "declarations":
            code = "".join(token["text"] for token in section["declarations"][0]["tokens"])
            parts.append(f'<pre class="us-opening-declaration"><code>{escape(code)}</code></pre>')
        elif section["kind"] == "content":
            blocks = section["content"]
            break
        else:
            # A table of parameters, or the pages that mention this one, comes before the text.
            break
    for block in blocks[:MOST_BLOCKS]:
        block_text = block_html(block, references)
        if block_text is None:
            break
        parts.append(block_text)
    has_path = any(data.get("hierarchy", {}).get("paths", []))
    path_class = " us-opening-has-path" if has_path else ""
    return f'<div class="us-opening{path_class}">{"".join(parts)}</div>'


def main() -> int:
    """Writes the openings into the site in the folder named on the command line.

    Returns:
        0 when every documentation page has its opening, 1 when there is no page to give one.
    """
    if len(sys.argv) != 2:
        print("usage: build-docs-openings.py <site folder>", file=sys.stderr)
        return 1
    site = Path(sys.argv[1])
    count = 0
    for path in sorted((site / "documentation").rglob("index.html")):
        page = path.read_text(encoding="utf-8")
        address = path.parent.relative_to(site)
        data_path = site / "data" / address.with_name(f"{address.name}.json")
        if EMPTY_APP not in page or not data_path.is_file():
            print(f"error: /{address}/ isn't a page of DocC's with its data beside it", file=sys.stderr)
            return 1
        opening = opening_html(json.loads(data_path.read_text(encoding="utf-8")))
        path.write_text(page.replace(EMPTY_APP, f'<div id="app">{opening}</div>', 1), encoding="utf-8")
        count += 1
    if count == 0:
        print(f"error: {site} has no documentation pages", file=sys.stderr)
        return 1
    print(f"Put the opening of {count} documentation pages in the pages.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
