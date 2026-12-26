#!/usr/bin/env python3
#
#  check-stored-defaults.py
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Checks that no stored instance property in Swift code has a default value.

This is a shared file. Its home is engineering-standards' swift/ folder, and each Swift repository
holds an unchanged copy at scripts/check-stored-defaults.py, so change it only in
engineering-standards.

It is the owner of the shared rule in .claude/rules/swift-style.md, Values: "A stored instance
property has no default value". SwiftLint can't own it: a regular expression can't tell a
property from a local variable. This script tracks which braces open a type body instead:

- A finding is a `let` or `var` declared directly in the body of a `struct`, `class`, `actor` or
  `enum`, at any nesting, with `=` before the end of its declaration, such as
  `private var routes: [Key: Route] = [:]` or `let pageSize = 20`. Its line and column are those
  of `let` or `var`.
- `static` and `class` properties are not instance properties, so a `static let` constant is
  never a finding.
- A property wrapper or macro that takes its first value from the declaration
  (STARTED_AT_DECLARATION below): a SwiftUI one the view starts itself, or a test double's recorded
  property. On the declaration's line or on attribute-only lines above it, it is not a finding.
- In a class that inherits from a UIKit or AppKit view, view controller or cell, a `let` whose
  value is built in a closure called in place, `= { ... }()`, or by a UIKit or AppKit
  initializer, such as `= UILabel()`, is a subview and not a finding.
- A `lazy var` is SwiftLint's `no_lazy_var` finding, not this script's.
- An optional `var` with no `=` starts as `nil` without a default written, and isn't a finding.
- A property whose default is itself the case under test, such as a fixture for a macro that
  reads declarations, gives its reason in the comment lines just above it, in words that start
  "Default because". Attribute-only lines may sit between. It is not a finding.
- A declaration whose attribute, type or value goes on over several lines is read as one.
- Comments, string literals and `#/.../#` regex literals are skipped, and so is an extension's
  body, which can't hold stored properties.

It reads the files SwiftLint lints: the `included:` and `excluded:` lists of the repository's
.swiftlint.yml, from the repository root. Each finding prints as `path:line:column: error:
message`, the way SwiftLint prints one, and any finding exits 1.

Usage: python3 -I scripts/check-stored-defaults.py                     checks every file
                                                                         SwiftLint lints
       python3 -I scripts/check-stored-defaults.py --files-from-stdin  checks only the files
                                                                         named on stdin, one a
                                                                         line, but none the
                                                                         `excluded:` list names
       python3 -I scripts/check-stored-defaults.py --self-check        runs its own cases
"""

import fnmatch
import re
import sys
from dataclasses import dataclass
from pathlib import Path

# The SwiftLint settings file that names the folders to check.
SWIFTLINT_SETTINGS = ".swiftlint.yml"
# The property wrappers and macros that take their first value from the declaration: SwiftUI's,
# which a view starts itself, and the test-double ones whose declared value is what they record
# (`@Recorded`, `@SpiedProperty`), as stored_var_needs_reason in swiftlint.yml exempts them too.
STARTED_AT_DECLARATION = (
    "State",
    "StateObject",
    "FocusState",
    "GestureState",
    "AppStorage",
    "SceneStorage",
    "ScaledMetric",
    "Previewable",
    "Recorded",
    "SpiedProperty",
)
STARTED_WRAPPER = re.compile(r"@(?:SwiftUI\.)?(?:" + "|".join(STARTED_AT_DECLARATION) + r")\b")
# A type whose body can hold stored properties, after its attributes and modifiers.
TYPE_DECLARATION = re.compile(
    r"^[\x20\t]*(?:@[\w.]+(?:\((?:[^()\n]|\([^()\n]*\))*\))?[\x20\t]+)*"
    r"(?:(?:public|private|fileprivate|internal|package|open|final|indirect|nonisolated)[\x20\t]+)*"
    r"(?P<kind>struct|class|actor|enum)[\x20\t]+(?!func\b|var\b|let\b)(?P<name>`?\w+`?)(?P<rest>[^\n]*)$",
    re.MULTILINE,
)
# A line that starts another declaration or statement, so it can't continue a type's header.
OTHER_START = re.compile(r"^[\x20\t]*(?:let|var|func|init|case|return|typealias|subscript|deinit)\b")
# A UIKit or AppKit view, view controller or cell in an inheritance clause.
PLATFORM_VIEW = re.compile(r"\b(?:UI|NS)\w*(?:View|ViewController|Cell|Controller)\b")
# A stored property's declaration up to its `=`; the type annotation holds no `{` or `=`.
PROPERTY = re.compile(
    r"^(?P<indent>[\x20\t]*)(?P<attributes>(?:@[\w.]+(?:\((?:[^()\n]|\([^()\n]*\))*\))?[\x20\t]+)*)"
    r"(?P<modifiers>(?:(?:public|private|fileprivate|internal|package|open|final|static|class|override"
    r"|weak|unowned|lazy|nonisolated|dynamic|required)(?:\([\w]+\))?[\x20\t]+)*)"
    r"(?P<keyword>let|var)[\x20\t]+(?P<name>`?\w+`?)[\x20\t]*(?::[^={\n]*)?=(?!=)[\x20\t]*(?P<value>[^\n]*)$"
)
# A line that holds only attributes, which belong to the declaration below it.
ATTRIBUTES_ONLY = re.compile(r"^[\x20\t]*(?:@[\w.]+(?:\((?:[^()\n]|\([^()\n]*\))*\))?[\x20\t]*)+$")
# The written reason that keeps a default: a comment line above the property that starts with it.
REASON = re.compile(r"^[\x20\t]*//+[\x20\t]*default because\b", re.IGNORECASE)
# A comment line, or an attribute-only line, that may sit between the reason and the property.
ABOVE = re.compile(r"^[\x20\t]*(?://|(?:@[\w.]+(?:\((?:[^()\n]|\([^()\n]*\))*\))?[\x20\t]*$))")
# A subview's value when a UIKit or AppKit initializer makes it.
SUBVIEW_VALUE = re.compile(r"^(?:UI|NS)\w+\(")
# A line that goes on with the declaration above it: its default value, or more of its type. Blank
# lines may sit between, since a comment there is blank in the code this reads.
CONTINUED = re.compile(r"\s*(?:=(?!=)|->|&|(?:async|throws)\b)")
# The end of a line whose declaration goes on: before a type, or inside one.
UNFINISHED = re.compile(r"(?::|->|&)\s*$")
# The innermost brackets with what they hold.
BRACKETS = re.compile(r"\([^()\[\]]*\)|\[[^()\[\]]*\]")


@dataclass
class Body:
    """One open brace: whether it opens a type body, and whether that type is a platform view."""

    is_type: bool
    is_platform_view: bool


@dataclass
class Finding:
    """A stored property with a default value, by its 1-based line and column."""

    line: int
    column: int
    name: str


def string_end(text: str, start: int) -> int:
    """Returns the index just past the string literal that opens at start.

    Handles `#` raw delimiters, triple quotes, escapes and interpolations, which may hold
    strings of their own.
    """
    rest = text[start:]
    hashes = len(rest) - len(rest.lstrip("#"))
    quote_at = start + hashes
    quotes = '"""' if text.startswith('"""', quote_at) else '"'
    closing = quotes + "#" * hashes
    escape = "\\" + "#" * hashes
    index = quote_at + len(quotes)
    while index < len(text):
        if text.startswith(escape + "(", index):
            index = interpolation_end(text, index + len(escape) + 1)
        elif text.startswith(escape, index):
            index += len(escape) + 1
        elif text.startswith(closing, index):
            return index + len(closing)
        elif quotes == '"' and text[index] == "\n":
            return index
        else:
            index += 1
    return index


def interpolation_end(text: str, index: int) -> int:
    """Returns the index just past the `)` closing an interpolation whose code starts at index."""
    depth = 1
    while index < len(text) and depth > 0:
        if text[index] == '"' or (text[index] == "#" and literal_opens(text, index)):
            index = string_end(text, index)
            continue
        if text[index] == "#" and (end := regex_end(text, index)) > index:
            index = end
            continue
        if text.startswith(("//", "/*"), index):
            index = comment_end(text, index)
            continue
        if text[index] == "(":
            depth += 1
        elif text[index] == ")":
            depth -= 1
        index += 1
    return index


def literal_opens(text: str, index: int) -> bool:
    """Says whether a string literal, raw or not, opens at index."""
    return text[index:].lstrip("#").startswith('"')


def regex_end(text: str, start: int) -> int:
    """Returns the index just past the `#/.../#` regex literal that opens at start, or start.

    It is start when no regex literal opens there, or when the one that opens never closes.
    """
    rest = text[start:]
    hashes = len(rest) - len(rest.lstrip("#"))
    if hashes == 0 or not rest.startswith("/", hashes):
        return start
    closing = "/" + "#" * hashes
    index = start + hashes + 1
    while index < len(text):
        if text[index] == "\\":
            # An escaped slash is part of the pattern, even with a # after it.
            index += 2
        elif text.startswith(closing, index):
            return index + len(closing)
        else:
            index += 1
    return start


def comment_end(text: str, start: int) -> int:
    """Returns the index just past the comment that opens at start, block comments nested."""
    if text.startswith("//", start):
        newline = text.find("\n", start)
        return len(text) if newline < 0 else newline
    depth = 0
    index = start
    while index < len(text):
        if text.startswith("/*", index):
            depth += 1
            index += 2
        elif text.startswith("*/", index):
            depth -= 1
            index += 2
            if depth == 0:
                return index
        else:
            index += 1
    return index


def blanked(text: str) -> str:
    """Returns the code with every comment, string and regex literal turned into spaces, lines kept.

    A literal keeps its opening character, so `= "text"` still reads as a value that is set.
    """
    pieces: list[str] = []
    index = 0
    while index < len(text):
        if text.startswith(("//", "/*"), index):
            end = comment_end(text, index)
            kept = ""
        elif text[index] in '"#' and literal_opens(text, index):
            end = string_end(text, index)
            kept = '"'
        elif text[index] == "#" and (end := regex_end(text, index)) > index:
            kept = "#"
        else:
            pieces.append(text[index])
            index += 1
            continue
        removed = text[index:end]
        pieces.append(kept + re.sub(r"[^\n]", " ", removed[len(kept) :]))
        index = end
    return "".join(pieces)


def body_kind(header: str) -> Body:
    """Returns what the brace that ends header opens: a type body, or any other block."""
    lines = header.split("\n")
    for position in range(len(lines) - 1, -1, -1):
        match = TYPE_DECLARATION.match(lines[position])
        if match:
            continuation = lines[position + 1 :]
            if any(OTHER_START.match(line) for line in continuation):
                break
            inheritance = " ".join([match.group("rest"), *continuation])
            is_view = match.group("kind") == "class" and PLATFORM_VIEW.search(inheritance) is not None
            return Body(is_type=True, is_platform_view=is_view)
        if OTHER_START.match(lines[position]):
            break
    return Body(is_type=False, is_platform_view=False)


def opens_type(declaration: str) -> bool:
    """Says whether the declaration's type has a `<` that isn't closed yet.

    What brackets hold is left out: a `<` in an attribute's arguments can be a comparison.
    """
    removed = 1
    while removed:
        declaration, removed = BRACKETS.subn("", declaration)
    if re.search(r"(?<![=!<>])=(?!=)", declaration):
        return False
    return declaration.count("<") > declaration.replace("->", "").count(">")


def is_complete(code: str, start: int, end: int) -> bool:
    """Says whether the declaration from start ends with the line that ends at end."""
    goes_on = UNFINISHED.search(code, start, end) or CONTINUED.match(code, end + 1)
    return not goes_on and not opens_type(code[start:end])


def declaration_at(code: str, start: int) -> str:
    """Returns the line that starts at start, with the lines that go on with it, as one line.

    A line goes on while a bracket it opened is open, `<` before the default value too, and where
    UNFINISHED ends it or CONTINUED starts the next one. Each line break is a space, so an index
    in it is the same in the code.
    """
    nesting = 0
    index = start
    while index < len(code):
        character = code[index]
        if character in "([":
            nesting += 1
        elif character in ")]":
            nesting -= 1
        elif character == "\n" and nesting <= 0 and is_complete(code, start, index):
            break
        index += 1
    return code[start:index].replace("\n", " ")


def is_called_closure(code: str, start: int) -> bool:
    """Says whether the value at start is a closure called in place, `{ ... }()`."""
    depth = 0
    for index in range(start, len(code)):
        if code[index] == "{":
            depth += 1
        elif code[index] == "}":
            depth -= 1
        if depth == 0:
            return index > start and code[index + 1 :].lstrip(" \t").startswith("(")
    return False


def is_exempt(match: re.Match[str], attributes_above: str, body: Body, *, called_closure: bool) -> bool:
    """Says whether a matched property with a default value is one the rule allows.

    called_closure is whether its value is a closure called in place.
    """
    modifiers = match.group("modifiers").split()
    if {"static", "class", "lazy"} & set(modifiers):
        return True
    if STARTED_WRAPPER.search(match.group("attributes") + " " + attributes_above):
        return True
    is_built = called_closure or SUBVIEW_VALUE.match(match.group("value")) is not None
    return body.is_platform_view and match.group("keyword") == "let" and is_built


def attributes_for_next(attributes_above: str, line: str) -> str:
    """Returns the attributes the next line's declaration carries, after reading line.

    Attribute lines stack, and a comment between them and the property, blank in the code
    this reads, keeps them; any other line starts a new declaration.
    """
    if ATTRIBUTES_ONLY.match(line):
        return attributes_above + " " + line
    return attributes_above if not line.strip() else ""


def has_reason(lines: list[str], index: int) -> bool:
    """Says whether the comment lines just above line index, 0-based, give the default's reason."""
    above = index - 1
    while above >= 0 and ABOVE.match(lines[above]):
        if REASON.match(lines[above]):
            return True
        above -= 1
    return False


def default_at(code: str, start: int, attributes_above: str, body: Body) -> tuple[int, str] | None:
    """Returns the index of a property's `let` or `var` and its name, when the rule refuses it.

    It is the property declared on the line at start, directly in a type body, with a default value.
    """
    match = PROPERTY.match(declaration_at(code, start))
    if match is None:
        return None
    called = is_called_closure(code, start + match.start("value"))
    if is_exempt(match, attributes_above, body, called_closure=called):
        return None
    return start + match.start("keyword"), match.group("name").strip("`")


def findings_in(text: str) -> list[Finding]:
    """Returns every stored instance property with a default value in one file's text."""
    code = blanked(text)
    text_lines = text.split("\n")
    findings: list[Finding] = []
    bodies: list[Body] = []
    header_start = 0
    # The brackets open at this point, counted from the innermost brace, and the counts outside it.
    nesting = 0
    outer_nesting: list[int] = []
    attributes_above = ""
    # The first line of each attribute above, since the comment with a reason can end at any.
    attribute_lines: list[int] = []
    line_start = 0
    for index, line in enumerate(code.split("\n")):
        if bodies and bodies[-1].is_type and nesting == 0:
            refused = default_at(code, line_start, attributes_above, bodies[-1])
            if refused and not any(has_reason(text_lines, above) for above in (index, *attribute_lines)):
                keyword, name = refused
                line_number = code.count("\n", 0, keyword) + 1
                findings.append(Finding(line_number, keyword - code.rfind("\n", 0, keyword), name))
            attributes_above = attributes_for_next(attributes_above, declaration_at(code, line_start))
            attribute_lines = [*attribute_lines, index] if attributes_above else []
        for offset, character in enumerate(line):
            if character in "([":
                nesting += 1
            elif character in ")]":
                nesting = max(nesting - 1, 0)
            elif character == "{":
                bodies.append(body_kind(code[header_start : line_start + offset]))
                outer_nesting.append(nesting)
                nesting = 0
                header_start = line_start + offset + 1
            elif character in "};":
                if character == "}" and bodies:
                    bodies.pop()
                    nesting = outer_nesting.pop()
                header_start = line_start + offset + 1
        line_start += len(line) + 1
    return findings


def setting_list(settings: str, key: str) -> list[str]:
    """Returns the block list under a top-level key of a simple YAML file, such as `included:`."""
    entries: list[str] = []
    in_list = False
    for line in settings.splitlines():
        if re.match(rf"^{key}:\s*$", line):
            in_list = True
        elif in_list and re.match(r"^\s+-\s+", line):
            entries.append(re.sub(r"^\s+-\s+", "", line).strip().strip("'\""))
        elif in_list and line.strip() and not line.lstrip().startswith("#"):
            in_list = False
    return entries


def is_excluded(path: Path, patterns: list[str]) -> bool:
    """Says whether the path, or a folder above it, matches one of the excluded patterns."""
    candidates = [path.as_posix(), *(parent.as_posix() for parent in path.parents)]
    return any(fnmatch.fnmatchcase(candidate, pattern.rstrip("/")) for candidate in candidates for pattern in patterns)


def excluded_paths(root: Path) -> list[str]:
    """Returns the `excluded:` list of the root's .swiftlint.yml, or none without that file."""
    settings = root / SWIFTLINT_SETTINGS
    return setting_list(settings.read_text(encoding="utf-8"), "excluded") if settings.is_file() else []


def repository_path(file: Path) -> Path:
    """Returns the file's path from the working folder, where `excluded:` patterns start."""
    try:
        return file.resolve().relative_to(Path.cwd().resolve())
    except ValueError:
        return file


def linted_files(root: Path) -> list[Path]:
    """Returns the Swift files that the root's .swiftlint.yml includes and doesn't exclude."""
    settings = (root / SWIFTLINT_SETTINGS).read_text(encoding="utf-8")
    included = setting_list(settings, "included")
    excluded = setting_list(settings, "excluded")
    if not included:
        raise ValueError(f"{SWIFTLINT_SETTINGS} has no included: list to name the Swift paths")
    files: set[Path] = set()
    for entry in included:
        path = Path(entry)
        found = [path] if path.suffix == ".swift" else sorted(path.rglob("*.swift"))
        files.update(file for file in found if file.is_file() and not is_excluded(file, excluded))
    return sorted(files)


def report(files: list[Path]) -> int:
    """Prints each finding in the files and returns 1 when there is one, else 0."""
    count = 0
    for file in files:
        for finding in findings_in(file.read_text(encoding="utf-8")):
            count += 1
            print(
                f"{file}:{finding.line}:{finding.column}: error: Stored property `{finding.name}` has a default "
                "value; set it in the initializer, or make a constant a `static let` "
                "(stored_property_default)",
                file=sys.stderr,
            )
    if count:
        print(f"error: {count} stored properties have a default value.", file=sys.stderr)
        return 1
    print(f"check-stored-defaults: {len(files)} files, no stored property with a default value")
    return 0


# Each case: a name, Swift source, and the property names it should report, in order.
CASES = [
    (
        "a struct's and a class's defaults",
        (
            "struct A {\n    let size = 20\n    var rows: [Int] = []\n}\n"
            "final class B {\n    private let lock = NSLock()\n}\n"
        ),
        ["size", "rows", "lock"],
    ),
    (
        "no default, a computed property, an observer",
        (
            "struct A {\n    let size: Int\n    var count: Int {\n"
            "        size == 1 ? 1 : 0\n    }\n    var name: String {\n        didSet { }\n    }\n}\n"
        ),
        [],
    ),
    (
        "a stored property with an observer and a default",
        'class A {\n    var name = "" {\n        didSet { }\n    }\n}\n',
        ["name"],
    ),
    (
        "locals in a function, an init and a closure",
        (
            "struct A {\n    let size: Int\n    init() {\n"
            "        let start = 1\n        size = start\n    }\n    func load() {\n        var total = 0\n"
            "        let run = {\n            let inner = 2\n        }\n    }\n}\n"
        ),
        [],
    ),
    (
        "static and class properties",
        (
            "enum Limits {\n    static let pageSize = 20\n    static var shared = 1\n}\n"
            'class A {\n    class var name: String {\n        "a"\n    }\n    nonisolated static let key = 1\n}\n'
        ),
        [],
    ),
    (
        "wrappers that start at the declaration",
        (
            "struct V: View {\n    @State private var isShown = false\n"
            "    @SwiftUI.State var count = 0\n    @Previewable\n    @State var picked = 1\n"
            "    @Environment(\\.dismiss) private var dismiss\n    @ObservationIgnored private var cache = 1\n"
            '    @Recorded var user = "ana"\n    @SpiedProperty var theme: String = "light"\n}\n'
        ),
        ["cache"],
    ),
    (
        "UIKit subviews",
        (
            "final class Cell: UITableViewCell {\n    private let title = UILabel()\n"
            "    private let stack: UIStackView = {\n        UIStackView()\n    }()\n    private let count = 0\n}\n"
        ),
        ["count"],
    ),
    (
        "a UIKit-built value outside a view stays a finding",
        "final class Model {\n    let title = UILabel()\n}\n",
        ["title"],
    ),
    (
        "nested types, extensions and protocols",
        (
            "struct Outer {\n    struct Inner {\n        let size = 1\n    }\n"
            "}\nextension Outer {\n    static let other = 2\n    var computed: Int {\n        let local = 3\n"
            "        return local\n    }\n}\nprotocol Named {\n    var name: String { get }\n}\n"
        ),
        ["size"],
    ),
    (
        "comments, strings and a multi-line header",
        (
            "struct A:\n    Equatable,\n    Sendable\n{\n"
            '    // let commented = 1\n    let text: String\n    let quote = "}{ let fake = 1"\n'
            '    let block = """\n        let fake = 2 {\n        """\n}\n'
        ),
        ["quote", "block"],
    ),
    (
        "an init's parameter defaults and a call's arguments",
        (
            "struct A {\n    let size: Int\n    init(\n"
            "        size: Int = 1\n    ) {\n        self.size = size\n    }\n}\n"
        ),
        [],
    ),
    (
        "lazy is SwiftLint's, and an attribute above a finding",
        "class A {\n    lazy var cache = 1\n    @ObservationIgnored\n    private var seen = 0\n}\n",
        ["seen"],
    ),
    (
        "a written reason keeps a default",
        (
            "struct Fixture {\n    // `var` because the macro reads it.\n    // Default because the macro skips a\n"
            "    // property with a default.\n    @SampleDefault(3)\n    var rows = 1\n"
            "    // Only a note.\n    let kind = 2\n    // No default because the caller sets it.\n"
            "    let size = 3\n}\n"
        ),
        ["kind", "size"],
    ),
    (
        "a wrapper on an attribute line further up, or above a comment",
        (
            "struct V: View {\n    @Previewable\n    @MainActor\n    @State var picked = 1\n"
            "    @State\n    // Shown on the first launch.\n    var isShown = false\n"
            "    @State\n    private var draft = 0\n    var count = 2\n}\n"
        ),
        ["count"],
    ),
    (
        "wrappers on attribute lines that stack above the property",
        "struct V: View {\n    @State\n    @MainActor\n    var picked = 1\n    @MainActor\n    var count = 2\n}\n",
        ["count"],
    ),
    (
        "a type named in backticks",
        "struct `Default` {\n    let size = 1\n}\n",
        ["size"],
    ),
    (
        "a comment inside an interpolation",
        'struct A {\n    static let sample = "\\( /* ) */ "}")"\n    let size = 1\n}\n',
        ["size"],
    ),
    (
        "a regex literal inside an interpolation",
        'struct A {\n    static let sample = "\\(find(#/https?:///#))"\n    let size = 1\n}\n',
        ["size"],
    ),
    (
        "a type inside a call's closure",
        (
            "func run() {\n    use({\n        struct A {\n            let size = 1\n        }\n    }, count: 2)\n}\n"
            "struct B {\n    init(\n        work: () -> Void = {},\n        size: Int = 1\n    ) {}\n"
            "    var count = 2\n}\n"
        ),
        ["size", "count"],
    ),
    (
        "a regex literal's escaped slash",
        "struct A {\n    static let pattern = #/\\{\\/#\\}/#\n    let size = 1\n}\n",
        ["size"],
    ),
    (
        "nested arguments in a type's attribute",
        "@Sample(.init(3)) struct A {\n    let size = 1\n}\n",
        ["size"],
    ),
    (
        "a regex literal's bracket",
        "struct A {\n    static let open = #/\\(/#\n    static let two = ##/ [ /# /##\n    let size = 1\n}\n",
        ["size"],
    ),
    (
        "a stored closure in a view, and one called in place",
        (
            "final class Cell: UITableViewCell {\n    let onTap: () -> Void = { }\n"
            "    let onEnd: () -> Void = {\n        run()\n    }\n    let title: UILabel = {\n"
            "        let label = UILabel()\n        return label\n    }()\n}\n"
        ),
        ["onTap", "onEnd"],
    ),
    (
        "a type that spans lines",
        (
            "struct A {\n    var rows: [\n        String: Int\n    ] = [:]\n    let action:\n        Int = 1\n"
            '    let name: String\n        = "a"\n    var names: Set<\n        String\n    > = []\n'
            "    var handler: (Int)\n        -> Void = { _ in }\n    let small = 1 < 2\n"
            "    let both: First &\n        Second\n    let pair: (\n        Int, Int\n    )\n    let size: Int\n}\n"
        ),
        ["rows", "action", "name", "names", "handler", "small"],
    ),
    (
        "a type that goes on after or before an arrow or an ampersand",
        (
            "struct A {\n    let both: First &\n        Second = made\n    let either: First\n        & Second = made\n"
            "    let handler: (Int) ->\n        Void = { _ in }\n}\n"
        ),
        ["both", "either", "handler"],
    ),
    (
        "a type that goes on with async or throws",
        (
            "struct A {\n    let load: ()\n        async -> Int = { 1 }\n"
            "    let save: ()\n        throws -> Int = { 1 }\n}\n"
        ),
        ["load", "save"],
    ),
    (
        "a comment or a blank line inside a declaration",
        (
            "struct A {\n    let action:\n        // What it does.\n        Int = 1\n"
            '    let name: String\n        // Shown first.\n\n        = "a"\n    let size: Int\n}\n'
        ),
        ["action", "name"],
    ),
    (
        "a comparison in an attribute's arguments",
        (
            "struct A {\n    @Limited(limit < 3) var rows: Int\n    let size = 1\n"
            "    @Limited([1 < 2]) var ends: Int\n    let last = 1\n}\n"
        ),
        ["size", "last"],
    ),
    (
        "a reason between two attributes, the lower one over several lines",
        (
            "struct A {\n    @MainActor\n    // Default because the macro reads it.\n    @Sample(\n        3\n    )\n"
            "    var kept = 1\n    @MainActor\n    @Sample(\n        3\n    )\n    var count = 2\n}\n"
        ),
        ["count"],
    ),
    (
        "a wrapper whose arguments span lines",
        (
            'struct V: View {\n    @AppStorage(\n        "key"\n    ) private var name = ""\n'
            '    @AppStorage(\n        "other", store: .init(suite)\n    )\n    private var other = 1\n'
            "    @Query(\n        sort: 1\n    ) var rows = 1\n    // Default because the macro reads it.\n"
            "    @Sample(\n        3\n    )\n    var kept = 1\n    var count = 2\n}\n"
        ),
        ["rows", "count"],
    ),
    (
        "an actor and a type inside a function",
        (
            "actor Store {\n    var items: [Int] = []\n}\n"
            "func make() {\n    struct Local {\n        let value = 1\n    }\n    let local = 2\n}\n"
        ),
        ["items", "value"],
    ),
]


def self_check() -> int:
    """Runs the cases and returns the exit status."""
    problems: list[str] = []
    for name, source, expected in CASES:
        found = [finding.name for finding in findings_in(source)]
        if found != expected:
            problems.append(f"{name}: expected {expected}, got {found}")
    spanning = findings_in("struct A {\n    @Query(\n        1\n    ) var rows = 1\n}\n")
    if spanning != [Finding(4, 7, "rows")]:
        problems.append(f"a finding is at its own `var`, not at its attribute's line: got {spanning}")
    settings = (
        "included:\n  - Sources\n  - Package.swift\n# note\nexcluded:\n  - .build\n  - Fixtures/*/.build\nother: 1\n"
    )
    if setting_list(settings, "included") != ["Sources", "Package.swift"]:
        problems.append("the included: list is read up to the next key")
    patterns = setting_list(settings, "excluded")
    if not is_excluded(Path("Fixtures/one/.build/A.swift"), patterns) or is_excluded(Path("Sources/A.swift"), patterns):
        problems.append("an excluded pattern matches a folder above the file, and nothing else")
    for problem in problems:
        print(f"::error::self-check: {problem}", file=sys.stderr)
    if problems:
        return 1
    print("check-stored-defaults self-check: passed")
    return 0


def main() -> int:
    """Parses the arguments and runs."""
    arguments = sys.argv[1:]
    if arguments == ["--self-check"]:
        return self_check()
    if arguments not in ([], ["--files-from-stdin"]):
        print("usage: scripts/check-stored-defaults.py [--files-from-stdin | --self-check]", file=sys.stderr)
        return 2
    try:
        if arguments:
            named = [Path(name) for name in sys.stdin.read().splitlines() if name.strip()]
            files = [file for file in named if not is_excluded(repository_path(file), excluded_paths(Path()))]
        else:
            files = linted_files(Path())
        return report(files)
    except (OSError, UnicodeDecodeError, ValueError) as error:
        print(f"error: {error}", file=sys.stderr)
        return 1


if __name__ == "__main__":
    sys.exit(main())
