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
  - Tests/ForwardingClasses: the same doubles with `@GenerateSpies(forwardingTo:)`;
- samples:
  - Tests/SampledTypes: 100 files, each a struct of 10 properties and an enum of 5 cases with
    `@Sample`, and a test that makes one of each;
  - Tests/PlainTypes: the same types without `@Sample`, made by the memberwise `init` and a case;
- plugin:
  - Tests/Orders: a module of 100 files, each one public protocol marked for the spy plugin;
  - Tests/OrdersTests: 10 test files that use the spies the plugin writes for it;
  - Tests/SpiedOrders and Tests/SpiedOrdersTests: the same with `@GenerateSpies` in the module;
- modules, which aren't built but read by the plugin's tool:
  - Tests/Crowded: 100 files, each with a marked protocol;
  - Tests/Sparse: 1,000 files, 10 of them with a marked protocol;
  - Tests/Family: 11 files, a marked protocol and 10 that inherit it;
  - Tests/Names: 500 test files, each with a suite of its own that uses a spy.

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

PACKAGE = """// swift-tools-version: 6.2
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

TARGET = """        .testTarget(name: "{name}", dependencies: [{products}]),"""

# The products a target of each kind imports, when it isn't Understudy alone.
PRODUCTS = {"samples": ("Understudy", "UnderstudySamples")}

UNDERSTUDY = '.product(name: "Understudy", package: "Understudy")'

# The manifest's lines for the targets that aren't test targets with only products behind them.
TARGETS = {
    "Orders": """        .target(name: "Orders", path: "Tests/Orders"),""",
    "OrdersTests": f"""        .testTarget(
            name: "OrdersTests", dependencies: ["Orders", {UNDERSTUDY}],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),""",
    "SpiedOrders": f"""        .target(
            name: "SpiedOrders", dependencies: [{UNDERSTUDY}], path: "Tests/SpiedOrders"
        ),""",
    "SpiedOrdersTests": f"""        .testTarget(
            name: "SpiedOrdersTests", dependencies: ["SpiedOrders", {UNDERSTUDY}]
        ),""",
}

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

SAMPLED_TYPES = """import Testing
{sample_import}
{attribute}struct Account{number} {{
    let name: String
    let email: String
    let city: String
    let street: String
    let age: Int
    let visits: Int
    let balance: Double
    let isActive: Bool
    let tags: [String]
    let note: String?
}}

{attribute}enum Payment{number} {{
    case cash
    case card(number: String, month: Int)
    case transfer(from: String)
    case voucher(code: String, amount: Double)
    case none(reason: String?)
}}

@Test func makesAnAccountAndAPayment{number}() {{
    let account = Account{number}{account}
    let payment = Payment{number}{payment}
    #expect(account.tags.isEmpty)
    if case .none = payment {{
        Issue.record("a payment is made")
    }}
}}
"""

MEMBERWISE = """(
        name: "", email: "", city: "", street: "", age: 0, visits: 0, balance: 0, isActive: false, tags: [], note: nil
    )"""

# A protocol of a module of the app, with the requirements of `DOUBLE` and one whose name
# scripts/benchmark.sh changes, so that its spy has to be written again.
SERVICE = """{head}
public protocol Service{number}{parent} {{
    func load{number}(id: Int) -> String?
    func save{number}(_ value: String, force: Bool) throws
    func fetch{number}(page: Int) async throws -> [Int]
    func refresh{number}() async
    func count{number}(of name: String) -> Int
    func remove{number}(ids: [Int]) -> Bool
    var name{number}: String {{ get }}
    var isEnabled{number}: Bool {{ get set }}
    static func make{number}() -> Int
    func revision0()
}}
"""

MARKER = "// understudy:spy"
MACRO = "import Understudy\n\n@GenerateSpies"

# A file of a module as most are: a type, and no protocol.
MODEL = """/// Order {number}, and what it costs.
public struct Order{number} {{
    public var lines: [String]
    public var prices: [Int]

    public var total: Int {{
        prices.reduce(0) {{ sum, price in sum + price }}
    }}

    public func receipt(for customer: String) -> String {{
        let items = zip(lines, prices).map {{ line, price in "\\(line): \\(price)" }}
        return ([customer] + items + ["Total: \\(total)"]).joined(separator: "\\n")
    }}
}}
"""

SERVICE_TEST = """import {module}
import Testing
import Understudy

@Suite struct Service{number}Tests {{
    @Test func recordsTheIdentifier() {{
        let revision0 = {number}
        let service = Service{number}Spy(
            fetch{number}: [], count{number}: 0, remove{number}: true, name{number}: "", isEnabled{number}: true
        )

        #expect(service.load{number}(id: revision0) == nil)
        #expect(service.load{number}Spy.calls.count == 1)
    }}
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


def types(number: int, *, sampled: bool) -> str:
    """Returns a file with a struct and an enum, sampled or not, and a test that makes both."""
    return SAMPLED_TYPES.format(
        number=number,
        sample_import="import UnderstudySamples\n" if sampled else "",
        attribute="@Sample\n" if sampled else "",
        account=".sample()" if sampled else MEMBERWISE,
        payment=".sample()" if sampled else ".cash",
    )


def samples() -> dict[str, dict[str, str]]:
    """Returns the files of the types with `@Sample` and of the same types without it."""
    return {
        "SampledTypes": {f"Types{number:03}.swift": types(number, sampled=True) for number in range(DOUBLES)},
        "PlainTypes": {f"Types{number:03}.swift": types(number, sampled=False) for number in range(DOUBLES)},
    }


def services(numbers: range, *, head: str, parent: int | None = None) -> dict[str, str]:
    """Returns a file for each number with a protocol under `head`, which inherits `parent`'s."""
    return {
        f"Service{number:03}.swift": SERVICE.format(
            head=head, number=number, parent=f": Service{parent}" if parent not in (None, number) else ""
        )
        for number in numbers
    }


def service_tests(module: str, count: int = 10) -> dict[str, str]:
    """Returns `count` test files that use spies of `module`."""
    return {
        f"Service{number:03}Tests.swift": SERVICE_TEST.format(module=module, number=number) for number in range(count)
    }


def plugin() -> dict[str, dict[str, str]]:
    """Returns the files of a module and its tests, with spies by the plugin and by the macro."""
    return {
        "Orders": services(range(DOUBLES), head=MARKER),
        "OrdersTests": service_tests("Orders"),
        "SpiedOrders": services(range(DOUBLES), head=MACRO),
        "SpiedOrdersTests": service_tests("SpiedOrders"),
    }


def modules() -> dict[str, dict[str, str]]:
    """Returns the files of the modules the plugin's tool reads without a build."""
    models = {f"Order{number:03}.swift": MODEL.format(number=number) for number in range(990)}
    return {
        "Crowded": services(range(100), head=MARKER),
        "Sparse": models | services(range(10), head=MARKER),
        "Family": services(range(11), head=MARKER, parent=0),
        "Names": service_tests("Orders", 500),
    }


KINDS = {
    "doubles": doubles,
    "shapes": shapes,
    "fakes": fakes,
    "samples": samples,
    "plugin": plugin,
    "modules": modules,
}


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
    products = ", ".join(
        f'.product(name: "{product}", package: "Understudy")' for product in PRODUCTS.get(kind, ("Understudy",))
    )
    lines = "\n".join(TARGETS.get(name, TARGET.format(name=name, products=products)) for name in targets)
    write(package, "Package.swift", PACKAGE.format(root=root, mark=MARK, targets=lines))
    for target, files in targets.items():
        for name, source in files.items():
            write(package / "Tests" / target, name, source)


if __name__ == "__main__":
    main()
