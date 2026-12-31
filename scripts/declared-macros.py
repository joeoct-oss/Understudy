#!/usr/bin/env python3
#
#  declared-macros.py
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Reads the macros Understudy declares, so that no tool lists them by hand.

- With one folder, a commit's `Sources`, it prints the Swift file that gives the expansion tool its
  table of them, `declaredMacros`, and the forms each is declared in, `declaredForms`.
- With `--missing-from`, it fails and names every form with no use in the folder of corpus files
  given. A form is a macro with its argument labels, such as `GenerateSpies(forwardingTo:)`: two
  declarations can share a name and write different code.
- With `--unknown-to`, it prints the corpus files that use a form the older `Sources` don't declare,
  so that a comparison with that version leaves them out.

Usage: scripts/declared-macros.py <Sources folder>
       scripts/declared-macros.py --missing-from <corpus folder> <Sources folder>
       scripts/declared-macros.py --unknown-to <older Sources> <corpus folder> <Sources folder>
"""

import re
import sys
from pathlib import Path
from typing import NamedTuple

DECLARATION = re.compile(
    r"^public macro (?P<name>\w+)(?:<[^>]*>)?\((?P<parameters>[^)]*)\)\s*=\s*#externalMacro\("
    r'\s*module: "(?P<module>\w+)",\s*type: "(?P<type>\w+)"\s*\)',
    re.MULTILINE,
)


class Macro(NamedTuple):
    """One declaration of a macro."""

    name: str
    labels: tuple[str, ...]
    module: str
    type: str

    @property
    def form(self) -> str:
        """The macro with its labels, as Swift names a function: `Name(label:)`, or only `Name`."""
        return f"{self.name}({''.join(label + ':' for label in self.labels)})" if self.labels else self.name

    @property
    def use(self) -> re.Pattern[str]:
        """What a source holds where it uses this form."""
        if not self.labels:
            return re.compile(rf"^\s*@{self.name}\b(?!\s*\()", re.MULTILINE)
        first = "" if self.labels[0] == "_" else rf"\s*{self.labels[0]}:"
        return re.compile(rf"^\s*@{self.name}\({first}", re.MULTILINE)


def declared(sources: Path) -> list[Macro]:
    """Returns every macro declared under `sources`, by name and then by form.

    Exits when a `public macro` can't be read, so that a new way to write one is never missed.
    """
    macros: list[Macro] = []
    for path in sorted(sources.rglob("*.swift")):
        text = path.read_text(encoding="utf-8")
        found = [
            Macro(
                match["name"],
                tuple(parameter.split()[0].rstrip(":") for parameter in match["parameters"].split(",") if parameter),
                match["module"],
                match["type"],
            )
            for match in DECLARATION.finditer(text)
        ]
        if len(found) != len(re.findall(r"^public macro ", text, re.MULTILINE)):
            sys.exit(f"error: {path} declares a macro this script can't read")
        macros += found
    if not macros:
        sys.exit(f"error: {sources} declares no macro")
    return sorted(macros)


def table(macros: list[Macro]) -> str:
    """Returns the Swift file that holds the macros as the expansion tool looks them up."""
    types = {macro.name: macro.type for macro in macros}
    lines = [
        "import SwiftSyntaxMacroExpansion",
        *(f"import {module}" for module in sorted({macro.module for macro in macros})),
        "",
        "/// Every macro the package declares, by the name a source writes it with.",
        "let declaredMacros: [String: MacroSpec] = [",
        *(f'    "{name}": MacroSpec(type: {type_name}.self),' for name, type_name in types.items()),
        "]",
        "",
        "/// Every form the macros are declared in, a name with its argument labels.",
        "let declaredForms: Set<String> = [",
        *(f'    "{macro.form}",' for macro in macros),
        "]",
    ]
    return "\n".join(lines)


def main() -> None:
    """Prints the table for the folder given, or checks the corpus against it."""
    match sys.argv[1:]:
        case ["--missing-from", corpus, sources]:
            texts = [path.read_text(encoding="utf-8") for path in sorted(Path(corpus).glob("*.swift"))]
            missing = [
                macro.form for macro in declared(Path(sources)) if not any(macro.use.search(text) for text in texts)
            ]
            for form in missing:
                print(f"error: no file in {corpus} uses @{form}; add one, so its code is counted", file=sys.stderr)
            sys.exit(1 if missing else 0)
        case ["--unknown-to", older, corpus, sources]:
            known = {macro.form for macro in declared(Path(older))}
            unknown = [macro for macro in declared(Path(sources)) if macro.form not in known]
            for path in sorted(Path(corpus).glob("*.swift")):
                text = path.read_text(encoding="utf-8")
                if any(macro.use.search(text) for macro in unknown):
                    print(path.as_posix())
        case [sources] if not sources.startswith("-"):
            print(table(declared(Path(sources))))
        case _:
            sys.exit(
                f"usage: {sys.argv[0]} [--missing-from <corpus folder> |"
                " --unknown-to <older Sources> <corpus folder>] <Sources folder>"
            )


if __name__ == "__main__":
    main()
