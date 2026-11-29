# Changelog

All notable changes to this package are listed here. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and versions follow [Semantic Versioning](https://semver.org/).

## Unreleased

### Added

- `@GenerateSpies` on a protocol now writes a spy for associated types with `where` clauses, which it refused before. A clause on an associated type or on the protocol becomes the spy's `where` clause, with `Self.Item` written `Item`: `associatedtype Page: Sequence where Page.Element == Post` gives `FeedSpy<Page: Sequence, ...>: Feed where Page.Element == Post`. An associated type a clause fixes to one type, such as `ID` in `where ID == Int`, or to another associated type, gets no generic parameter: the spy declares `typealias ID = Int`, with the protocol's access level, and the rest of the clause is written with `Int` in its place, since Swift refuses a generic parameter that is the same type as another type; the fixed type's own constraints move to what it is fixed to, such as `Left: Hashable` for `associatedtype Right: Hashable where Right == Left`. Refused, at the clause, with a message pointing to the class form: a constraint that ties a fixed type to a generic one, such as `associatedtype Values: Sequence<Item> where Values == [Int]`, which a `where` clause can't say, and clauses that would fix an associated type the spy keeps generic, such as `Values == [Item], Values == [Int]`, or `Item == Base.Element` with `Base: Sequence<Int>`. A clause or a constraint that names `Self` itself, such as `where Self: Equatable`, is still refused, at the clause, with a message pointing to the class form. The code the macros write for every protocol they accepted before is unchanged.
- Answers by argument: `Spy` and `ThrowingSpy` answer the calls a test names. `willReturn(_:for:)`, and on a throwing spy `willThrow(_:for:)`, answer every later call with an `Equatable` input; `willReturn(_:when:)` and `willThrow(_:when:)` answer every call a condition accepts, such as `catalog.productSpy.willReturn(.chair, when: { productID in productID > 100 })`, which is how a function with several parameters is answered. A call gets the newest answer by argument that matches it, else the next queued answer, else the standing one, so a test with none behaves as before. `willReturn(_:)`, `willThrow(_:)` and `willAnswer(_:)` drop them, `willReturnNext` and `willGiveNext` keep them, and `reset()` keeps them. The conditions run outside the spy's lock, and a spy with no answers by argument takes its lock once per call, as before. Generated doubles get them with no macro change, static and subscript spies included. A guide, *Script answers by argument*, shows them.
- `@GenerateSpies` on a protocol now writes the protocol's `init` requirements, which it refused before. For each `init`, the spy gets that `init` and a static spy that records what it was given, `initSpy` (with the labels added when there are several, such as `initUserSpy` for `init(user:)`); a throwing `init` has a `ThrowingSpy`, so a test can make it throw, an `async` one can be held, and a typed `throws` rethrows as its type. The `init` builds the double with its first answers, then records, and the spy's own initializer is unchanged, except that under a global actor the spy's own initializer, which then takes no answer, is `nonisolated` when a `nonisolated` `init` calls it, so the `init` can be called off the actor. An `init` keeps its `nonisolated` modifier as written, such as `nonisolated(nonsending)`. When the protocol declares `init()` and the spy's own initializer would take nothing, the protocol's `init()` is the spy's, so the test's own `SessionSpy()` is recorded too. Still refused, each at the `init` with what to do instead: a failable or generic `init`, one next to an associated type, one in a protocol that inherits another with a spy, one next to a requirement with no obvious first answer, a `nonisolated` one under a global actor next to a requirement the spy's own initializer takes an answer for (it can't set an answer that isn't `Sendable` from outside the actor), and one whose labels and types the spy's own initializer also takes, in order, since a test's call to that initializer would reach the `init` through its defaults. A protocol with an `init` can't be a parent another protocol's spy forwards to. The guide *Double a protocol that declares an initializer* shows how a class double writes the `init` itself and records it through a `@Spied static func`. Code the macros already wrote doesn't change, except as **Changed** and **Fixed** say.
- Guided docs in the Understudy library's DocC catalog, hosted on the Swift Package Index with the API docs: a tutorial, *Write your first test double*, that takes a reader from adding the package to a passing test with a spy and a strict mock, and five guides: test code that waits (held calls, waiting for a call, the test clock), check calls across doubles, give each test its own static spies, check that a mock was used, and double a protocol that declares an initializer. Every example in them is compiled and run by a test in `Tests/UnderstudyTests/Guides/`, and CI's fast checks fail when one drifts (`scripts/check-doc-examples.py`). The Linux checks build the docs with warnings as errors (`scripts/build-docs.sh`), so a broken link fails the pull request. Nothing in the package's API changes.
- For contributors: Gitar reviews every pull request that is ready for review, beside CodeRabbit, on a trial. It follows `CODE_STYLE.md` and the shared style rules restated in `.coderabbit.yaml` through `.gitar/review/review.md`. It doesn't write commits or edit the description, but it gates the merge: a finding of important severity or higher requests changes, and its approval is required through the **Reviewer approvals** check. CodeQL gates the merge too: a new security alert of high severity or higher, or any error, blocks it. Gitar also checks the repository rules in [`.gitar/rules/`](.gitar/rules/) on each pull request, for the macros, Swift 6 concurrency, breaking changes and file headers, and lists the results under Verification in its comment. Nothing in the package changes.
- For maintainers: an **Auto-merge** workflow puts a pull request in the merge queue on its own once it is ready for review, so it merges once every required check and review passes. Which pull requests it covers, and how a `hold` label stops one, are in [`scripts/auto-merge.sh`](scripts/auto-merge.sh). Nothing in the package changes.
- For maintainers: a **Delete unused claude branches** workflow deletes, once a day, the `claude/` branches that no open pull request uses, which GitHub's own setting for deleting head branches doesn't cover. Which branches it keeps, and how it records what it deleted, is in [`scripts/delete-unused-claude-branches.py`](scripts/delete-unused-claude-branches.py). Nothing in the package changes.

### Changed

- For contributors: main merges through GitHub's merge queue. A pull request whose checks and reviews passed joins the queue, which tests it once more on top of the latest main and merges it, oldest first, so a pull request no longer has to merge main to stay up to date. Every required check also runs on the queue's merge group: the full Apple platform checks run there, one pull request at a time, and a pull request's own Apple checks run only the CodeQL Swift scan, so none waits on or cancels another's. **Reviewer approvals** decides in the queue, reading the latest reviews, a review that withdraws an approval takes a queued pull request out of the queue, a pull request from a fork never merges from the queue (a maintainer pushes its branch to this repository and queues a new pull request from it), and **Reviewer approvals so far** shows the same on the pull request without being required. [`.github/workflows/checks.yml`](.github/workflows/checks.yml) says which check runs where. Nothing in the package changes.
- For contributors: a pull request merges only once both Gitar and CodeRabbit have approved it, through the required **Reviewer approvals** check ([`.github/workflows/reviewer-approvals.yml`](.github/workflows/reviewer-approvals.yml)); [`scripts/check-reviewer-approvals.py`](scripts/check-reviewer-approvals.py) holds its rules. Nothing in the package changes.
- The README is a short entry point now: what Understudy is, how to install it, a quick start, and links to the documentation. The rules it held moved into the DocC docs, which are now their one home: new articles on scripting and reading a spy, properties and subscripts, generic functions and actors, doubles next to a protocol, spies written by hand, and what the macros refuse; the limits the guides linked to moved into the guides; and the `@Sample` defaults and limits into its own documentation. Every new example is compiled and run by a test in `Tests/UnderstudyTests/Guides/`. Nothing in the package's API changes.
- For contributors: closing a pull request stops its checks at once. Checks (with its Linux, Apple, benchmark and mutation legs), CodeQL and Pull request rules now also start on a close, in the pull request's own concurrency group, so GitHub cancels the run still going, and the close's own run skips every job. A closed pull request no longer holds the macOS runners other pull requests wait for. A merged pull request has passed its checks, so nothing is cancelled. Nothing in the package changes.
- For contributors: a pull request's mutation testing takes minutes instead of hours. It runs only the mutants on the lines the pull request changed (`scripts/mutate.py --changed-since`), not every line of each file it touched: on the naming rule pull request that is 48 mutants instead of 319. A test run that hangs is stopped much sooner, the job has a shorter limit, and a run that fails or runs out of time still lists the mutants it finished. The limits and rules live in [`scripts/mutate.py`](scripts/mutate.py) and [`.github/workflows/mutation.yml`](.github/workflows/mutation.yml). Nothing in the package changes.
- For contributors: Dependabot's pull requests can pass every required check with nobody's help (the **Auto-merge** entry says which of them then merge on their own). CodeRabbit's title check passes them, since Dependabot writes its own titles, so CodeRabbit approves a clean one, and SonarQube reads its token from the repo's Dependabot secrets. Nothing in the package changes.
- Breaking, in the generated code only: on a class, the private function a `@Spied` function's body calls keeps the function's `nonisolated` modifier as written, such as `nonisolated(nonsending)`, where it was plain `nonisolated` before, so it runs where the function does. No test needs to change: a double whose function was `nonisolated(nonsending)` now builds where it could fail before ("sending 'self' risks causing data races").
- swift-format and SwiftLint now enforce the code style. `scripts/lint.sh` runs both and fails on any finding, with two exceptions: swift-format's request to remove the space inside `{ }`, which the code style asks for, and the SwiftLint findings already in the code, listed in `.swiftlint-baseline.json` until they are fixed. Run it while working; CI's **Fast checks** run it again on every pull request. `scripts/format.sh` fixes what the tools can fix. `.swift-format` and `.swiftlint.yml` hold the shared rules, and `CODE_STYLE.md` says where they come from. The code is reformatted to match, with no behaviour change.
- For contributors: CodeQL now scans the Swift in `Sources/` too, beside the workflows and the Python scripts, with the security-extended queries, in the oldest Xcode job of the Apple platform checks ([`.github/workflows/apple.yml`](.github/workflows/apple.yml)), which builds the package on macOS; [`.github/workflows/codeql.yml`](.github/workflows/codeql.yml) scans the rest. GitHub's managed setup scanned only 3 of the 76 Swift files. Nothing in the package changes.
- For contributors: CodeRabbit's review rules in `.coderabbit.yaml` now flag a one- or two-character name or `$0` in Swift, the scripts and doc examples, and a Swift file added without the author header. They also restate what Gitar's repository rules check for the macros (`as!`, file or network access, behaviour tests for a changed macro), Swift 6 concurrency (`@preconcurrency` imports, isolation workarounds, a global actor on a spy) and breaking changes (generic constraints, isolation, a raised lowest swift-syntax). Gitar reads the same rules. Nothing in the package changes.
- For contributors: a pull request's author can no longer approve it by commenting `@coderabbitai approve`. Another member of the organization still can. Only members of the organization can chat with CodeRabbit. Nothing in the package changes.
- For contributors: a pull request waits less for CI. The iOS simulator tests run in their own macOS job beside the macOS tests instead of after them on the same runner, which made it the longest job of every run; iOS and visionOS now share one lowest-version build job, so a run still uses 5 macOS jobs. The generated code budget runs in its own Linux job beside the coverage job. A new **Build cache** workflow ([`cache.yml`](.github/workflows/cache.yml)) fills the Linux build caches from main, so a new pull request's first run starts warm; it gates nothing, and runs that gate a release still use no cache. Every check still has to pass, and the required checks keep their names. Nothing in the package changes.
- For contributors: in the merge queue (on a pull request until main had one), the iOS simulator tests run through Tuist (`ApplePlatforms/Tuist.swift`, [tuist.dev/joeoct91/understudy](https://tuist.dev/joeoct91/understudy)). Tuist generates an Xcode project from `ApplePlatforms/Package.swift`, and `tuist test` skips a test target whose inputs already passed and takes swift-syntax and the macros as prebuilt binaries. In trial runs the job took about 1 minute when no test's inputs changed, and about 4 to 5 minutes after an edit in `Sources/`, against about 7 before. The **Build cache** workflow fills Tuist's caches from main. Tuist signs in with GitHub's OIDC token, so no secret is stored, and the CLI is pinned with its checksum (`scripts/install-tuist.sh`). Runs on main still build from source, and the other Apple jobs and the Linux checks are unchanged, since Tuist's caches work only through Xcode. Nothing in the package changes.
- For contributors: a pull request runs only the checks its changes need. Each leg (the Linux checks, the Apple platform checks, which run in full in the merge queue, the benchmarks and mutation testing) runs only when the change touches a file it reads, by the rules in [`scripts/ci-legs.py`](scripts/ci-legs.py), their one home, which also says in the run's summary why each leg ran or was skipped. A skipped Linux or Apple leg still reports its required check as a pass, and the CodeQL Swift scan still runs on every commit. Pushes to main still run every check. Nothing in the package changes.
- For contributors: the required **Pull request rules** check ([`scripts/check-pr-rules.py`](scripts/check-pr-rules.py)) now also fails on AI or tool credit in the pull request's title and on any link to the claude.ai site, and the two credit lines a tool puts at the top of a description no longer pass. CodeRabbit's pre-merge check and Gitar's file-headers rule say the same. Nothing in the package changes.
- For contributors: SwiftLint now enforces the naming rule on every pull request, through `identifier_name` and a new `no_shorthand_argument` rule in [`.swiftlint.yml`](.swiftlint.yml); [`CODE_STYLE.md`](CODE_STYLE.md) says what it asks. Every `$0` in the code and the README examples is now a named parameter, and the macros write the same code. Nothing in the package changes.
- For contributors: CI's fast checks run ShellCheck on the shell scripts in `scripts/`, so a shell mistake fails the pull request instead of only showing in review.
- For contributors: the Codecov upload pins the uploader version (v11.3.2) instead of downloading the newest one on each run, and stops when the uploader fails its signature or checksum check. The coverage gate (`scripts/check-coverage.sh`) is unchanged. Nothing in the package changes.

### Fixed

- A double under a global actor, such as `@MainActor`, with a static requirement now builds: its static spies, their box and `withFreshSpies` are `nonisolated`, so its conformance to `StaticSpies` no longer crosses into the actor's code, which Swift 6 refused. A test reads those spies without `await`. Breaking, in the generated code only: `@GenerateSpies` now writes those statics `nonisolated` for such a double, which in Swift 5 language mode built before. No test needs to change, because code that read its static spies still builds, since a `nonisolated` spy can be read from the actor too. The macros know a global actor by its name ending in `Actor`, as they already do when they copy a protocol's global actor to its spy, and only one written on the double itself, outside `#if`, not one it gets from a protocol or a superclass; write `@MainActor` on such a class. Doubles without a global actor are written as before.

## 1.0.1 - 2026-11-27

The test hardening moved from 1.0.0: the full mutation run over `Sources/`, with a new test for every change the tests could catch, 100 runs of the whole suite under the thread sanitizer, and a fix for the one hang the new macOS checks found in the test clock. No public API changes, and nothing a test writes needs to change.

### Fixed

- `TestClock`: a task started just before `advance(by:)`, `advance(to:)`, `advance()` or `run()` could miss its first sleep on a busy machine, because the clock let work run for only 10 ms before its first wake. The task's sleep then counted from the time the clock had already moved to, and never woke. Before its first wake the clock now also waits up to 100 ms of real time while no sleep waits on it, and stops waiting as soon as one does. An advance when nothing is asleep on the clock now takes up to 100 ms instead of 10 ms. Seen about once in 3,000 runs of the clock hop test on GitHub's macOS runners.

### Added

- For contributors: a pull request template (`.github/pull_request_template.md`), and a required **Pull request rules** check that holds a pull request until the template is filled in and the rules it lists are met (`scripts/check-pr-rules.py`). CodeRabbit now approves a pull request once its blocking findings are resolved, and main requires that approval, so a pull request whose review was rate limited waits instead of merging. Its pre-merge checks explain a failure and warn on docs, tests and doc comments. Nothing in the package changes.
- README: badges for the Swift versions and platforms the Swift Package Index builds the package on, and a link to the API docs it hosts for both products.

### Changed

- CI now also checks the package with Apple's toolchain, on GitHub's macOS runners (the **Apple platform checks** workflow): every test on macOS with the newest Xcode and with Xcode 16.0 and the lowest swift-syntax, and the tests built for iOS 13, tvOS 13, watchOS 6 and visionOS 1, so an API newer than a platform's lowest version fails before a release. A release waits for these checks as it does for the Linux checks. Nothing in the package changes.
- CI runs its checks in stages, each starting only when the one before passed: fast checks (workflow lint, size limits, and a review of any changed dependency for known vulnerabilities), then SonarQube Cloud's quality gate, then the Linux checks, then the Apple platform checks, benchmarks and mutation testing. A failure stops the run before the slower checks start. The Apple checks now also run the tests on an iOS simulator, coverage is measured once per run instead of twice, the thread sanitizer runs in its own job beside the coverage job, a pull request that changes only docs skips the tests, and the SonarQube scanner now downloads from SonarSource's own site, cached on pull requests, since Maven Central refused shared runners with HTTP 429. Nothing in the package changes.
- For maintainers: a **Stress** workflow ([`stress.yml`](.github/workflows/stress.yml)), run by hand, runs the whole test suite under the thread sanitizer many times over parallel jobs, and names every failed run and test in its summary. Each suite run also runs the clock hop test 1,000 times. Nothing in the package changes.
- Tests: the full mutation run over `Sources/` made 413 changes, and the tests caught all but 45. New tests now catch 23 of those, in spies, waiting for calls, the end-of-test checks, the macros and the test clock; the other 22 change nothing a test can see, such as a lock call or a default no caller uses. Nothing in the package changes.
- For contributors: a manual run of the **Mutation testing** workflow now mutates all of `Sources/` in parallel jobs, 12 by default, since one job would pass GitHub's 6 hour limit, and a last job lists every survivor in one summary. `scripts/mutate.py --shard K/N` runs one of N groups of files that hold about the same number of mutants. Nothing in the package changes.

## 1.0.0 - 2026-11-26

The first stable release. Code that compiles against 1.0.0 keeps compiling with every 1.x version: the README's [What 1.x promises](README.md#what-1x-promises) says what each 1.x version keeps and what a minor version may change, and CI now fails any change that would break the public API of the `Understudy` library. The tests were analysed before the release and the code the macros write is now also checked in Swift 5 language mode. Nothing a test writes needs to change.

### Added

- README: [What 1.x promises](README.md#what-1x-promises), what every 1.x version keeps: the public API, the toolchains, swift-syntax and the platforms; and what a minor version may change in the code the macros write.
- `ThrowingSpy()` for a requirement that returns nothing, as `Spy()` already has, so a test needn't write `ThrowingSpy(returning: ())`.
- `scripts/mutate.py`, for contributors: mutation testing. It changes one thing at a time in `Sources/`, such as a comparison, a condition or a statement, runs the tests, and lists each change no test noticed. A Mutation testing workflow runs it on the files a pull request changes and lists what survived in the job summary, without failing.
- The code the macros write is now tested in a Swift 5 language mode project as well: CI builds and runs the package's tests in Swift 5 mode (`Swift5Mode/`), with warnings as errors.
- CI now compares the public API of the Understudy library with the latest released version, and fails a change that would break code using it (the **Public API kept** job). A break meant for a new major version is listed in `.github/api-breakage-allowlist.txt`.
- For maintainers: a Security alerts workflow posts new code scanning and secret scanning alerts to the project's Slack every 2 hours, with only the kind of secret and a link, never the secret (`scripts/post-security-alerts.sh`).

### Changed

- A standard type written with its module, such as `Swift.Int` or `Swift.Set<String>`, now gets its obvious value in the double's initializer, as `Int` and `Set<String>` do, so a test needn't pass it. A static requirement of such a type is no longer refused. Breaking, in the generated code only: `@GenerateSpies` now writes different code for these types. No test needs to change, because an argument only gains a default, so every call that compiled still compiles.
- SonarQube Cloud's quality gate runs first on every pull request and push to main, and checks code quality as well as bugs and security. Until it passes, no other check runs and nothing is released (the **Checks** workflow).
- SonarQube Cloud judges the tests in `Tests/` and `Benchmarks/Tests/` as tests, so they no longer count as source code.
- For contributors: the code-quality issues SonarQube Cloud found in code that was already there are fixed, such as unused parameters, deeply nested closures and two Python functions that were too complex. The macros write the same code.
- For contributors: CodeRabbit reviews every file type in the package with rules of its own, not only Swift: the Python and shell scripts, the workflows and other YAML settings, `sonar-project.properties`, the generated-code budget and the Markdown docs. It posts what Ruff and ShellCheck find inline, and reports security problems in workflows even when CI's workflow lint would also find them.

## 0.9.0 - 2026-11-26

Nothing a test writes changes, and the macros write the same code and give the same messages as in 0.8.0. Spy calls are cheaper, and the package can now measure what it costs a project that uses it.

### Added

- `scripts/benchmark.sh`, for contributors: measures what Understudy costs a project that uses it, and prints one table of medians and ranges. It covers spy calls, waits, the test clock, the traits, how long the macros take to expand, how much code they write and, with `--all` or `--only build`, how long a test target with many doubles takes to build. The runtime benchmarks are in `Benchmarks/`, a package of its own that no project depending on Understudy builds. A Benchmarks workflow shows the table on every pull request, without failing on it. `scripts/compare-expansions.sh` gains `--count` and `--time`.
- `Benchmarks/generated-code-budget.txt`, for contributors: how much code the macros write for the sources under `Tests/`. CI fails when that changes and the budget doesn't, so a pull request that makes the macros write more says so; `scripts/check-generated-code.sh --update` updates it.

### Changed

- A call on `Spy` or `ThrowingSpy` costs about a quarter less in a debug build: a call no longer copies the list of waiting tasks when nothing waits, and takes its lock without a closure.
- For contributors: CodeRabbit's merge risk and security risk ratings now know what is risky in this package, such as the release workflow, the code the macros generate and the macro plugin's limits. The ratings only inform; they never approve or block a merge.

## 0.8.0 - 2026-11-26

Nothing a test writes changes in this release, and the macros write the same code and give the same messages as in 0.7.0. It reorganises the package's own code so it is easier to read and change.

### Added

- `scripts/compare-expansions.sh <git ref>`, for contributors: shows how the code the macros write, and the messages they give, changed since that commit, and prints nothing when they are the same. `--record` prints the whole record. It runs the macros of each commit over every Swift file under `Tests/`, with the tool in `Tools/ExpansionRecord`, a package of its own that no project depending on Understudy builds.

### Changed

- The package's code is in folders by job, one type per file, with functions of a few named steps: the macros in `Macros/`, `Requirements/`, `Protocols/`, `Writing/` and `Diagnostics/`, and the runtime in `Spies/`, `Waiting/`, `Checking/`, `Traits/` and `Clock/`. Every name the generated code uses is written in one place. The tests are in one file per feature. For contributors, `CODE_STYLE.md` says where each kind of code goes, and CI fails when a file, a function body or a line grows past the limits in `scripts/check-structure.py`.

## 0.7.0 - 2026-11-26

### Added

- `TestClock`, a clock that moves only when the test moves it, so code that waits can be tested without real time passing. `advance(by:)` and `advance(to:)` wake each sleep the window reaches, in deadline order, and let the woken code run on to its next sleep, even across actors and the main actor; a woken task reads `now` as the deadline it woke at, so a sleep it starts late still counts from then; `advance()` lets ready work run, and `run()` moves on until nothing waits. A cancelled sleep throws `CancellationError`. It needs macOS 13, iOS 16, tvOS 16 or watchOS 9.
- `@GenerateSpies` on a protocol with associated types writes a generic spy, one generic parameter per associated type with its constraints (`Sendable` added in a `Sendable` protocol and in an actor protocol): `RepositorySpy<Product>()`. A `where` clause on an associated type or on the protocol, and a static requirement next to an associated type, are refused with a message pointing to the class form.
- `@GenerateSpies` on a protocol that inherits another protocol with `@GenerateSpies` writes a spy that stores the parent's spy, taken first by its initializer, `ChildSpy(base: BaseSpy(ping: 3))`, and answers the parent's requirements through it, with the parent's spies read on the child's (`child.pingSpy`). Several parents and a parent's parents work too. For this, the macro also writes `<Name>SpyForwarding` next to every protocol. A parent from the standard library, a parent with associated types, an actor protocol, and a protocol declared inside another type can't be forwarded to, and say so.
- `.verifiesMocks`, a Swift Testing trait for a test or a suite (Swift 6.1 or later): every spy given an expectation during the test is verified when it ends, so a forgotten `verify()` can't pass silently. An unmet expectation is reported at its `expect` line, and a call nobody expected at the test; a spy with no expectations is never checked, and a problem `verify()` already reported isn't reported again. `expect` gains a defaulted `sourceLocation`, so existing calls compile unchanged.
- `.spi.yml`, so the Swift Package Index builds the package and hosts the API docs of `Understudy` and `UnderstudySamples`.
- A coverage report on Codecov for main and each pull request (the **Coverage report** workflow). `scripts/check-coverage.sh` writes the measured lines as one LCOV file when `COVERAGE_LCOV` names a path. The coverage gate itself is unchanged.

### Changed

- Breaking, only for a test that declares its own type named `<Name>SpyForwarding` next to a protocol with `@GenerateSpies`: the macro now writes a protocol of that name there, so the two clash. Rename the test's type.
- Breaking, only for code that keeps a strict spy's `expect` as a function value: `expect(_:times:)` and `expect(times:where:)` gained a `sourceLocation` that defaults to the caller's, so `.verifiesMocks` can point at the `expect` line. Calls don't change. `expect` and `expectNoCalls()` now live, like `verify`, only where Swift Testing can be imported, which every supported toolchain can; without it a strict spy could never report.
- Pull requests run the tests on Swift 6.0 and 6.4 only. Swift 6.1, 6.2 and 6.3 run on every push to main, in the Linux checks a release waits for, so every version still passes before a version is published.
- CodeRabbit's review checks the shared code style and clean code (short functions, clear names, no repeated logic), and says exactly which macro test checks are wanted. SonarQube Cloud keeps tests apart from sources and leaves coverage to Codecov, Codecov reports through statuses only, and `CODE_STYLE.md` no longer contradicts itself on macro tests. The review uses the chill profile and reports broken style and testing rules inline as should-fix findings, so an open one blocks the merge.
- Every test has a display name that states what it checks, such as "A spy keeps every input in order", so a test report reads as a list of what the package promises. Test function names stay as they were, for `swift test --filter`.

### Fixed

- The code `@GenerateSpies` writes names every type it uses with its module (`Understudy.Spy`, `Understudy.PropertySpy`, `Swift.Void`, `_Concurrency.TaskLocal` and the rest), so a double still builds next to a type of the test's own called `Spy`, `Void` or `TaskLocal`. `@Sample`'s defaults keep the type as the property writes it, so they follow a type of the app's own called `Date` or `URL`.

## 0.6.0 - 2026-11-25

### Added

- Typed throws: `@GenerateSpies` writes a requirement such as `func signIn(...) async throws(AuthError) -> Account`. It gets a `ThrowingSpy`, as a plain `throws` does, and its body rethrows the scripted error as `AuthError`. An error of another type stops the test with a message naming the spy and both types. `throws(any Error)` is a plain `throws`, and `throws(Never)` throws nothing.
- Generics inside a collection: a generic parameter inside an array, an optional, a dictionary's value or a set, such as `func tags<T: Tag>(_ items: [T]) -> [T]`, is recorded as the same container of `any` of its constraints (`[any Tag]`; a set as `Set<AnyHashable>`), and a returned one is cast back to the type the caller asks for. A generic parameter inside a closure, a tuple or another generic type is still refused.
- `@SpiedProperty` with a first value: `@SpiedProperty var user: String = "ana"` starts its spy with `"ana"`, and the double's initializer doesn't ask for it. It works in a `Sendable` class and in an actor, where `@Recorded` can't. Without a value it works as before.
- Subscripts: in a `@GenerateSpies` class, `subscript(index: Int) -> Item { @Spied get {} @Spied set {} }` (Swift needs the empty bodies; Swift 6.4 or later), and a protocol's subscript requirements (every Swift version). Gets go to `subscriptSpy`, a `Spy` of the index, and sets to `subscriptSetSpy`, a `Spy` of the index and the `newValue`; a get-only subscript has only the first. Several indices are a labelled tuple, and overloads add the index names. The double's initializer asks for the first answer unless it is optional.
- Static members: `@Spied static func` and `@SpiedProperty static var`, and a protocol's static requirements. The static spies live in a box held in a task local, and `.freshSpies(SpyClock.self)`, a Swift Testing trait for a test or a suite (Swift 6.1 or later), gives each test its own, so parallel tests never share them. Without the trait, every test shares one box. A static spy starts from the obvious first answer (`nil`, `""`, `0`, `false`, empty), and a static requirement with none is refused. A double with static spies conforms to the new `StaticSpies`, whose `withFreshSpies` runs a block with a fresh box.
- Fix-its: each refusal with one clear fix offers it in the editor: `let` to `var` for a `@SpiedProperty`, removing a `@Spied` function's body, naming a parameter written `_: Int`, adding `: <#Type#>` to a property with no type, and `@Recorded` to `@SpiedProperty` in an actor.
- `@GenerateSpies` refuses `@Recorded` in a `Sendable` class, which can't hold a wrapped property, with a fix-it to `@SpiedProperty`.

### Changed

- The double's initializer gives an obvious first answer when the test passes none: `""` for `String`, `0` for whole and decimal numbers and `Decimal`, `false` for `Bool`, and empty arrays, dictionaries and sets. `SpyCatalog()` now compiles when every answer has one. A type with no obvious answer is still a required argument, and every argument a test passes today is still accepted. The macro reads the type as written, so `Swift.String` or a typealias stays required.
- The README is rewritten for a first-time user: what Understudy is (spies and sample values), install, a quick start, then each tool with one short example. Every example is compiled and run against the current API.

## 0.5.0 - 2026-11-25

### Added

- `@Sample`, in the new product `UnderstudySamples`: on a struct, it writes `static func sample(...)`, with one parameter per stored property, each with a default, so a test gets a complete value in one call, such as `Product.sample(price: 0)`. `@SampleDefault(value)` sets a property's default. The sample is written for debug builds only, and is as visible as the struct.
- `CallOrder { ... }`, which watches every spy in a block of `Watched(spy, as: name)` lines, for `Spy` and `ThrowingSpy` alike. `watch(_:as:)` stays, for a spy the test starts watching later.
- `@Recorded`, a property wrapper that spies on a property whose first value is at its declaration: `@Recorded var user = "ana"`, with `$user` its `PropertySpy`. It works in doubles written by hand and in `@GenerateSpies` classes, next to `@SpiedProperty`, and a `@GenerateSpies` class may have `@Recorded` properties only. `@GenerateSpies` refuses it on an actor, where `@SpiedProperty` is the way.

### Fixed

- Understudy now asks for swift-syntax 602 or later. It said 600, but the macros don't build with 600, and 601 gives a wrong extra error for a `@SpiedProperty` with accessors, so a project that resolved either got a broken Understudy.

## 0.4.0 - 2026-11-25

### Changed

- `@Understudy` is now `@GenerateSpies`, which says what it does: it writes a spy for every `@Spied` function and `@SpiedProperty` property. `@Spied` and `@SpiedProperty` keep their names. Replace `@Understudy` with `@GenerateSpies`; nothing else changes.
- The README is a short guide: requirements, install, a quick start, one small example per feature, and what the macros refuse and why. Every example is checked against the current API.

### Added

- `reset()` on `Spy`, `ThrowingSpy` and `PropertySpy`, which forgets the calls (or gets and sets), where `nextCall(within:)` was, and the expectations, and keeps the scripted answers.
- Actor doubles: `@GenerateSpies` on an `actor` writes the same members as on a class, with `nonisolated` spies a test reads without `await`. On a protocol that inherits `Actor`, it writes an actor spy.
- Generic functions: `@Spied` writes a generic function whose generic parameters are whole parameter types or the whole return type (`T` or `T?`). The spy records each as `any` of its constraints, or `Any`, and the answer is cast back to the type the caller asks for.

## 0.3.0 - 2026-11-25

### Added

- `@SpiedProperty`, which marks a `var` of an `@Understudy` class for the macro to write, and `PropertySpy`, which keeps every value set, counts the gets and answers with the last value set. `@Understudy` on a protocol now writes its `var` requirements too.
- Held calls: `holdNextCall()` makes the next async call wait until the test resumes it with an answer, an error or the scripted answer. Async requirements written by `@Understudy` go through the new `respond(to:)`, so they can be held.
- `nextCall(within:)`, which waits for a call made from another task, giving each call once, in order.
- `CallOrder`, which keeps the order of calls across several spies.
- Strict spies: `expect(_:times:)`, `expect(times:where:)` and `expectNoCalls()`, checked by `verify()`, which records each expected call that didn't happen and each call nobody expected as a Swift Testing issue.

## 0.2.0 - 2026-11-25

### Added

- `@Understudy`, a macro that writes a test double. On a class in a test target, it writes a spy and a body for every requirement marked `@Spied` and declared with no body, and an initializer that asks for every answer with no safe default. On a protocol, it writes a spy class next to it, named after the protocol with `Spy` added.
- `@Spied`, which marks the requirements `@Understudy` writes.

## 0.1.0 - 2026-11-25

### Added

- `Spy`, which keeps every input a test double's requirement is called with and answers as the test scripts: a standing answer, one-off answers queued in front of it (`willReturnNext(_:then:)`, `willGiveNext(_:then:)`), or an answer worked out from the input.
- `ThrowingSpy`, the same for requirements that throw, with errors scripted like answers.
- Both are safe under Swift 6 strict concurrency: `Sendable` when their input and output are, and usable from main-actor doubles that take values which aren't `Sendable`.
