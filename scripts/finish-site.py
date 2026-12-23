#!/usr/bin/env python3
#
#  finish-site.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Finishes the built website: the last step of scripts/build-site.sh, over every page.

- Every page gets its shared parts: each `site:<name>` HTML comment gives way to
  site/templates/<name>.html, so the top bar and the appearance script have one home.
- The top bar marks the link of the section the page is in.
- Each stylesheet's `@import "parts/..."` line gives way to that file, so a page loads one file.
- Stylesheets lose their comments and spare spaces, a third of what a reader would download.
- The site's own fonts, stylesheets and scripts get a hash of their content in their name, so
  browsers can keep them for good (site/_headers).

It fails, naming the page, when a page can't take its parts.

Usage: python3 -I scripts/finish-site.py <site folder>
"""

import hashlib
import re
import shutil
import sys
from pathlib import Path

TEMPLATES = Path(__file__).resolve().parent.parent / "site" / "templates"
MARKER = re.compile(r"<!-- site:([a-z-]+) -->")
CSS_IMPORT = re.compile(r'^@import "(parts/[a-z-]+\.css)";\n', re.MULTILINE)
FILE_COMMENT = re.compile(r"\A\s*(?:<!--.*?-->|/\*.*?\*/)\s*", re.DOTALL)
BODY_TAG = re.compile(r"<body\b[^>]*>")
# A comment, or a quoted string, which is the group: one can hold what looks like the other.
CSS_COMMENT_OR_STRING = re.compile(r"""/\*.*?\*/|("(?:\\.|[^"\\])*"|'(?:\\.|[^'\\])*')""", re.DOTALL)
OWN_FILE = re.compile(r'(?<=")/(?:fonts|css|js)/[^"]+(?=")')
SECTIONS = ("documentation", "tutorials", "examples")


class SiteError(Exception):
    """The built site can't be finished; the message names the file."""


def template(name: str) -> str:
    """Returns a template's HTML without its file comment.

    Raises:
        SiteError: There is no template of that name.
    """
    path = TEMPLATES / f"{name}.html"
    if not path.is_file():
        message = f"site/templates has no {name}.html"
        raise SiteError(message)
    return FILE_COMMENT.sub("", path.read_text(encoding="utf-8")).rstrip()


def top_bar(section: str) -> str:
    """Returns the top bar for a page, with the link of the page's section marked.

    Args:
        section: The first part of the page's address, such as examples; empty for the home page.

    Raises:
        SiteError: The bar has no link to the section to mark.
    """
    bar = template("top-bar")
    # The documentation's bar spans the window and has the navigator's button.
    if section == "documentation":
        bar = bar.replace('class="us-top-bar"', 'class="us-top-bar us-top-bar-docs"', 1)
    if section in SECTIONS:
        bar, count = re.subn(rf'<a href="/{section}/', rf'<a aria-current="page" href="/{section}/', bar, count=1)
        if count == 0:
            message = f"the top bar has no link to /{section}/"
            raise SiteError(message)
    return bar


def finish_page(page: str, section: str) -> str:
    """Returns a page with each site: comment replaced by its part."""

    def part(marker: re.Match[str]) -> str:
        name = marker[1]
        return top_bar(section) if name == "top-bar" else template(name)

    return MARKER.sub(part, page)


def finish_pages(site: Path) -> int:
    """Finishes every page of the site in place.

    Returns:
        How many pages it finished.

    Raises:
        SiteError: A page can't take its parts, or there is no page.
    """
    count = 0
    for path in sorted(site.rglob("*.html")):
        address = path.relative_to(site)
        section = address.parts[0] if len(address.parts) > 1 else ""
        try:
            finished = finish_page(path.read_text(encoding="utf-8"), section)
        except SiteError as error:
            message = f"{address}: {error}"
            raise SiteError(message) from error
        if 'class="us-top-bar' not in finished:
            message = f"{address}: has no top bar: add the site:top-bar comment"
            raise SiteError(message)
        path.write_text(finished, encoding="utf-8")
        count += 1
    if count == 0:
        message = f"found no pages in {site}"
        raise SiteError(message)
    return count


def join_stylesheets(site: Path) -> None:
    """Puts each imported part in its stylesheet, then removes the parts.

    Raises:
        SiteError: A stylesheet imports a part that isn't there.
    """
    folder = site / "css"
    for path in sorted(folder.glob("*.css")):

        def part(statement: re.Match[str]) -> str:
            source = folder / statement[1]
            if not source.is_file():
                message = f"a stylesheet imports {statement[1]}, which isn't in site/css"
                raise SiteError(message)
            return FILE_COMMENT.sub("", source.read_text(encoding="utf-8"))

        path.write_text(CSS_IMPORT.sub(part, path.read_text(encoding="utf-8")), encoding="utf-8")
    shutil.rmtree(folder / "parts")


def shrink_rules(rules: str) -> str:
    """Takes the space that means nothing, and each last semicolon, out of CSS with no string in it.

    The space before a colon stays: "a :hover" and "a:hover" aren't the same selector.
    """
    rules = re.sub(r"\s+", " ", rules)
    rules = re.sub(r" ?([{};,]) ?", r"\1", rules)
    return rules.replace(": ", ":").replace(";}", "}")


def shrink_stylesheets(site: Path) -> None:
    """Takes the comments and the spare spaces out of every stylesheet."""
    for path in site.glob("css/*.css"):
        styles = CSS_COMMENT_OR_STRING.sub(lambda found: found[1] or "", path.read_text(encoding="utf-8"))
        # With one group, every second piece is a string, which stays as it is.
        pieces = CSS_COMMENT_OR_STRING.split(styles)
        pieces[::2] = [shrink_rules(rules) for rules in pieces[::2]]
        path.write_text("".join(pieces).strip() + "\n", encoding="utf-8")


def hash_names(site: Path) -> int:
    """Renames the site's own fonts, stylesheets and scripts after their content, in every link too.

    Fonts go first, since a stylesheet that names a renamed font has new content too.

    Returns:
        How many files it renamed.
    """
    renamed: dict[str, str] = {}

    def with_new_names(text: str) -> str:
        return OWN_FILE.sub(lambda link: renamed.get(link[0], link[0]), text)

    for pattern in ("fonts/*.woff2", "css/*.css", "js/*.js"):
        for path in sorted(site.glob(pattern)):
            if path.suffix != ".woff2":
                path.write_text(with_new_names(path.read_text(encoding="utf-8")), encoding="utf-8")
            digest = hashlib.sha256(path.read_bytes()).hexdigest()[:8]
            target = path.with_name(f"{path.stem}.{digest}{path.suffix}")
            path.rename(target)
            renamed[f"/{path.relative_to(site)}"] = f"/{target.relative_to(site)}"
    for path in site.rglob("*.html"):
        path.write_text(with_new_names(path.read_text(encoding="utf-8")), encoding="utf-8")
    return len(renamed)


def main() -> int:
    """Finishes the site in the folder named on the command line.

    Returns:
        0 when every page is finished, 1 when one can't be.
    """
    if len(sys.argv) != 2:
        print("usage: finish-site.py <site folder>", file=sys.stderr)
        return 1
    site = Path(sys.argv[1])
    try:
        page_count = finish_pages(site)
        join_stylesheets(site)
        shrink_stylesheets(site)
        hashed_count = hash_names(site)
    except SiteError as error:
        print(f"error: {error}", file=sys.stderr)
        return 1
    print(f"Finished {page_count} pages; hashed {hashed_count} files.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
