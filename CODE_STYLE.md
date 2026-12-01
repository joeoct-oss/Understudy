# Code style

This package follows Waypoint's [CODE_STYLE.md](https://github.com/joeoct-oss/Waypoint/blob/main/CODE_STYLE.md), the one home for the code style of Yousef's Swift packages: code, docs and examples. The rules aren't restated here.

Its swift-format and SwiftLint setup is Waypoint's, as Waypoint's [How the tools check the rules](https://github.com/joeoct-oss/Waypoint/blob/main/CODE_STYLE.md#how-the-tools-check-the-rules) describes, with four differences: [`scripts/lint-tools.sh`](scripts/lint-tools.sh) pins the tool versions, since this package has no `.mise.toml`; `.swift-format` doesn't indent the code inside `#if` blocks, as this package never has; and the example app's rule is left out; and `.swiftlint.yml` enforces the naming rule, no name of one or two characters (`id` excepted, since protocols such as `Identifiable` dictate it) and no `$0`, through `identifier_name` and its own `no_shorthand_argument` rule. On Linux, `scripts/lint.sh` installs SwiftLint into `.tools/` when it is missing; on a Mac, install SwiftLint at that version and point `SWIFTLINT` at it.

The Python in `scripts/` and `Benchmarks/` follows [`ruff.toml`](ruff.toml), checked with `ruff check` and `ruff format --check`, and its types follow [`pyrightconfig.json`](pyrightconfig.json), checked with `pyright` in standard mode. The Markdown follows [`.rumdl.toml`](.rumdl.toml), checked with `rumdl check`. The fast checks run all three, at the versions `.github/workflows/checks.yml` pins; `ruff format`, `ruff check --fix` and `rumdl fmt` fix what they can.

The shell scripts in `scripts/` follow the layout in [`.editorconfig`](.editorconfig), checked by shfmt through `scripts/lint.sh` at the version `scripts/lint-tools.sh` pins; `scripts/format.sh` fixes it. [`scripts/lint-tools.sh`](scripts/lint-tools.sh) says which shfmt flags make it ignore `.editorconfig`. The commit that first formatted them is listed in [`.git-blame-ignore-revs`](.git-blame-ignore-revs), which GitHub's blame view skips; `git config blame.ignoreRevsFile .git-blame-ignore-revs` makes local `git blame` skip it too.

The reviewers check what a diff can show. The rules that hold for every repository of the organization are shared: CodeRabbit reads them as code guidelines, and Gitar through its configuration repository. Understudy's own rules are in [`.coderabbit/instructions/`](.coderabbit/instructions/), one file per kind of file, beside the pre-merge checks in [`.coderabbit/pre-merge-checks/`](.coderabbit/pre-merge-checks/), and in [`.gitar/rules/`](.gitar/rules/); Gitar looks for bugs, races, security and weak tests. A rule that changes here changes in those files in the same pull request.

Rules of this package's own:

## Where code goes

Each file holds one job, named after it, in the folder for its part of the package:

| Folder | Holds |
| --- | --- |
| `Sources/Understudy/Macros.swift` | The macro declarations, the runtime's entry point |
| `Sources/Understudy/Spies/` | `Spy`, `ThrowingSpy`, `PropertySpy`, `@Recorded` and the ledger they write to |
| `Sources/Understudy/Waiting/` | Held calls and their delivery |
| `Sources/Understudy/Checking/` | Call order and verification |
| `Sources/Understudy/Traits/` | `.freshSpies` and `.verifiesMocks` |
| `Sources/Understudy/Clock/` | `TestClock` |
| `Sources/UnderstudyMacros/Macros/` | The macros themselves and the compiler plugin |
| `Sources/UnderstudyMacros/Requirements/` | Reading a requirement: functions, properties, subscripts, initializers and the types they record |
| `Sources/UnderstudyMacros/Protocols/` | The spy written next to a protocol |
| `Sources/UnderstudyMacros/Writing/` | The code the macros write: storage, forwarding, generated names and the global actors it keeps |
| `Sources/UnderstudyMacros/Diagnostics/` | Errors and fix-its |
| `Sources/UnderstudySamples/`, `Sources/UnderstudySamplesMacros/` | `@Sample` and its macro, one file per type with no folders while they stay this small |
| `Sources/UnderstudyHTTP/Server/` | `StubServer`, its protocol class and the slots that give each server its own |
| `Sources/UnderstudyHTTP/Requests/`, `Sources/UnderstudyHTTP/Responses/` | `RecordedRequest`, its methods, cookies and form fields, and `StubResponse` |
| `Sources/UnderstudyHTTP/Auth/` | The auth helpers: `Authorization`, OAuth 2 token requests and answers, and `TestJWT` |
| `Tests/*/` | One file per feature, with shared doubles and tables under `Fixtures/` |
| `Tools/ExpansionRecord/` | The tool that records, counts and times what the macros write, for `scripts/compare-expansions.sh` |
| `Benchmarks/` | A package of its own: one file per area of the runtime benchmarks, and the build benchmark's generator, for `scripts/benchmark.sh`; and `generated-code-budget.txt`, the amount of code the macros write, which `scripts/check-generated-code.sh` enforces |

A file has at most 250 lines of code, a type body 250 and a function body 40; in `Tests/` and `Benchmarks/` a file and a type body have at most 400 and a function body 50. Blank lines and comments count toward neither files nor bodies. Comments fit in 100 columns and code in 120; a URL may run long, as the shared rules allow. These limits live in [`.swiftlint.yml`](.swiftlint.yml) and its nested `Tests/` and `Benchmarks/` files, their one home, and SwiftLint checks them in the editor and on every pull request. A file or a body that grows past them is split by job, not squeezed.

## Swift only

Everything is Swift: the runtime imports Foundation and nothing else, `UnderstudyHTTP` adds only FoundationNetworking on Linux and Swift Testing, and the macros are built on swift-syntax, the package's one dependency, so it builds on Linux and every Apple platform. No Objective-C runtime tricks.

## Macros write what a person would

The code a macro writes reads like a double written by hand: a stored spy per requirement and a body that calls it. Every requirement a macro can't write gets an error that says what to do instead. How the macros are tested is under [Tests prove behaviour](#tests-prove-behaviour-and-every-line-is-tested).

## Every isolation is written, and the spies carry none

A spy has no actor, so main-actor doubles and `Sendable` doubles can both hold one. Shared state is read and written under a lock. A type is `Sendable` only when every value it stores is, and says so in its conformance comment.

## Supports the platforms in Package.swift

No API newer than the oldest platform in `Package.swift` (iOS 13, macOS 10.15), unless it is behind an availability check. For example, `NSLock.withLock` needs iOS 17, so the lock is taken by hand.

## Tests prove behaviour, and every line is tested

Tests check what a person using the package sees: what a spy keeps and answers, how a generated double behaves once the compiler builds it, and which code the macros accept or refuse, with the message and the place it points to. No test compares the text a macro writes, since that is how it works, not what it promises. A macro test expands source in process and checks only what a person sees: the diagnostics (message, place and fix-its), and the parts of an expansion that a running test can't show, such as a stop message, the generated initializer's parameters, the access level or a member that must not exist. One promise has one test; a test that repeats another's promise is merged into it. Every test states its promise as a display name, as Waypoint's [Every test names the promise it pins](https://github.com/joeoct-oss/Waypoint/blob/main/CODE_STYLE.md#every-test-names-the-promise-it-pins) says.

Everything runs on Linux, in the cloud and in CI, with no Mac of your own. The [Checks](.github/workflows/checks.yml) workflow runs the checks in stages, cheapest first, and its header is the one home for the order and what each stage runs. Which checks run on a pull request, in the merge queue and on main, and on which toolchains, is in that header and the workflows it calls: the [Linux checks](.github/workflows/ci.yml), the [Apple platform checks](.github/workflows/apple.yml), the [Release](.github/workflows/release.yml) workflow and [CodeQL](.github/workflows/codeql.yml) with [CodeQL Swift](.github/workflows/codeql-swift.yml). `scripts/check-coverage.sh` runs the tests with coverage and fails on any line of `Sources/` that no test runs, except the compiler plugin's entry point.
