#!/usr/bin/env python3
#
#  generate-build-package.py
#  UnderstudyBenchmarks
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

"""Writes a package that scripts/benchmark.sh builds to time a test target's build.

What the package holds depends on its kind:

- doubles:
  - Tests/ManyDoubles: 100 files, each one protocol with 10 requirements of the kinds a test double
    most often has, and `@GenerateSpies` on it;
  - Tests/InheritedProtocols: 10 files, each one protocol with 3 requirements that inherits the one
    before it, each with `@GenerateSpies`;
- shapes:
  - Tests/ManyShapes: 100 files, each one protocol with `@GenerateSpies` and shapes the macros took
    from 1.1 on, of four kinds that take turns: initializers, associated types with constraints,
    subscripts and arguments with effects, and types with generic parameters inside;
- fakes:
  - Tests/PlainClasses: 100 files, each one class double of 10 `@Spied` functions;
  - Tests/ForwardingClasses: the same doubles with `@GenerateSpies(forwardingTo:)`.

A kind of its own for what an older Understudy can't build, so a comparison leaves out only that.

The package depends on Understudy at the path given, so it builds the working tree's macros. It
is written only to a new folder, or over a package this script wrote, under the system's temporary
folder or the Understudy folder's .build, so a mistyped path can't overwrite anything. Written
again, a file that didn't change keeps its date, so what is already built stays built.

Usage: Benchmarks/generate-build-package.py <Understudy folder> <package folder> [<kind>]
"""

import sys
import tempfile
from pathlib import Path

DOUBLES = 100
CHAIN = 10

# The second line of the manifest, which tells a package this script wrote from any other.
MARK = "// Written by Benchmarks/generate-build-package.py."

PACKAGE = """// swift-tools-version: 6.0
{mark}
import PackageDescription

let package = Package(
    name: "BuildBenchmark",
    platforms: [.macOS(.v13)],
    dependencies: [.package(name: "Understudy", path: "{root}")],
    targets: [
{targets}
    ],
    swiftLanguageModes: [.v6]
)
"""

TARGET = """        .testTarget(name: "{name}", dependencies: [.product(name: "Understudy", package: "Understudy")]),"""

DOUBLE = """import Understudy

@GenerateSpies
protocol Service{n} {{
    func load(id: Int) -> String?
    func save(_ value: String, force: Bool) throws
    func fetch(page: Int) async throws -> [Int]
    func refresh() async
    func count(of name: String) -> Int
    func remove(ids: [Int]) -> Bool
    var name: String {{ get }}
    var isEnabled: Bool {{ get set }}
    subscript(index: Int) -> Double {{ get }}
    static func make() -> Int
}}
"""

LINK = """import Understudy

@GenerateSpies
protocol Link{n}{parent} {{
    func step{n}(_ value: Int) -> Int
    func load{n}() async throws -> String
    var name{n}: String {{ get }}
}}
"""


INITIALIZERS = """import Understudy

@GenerateSpies
protocol Document{n} {{
    init(title: String)
    init(path: String) throws
    init(address: String) async throws
    init?(contents: String)
    func pageCount() -> Int
}}
"""

ASSOCIATED_TYPES = """import Understudy

@GenerateSpies
protocol Feed{n} where Cursor: Hashable {{
    associatedtype Post: Equatable
    associatedtype Page: Sequence where Page.Element == Post
    associatedtype Cursor where Cursor: Sendable

    func page(after cursor: Cursor?) -> Page
    func first() async throws -> Post
    func save(_ post: Post) throws
}}
"""

EFFECTS = """import Understudy

enum ShelfError{n}: Error {{
    case missing
}}

@GenerateSpies
protocol Shelf{n} {{
    subscript(position: Int) -> String {{ get async }}
    subscript(title title: String) -> Int {{ get throws }}
    subscript(author author: String) -> [String] {{ get async throws(ShelfError{n}) }}
    func check<Failure: Error>(_ step: String, orThrow error: Failure) throws(Failure) -> Int
    func polish(_ name: inout String)
    func log(_ message: @autoclosure () throws -> String) rethrows
    func each(_ body: (String) throws -> Void) rethrows
}}
"""

GENERIC_TYPES = """import Understudy

@GenerateSpies
protocol Loader{n}: Identifiable, Hashable {{
    func finish<Value: Decodable>(_ result: Result<Value, any Error>, for key: String)
    func rank<Item: Hashable>(_ entry: (item: Item, score: Int)) -> (item: Item, score: Int)
    func observe<Value: Sendable>(_ key: String, change: @escaping (Value) -> Void)
    func prices(for symbol: String) -> AsyncStream<Int>
    func trades() async throws -> AsyncThrowingStream<Int, any Error>
}}
"""

SHAPES = (INITIALIZERS, ASSOCIATED_TYPES, EFFECTS, GENERIC_TYPES)

CLASS_DOUBLE = """import Understudy

protocol Store{n} {{
{requirements}
}}

{attribute}
final class SpyStore{n}: Store{n} {{
{members}
}}
"""

FUNCTIONS = (
    "func load(id: Int) -> String?",
    "func save(_ value: String, force: Bool) throws",
    "func fetch(page: Int) async throws -> [Int]",
    "func refresh() async",
    "func count(of name: String) -> Int",
    "func remove(ids: [Int]) -> Bool",
    "func title() -> String",
    "func close()",
    "func rename(_ name: String, to other: String) -> Bool",
    "func total() async -> Int",
)


def class_double(n: int, *, forwards: bool) -> str:
    """Returns a file with a protocol and its class double, in front of a working fake or not."""
    attribute = "@GenerateSpies"
    if forwards:
        attribute += f"(\n    forwardingTo: (any Store{n}).self\n)"
    return CLASS_DOUBLE.format(
        n=n,
        attribute=attribute,
        requirements="\n".join(f"    {function}" for function in FUNCTIONS),
        members="\n".join(f"    @Spied {function}" for function in FUNCTIONS),
    )


def doubles() -> dict[str, dict[str, str]]:
    """Returns the files of each target of the package that holds the doubles of 0.9."""
    links = {f"Link{n:02}.swift": LINK.format(n=n, parent=f": Link{n - 1}" if n else "") for n in range(CHAIN)}
    return {
        "ManyDoubles": {f"Service{n:03}.swift": DOUBLE.format(n=n) for n in range(DOUBLES)},
        "InheritedProtocols": links,
    }


def shapes() -> dict[str, dict[str, str]]:
    """Returns the files of the target that holds the shapes added since."""
    return {
        "ManyShapes": {f"Shape{n:03}.swift": SHAPES[n % len(SHAPES)].format(n=n) for n in range(DOUBLES)},
    }


def fakes() -> dict[str, dict[str, str]]:
    """Returns the files of the class doubles without a working fake and with one."""
    return {
        "PlainClasses": {f"Store{n:03}.swift": class_double(n, forwards=False) for n in range(DOUBLES)},
        "ForwardingClasses": {f"Store{n:03}.swift": class_double(n, forwards=True) for n in range(DOUBLES)},
    }


KINDS = {"doubles": doubles, "shapes": shapes, "fakes": fakes}


def write(folder: Path, name: str, text: str) -> None:
    """Writes `text` to `name` in `folder`, making the folder first, unless it is there already."""
    path = folder / name
    if path.is_file() and path.read_text() == text:
        return
    folder.mkdir(parents=True, exist_ok=True)
    path.write_text(text)


def check_folder(root: Path, package: Path) -> None:
    """Exits unless `package` is in a place, and in a state, this script may write to."""
    if not any(package.is_relative_to(folder) for folder in (Path(tempfile.gettempdir()).resolve(), root / ".build")):
        sys.exit(f"error: {package} isn't under the temporary folder or {root / '.build'}")
    manifest = package / "Package.swift"
    if package.exists() and not (manifest.is_file() and MARK in manifest.read_text()):
        sys.exit(f"error: {package} already exists")


def main() -> None:
    """Writes the package into the folder given, for the Understudy folder given."""
    root, package = Path(sys.argv[1]).resolve(), Path(sys.argv[2]).resolve()
    kind = sys.argv[3] if len(sys.argv) > 3 else "doubles"
    if kind not in KINDS:
        sys.exit(f"error: unknown kind '{kind}'; the kinds are {', '.join(KINDS)}")
    check_folder(root, package)
    targets = KINDS[kind]()
    lines = "\n".join(TARGET.format(name=name) for name in targets)
    write(package, "Package.swift", PACKAGE.format(root=root, mark=MARK, targets=lines))
    for target, files in targets.items():
        for name, source in files.items():
            write(package / "Tests" / target, name, source)


if __name__ == "__main__":
    main()
