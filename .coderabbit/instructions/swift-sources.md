---
id: swift-sources
paths:
  - "Sources/**/*.swift"
---

# Package sources

The shared Swift software rules come from the organization's code guidelines. Their Clean code
part is CodeRabbit's: report each broken Clean code rule as an inline should-fix finding (major
severity), never as a nitpick. The rest of `swift-software.md`, Swift 6 concurrency included, is
Gitar's, so don't repeat it. A breaking change to public API is the "Breaking change recorded"
pre-merge check's.

The Swift 6.2 floor and the Linux build are the compiler's: the lowest-versions Linux job builds
every pull request that changes `Sources/`, so Swift 6.3+ API without `#if compiler(>=6.x)`,
`@objc`, `#selector`, KVO and `URLSession` without `FoundationNetworking` fail there. Gitar's
Swift 6 concurrency check covers Apple-only code. Don't repeat either.

Understudy's own rules, each an inline should-fix finding (major severity):

- Imports: `Understudy` imports Foundation and Swift Testing; `UnderstudyHTTP` adds `Understudy`
  and, on Linux, FoundationNetworking; the macro targets and `UnderstudySpyWriting` import only
  swift-syntax's modules, the package's one dependency, except that `UnderstudyMacros` also
  imports `UnderstudySpyWriting`, which writes its expansions; `UnderstudySpiesTool`, the spy
  tool's commands, imports Foundation and `UnderstudySpyWriting`, and the `understudy-spies` tool
  Foundation and `UnderstudySpiesTool`; `UnderstudyXcodeDiscovery` imports only Foundation, since
  `GenerateSpiesPlugin` compiles it too. Flag any other import, except in the DocC catalogs'
  example files, and except `@_spi(Reflection) import Swift` on Linux in
  `Sources/UnderstudyHTTP/Server/TemporaryFileRecord.swift` alone: it finds the internal property
  where Linux's Foundation looks for a finished download's file (plan 274).
- Where code goes: each file holds one job, named after it, in the folder for its part of the
  package. Flag a new file in the wrong folder:
  - `Sources/Understudy/`: `Macros.swift` (the macro declarations, the runtime's entry point);
    `Spies/` (`Spy`, `ThrowingSpy`, `PropertySpy`, `@Recorded` and their ledger); `Waiting/`
    (held calls and their delivery, and the stream feeds a test yields to); `Checking/` (call order and verification); `Traits/`
    (`.freshSpies` and `.verifiesMocks`); `Clock/` (`TestClock`); `Fixtures/` (`Fixture`, which
    reads JSON files from a test bundle, and its errors).
  - `Sources/UnderstudyMacros/`, with no folders: the compiler plugin (`Plugin.swift`) and the
    thin `GenerateSpiesMacro`, `SpiedMacro` and `SpiedPropertyMacro` the compiler finds by module
    and type name, each handing its expansion to `UnderstudySpyWriting`.
  - `Sources/UnderstudySpyWriting/` (the spy writer, not a product): `Macros/` (each spy macro's
    expansion); `Requirements/` (reading a requirement and the types it records); `Protocols/`
    (the spy written next to a protocol); `Writing/` (the code the macros write: storage,
    forwarding, generated names and global actors); `Diagnostics/` (errors and fix-its);
    `Scanning/` (finding protocols marked `// understudy:spy` in a module's files, writing their
    spies, and the check across modules).
  - `Sources/UnderstudySpiesTool/` (not a product): the spy tool's run, its commands and the
    files they read and write, which tests reach as a library.
  - `Sources/understudy-spies/`: the tool a build plugin runs, only `Main.swift`, a thin entry
    point over `UnderstudySpiesTool` that only the system starts.
  - `Sources/UnderstudyXcodeDiscovery/`, with no folders (not a product): finding the modules a test
    target tests in an Xcode project, from the project file, the manifests of local packages and
    `understudy-spies.txt`; and the rest of the plugin that calls no plugin API: the targets it
    reads, the files it writes and its errors. `Plugins/GenerateSpiesPlugin/` compiles it through a
    link, since a build plugin can't link a library.
  - `Sources/UnderstudySamples/` and `Sources/UnderstudySamplesMacros/`: `@Sample` and its macro,
    one file per type, with no folders while they stay this small.
  - `Sources/UnderstudyHTTP/`: `Server/` (`StubServer`, its protocol class, its slots, its
    problem log, the broken stubs it reports, its request timeouts and paced bodies, the file a
    Linux download is written to, and the task records Linux's Foundation keeps); `Requests/`
    and `Responses/`
    (`RecordedRequest`, its methods, cookies and form fields; `StubResponse` with
    `StubEncodingFailed`, its answers in parts, and `StubBodyStream` with `StubPartNotSent`);
    `Auth/` (`Authorization`, OAuth 2 token requests and answers, `TestJWT`).
- A helper that can fail throws: no function records a Swift Testing issue and then returns a
  made-up value, such as an empty body or a fallback token. A stub helper whose value doesn't
  encode throws `StubEncodingFailed` with its caller's `sourceLocation`. Reporting
  and going on stays for assertions: `expect`, `verify()` and the stub server through
  `reportProblem`, which XCTest hears too, and `.verifiesMocks` through `Issue.record`.

Not flagged: a plain `import Foundation`.
