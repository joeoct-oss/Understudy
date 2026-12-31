//
//  SpyListCheckTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudySpyWriting

/// What a test author sees when the modules a test target tests are checked together: what no
/// single module can see, at the protocol's own line, before the spies compile into a less clear
/// error.
@Suite("The check across modules stops a name clash and a parent with no spy, at the protocol's line")
struct SpyListCheckTests {
    @Test("Two modules marking protocols of the same name is an error at both protocols")
    func sameNameInTwoModulesIsAnError() {
        let domain = list("Domain", marking: ["TokenCache", "UserStorage"])
        let remote = list("Remote", marking: ["TokenCache"])

        let problems = check(domain, remote)

        let expected = [
            "Domain/TokenCache.swift:2:10: error: 'TokenCache' is marked in Domain and in Remote, and both spies "
                + "would be named 'TokenCacheSpy'; rename one of the protocols, or remove `// understudy:spy` "
                + "from one and write its spy in the test target as a @GenerateSpies class or actor",
            "Remote/TokenCache.swift:2:10: error: 'TokenCache' is marked in Remote and in Domain, and both spies "
                + "would be named 'TokenCacheSpy'; rename one of the protocols, or remove `// understudy:spy` "
                + "from one and write its spy in the test target as a @GenerateSpies class or actor",
        ]
        #expect(problems.map(\.description) == expected)
    }

    @Test("A marked child whose parent has no spy is an error at the child, naming the parent to mark")
    func unmarkedParentIsAnErrorAtTheChild() {
        let domain = list("Domain", marking: ["UserStorage"], parents: [("Store", "UserStorage")])

        let problems = check(domain)

        let expected = [
            "Domain/UserStorage.swift:2:24: error: 'UserStorage' inherits 'Store', which has no spy for its spy to "
                + "forward to; mark 'Store' with `// understudy:spy` too, in a module the test target depends on "
                + "and this file imports"
        ]
        #expect(problems.map(\.description) == expected)
    }

    @Test("A child only some builds compile is still an error in every build when its parent has no spy")
    func unmarkedParentOfAConditionalChildIsAnError() {
        let source = "#if os(macOS)\n// understudy:spy\nprotocol Dock: Store {}\n#endif"
        let domain = SpyScanner.spies(of: "Domain", in: [SpySource(path: "Domain/Dock.swift", text: source)])

        let problems = check(domain.list)

        let expected = [
            "Domain/Dock.swift:3:16: error: 'Dock' inherits 'Store', which has no spy for its spy to forward to; "
                + "mark 'Store' with `// understudy:spy` too, in a module the test target depends on and this "
                + "file imports"
        ]
        #expect(problems.map(\.description) == expected)
    }

    @Test("A parent given @GenerateSpies under an #if is let through for a child every build compiles")
    func parentWithTheMacroUnderAnIfIsLetThrough() {
        let parent = "import Understudy\n\n#if FEATURE\n@GenerateSpies\n#endif\nprotocol Store {}"
        let child = "// understudy:spy\nprotocol UserStorage: Store {}"
        let sources = [
            SpySource(path: "Domain/Store.swift", text: parent),
            SpySource(path: "Domain/UserStorage.swift", text: child),
        ]

        let domain = SpyScanner.spies(of: "Domain", in: sources)

        #expect(domain.problems.isEmpty)
        #expect(check(domain.list).isEmpty)
    }

    @Test("A parent written with a module's name and no spy is an error naming the protocol to mark")
    func unmarkedQualifiedParentNamesTheProtocol() {
        let domain = list("Domain", marking: ["UserStorage"], parents: [("Storage.Store", "UserStorage")])

        let problems = check(domain)

        let expected = [
            "Domain/UserStorage.swift:2:24: error: 'UserStorage' inherits 'Storage.Store', which has no spy for its "
                + "spy to forward to; mark 'Store' with `// understudy:spy` too, in a module the test target "
                + "depends on and this file imports"
        ]
        #expect(problems.map(\.description) == expected)
    }

    @Test("A parent marked in another tested module, or given @GenerateSpies in its own, even by module, is fine")
    func parentWithASpyAnywhereIsFine() {
        let domain = list(
            "Domain",
            marking: ["UserStorage", "Account", "Timer"],
            parents: [("Store", "UserStorage"), ("Clock", "Account"), ("Clocks.Clock", "Timer")],
            importing: ["Storage", "Clocks"]
        )
        let storage = list("Storage", marking: ["Store"])
        let macroSpied = ["Clock"]
        let clocks = ModuleSpyList(module: "Clocks", marked: [], parents: [], macroSpied: macroSpied)

        #expect(check(domain, storage, clocks).isEmpty)
    }

    @Test(
        "A parent the macro spies in a module the file imports only through a scoped import is an error",
        arguments: ["Clock", "Clocks.Clock"]
    )
    func macroSpiedParentThroughAScopedImportIsAnError(parent: String) {
        let domain = list(
            "Domain",
            marking: ["Account"],
            parents: [(parent, "Account")],
            importing: ["Clocks"],
            scopedImports: ["Clocks"]
        )
        let macroSpied = ["Clock"]
        let clocks = ModuleSpyList(module: "Clocks", marked: [], parents: [], macroSpied: macroSpied)

        let problems = check(domain, clocks)

        let expected = [
            "Domain/Account.swift:2:24: error: 'Account' inherits '\(parent)' through a scoped import of Clocks, "
                + "which doesn't bring in the 'ClockSpy' @GenerateSpies writes there; import Clocks whole in this file"
        ]
        #expect(problems.map(\.description) == expected)
    }

    @Test("A parent marked in a module the file imports only through a scoped import is fine")
    func markedParentThroughAScopedImportIsFine() {
        let domain = list(
            "Domain",
            marking: ["Account"],
            parents: [("Clock", "Account")],
            importing: ["Clocks"],
            scopedImports: ["Clocks"]
        )
        let clocks = list("Clocks", marking: ["Clock"])

        #expect(check(domain, clocks).isEmpty)
    }

    @Test("A parent marked only in a module the child's file doesn't import is a protocol of another name")
    func parentMarkedOutOfSightIsMissing() {
        let domain = list("Domain", marking: ["UserStorage"], parents: [("Store", "UserStorage")], importing: ["Vault"])
        let storage = list("Storage", marking: ["Store"])

        let problems = check(domain, storage)

        let expected = [
            "'UserStorage' inherits 'Store', which has no spy for its spy to forward to; mark 'Store' with "
                + "`// understudy:spy` too, in a module the test target depends on and this file imports"
        ]
        #expect(problems.map(\.message) == expected)
    }

    @Test("A parent the child's module declares is that one, whatever an imported module spies under its name")
    func parentDeclaredInTheModuleHidesImportedOnes() {
        let domain = list(
            "Domain",
            marking: ["UserStorage"],
            parents: [("Store", "UserStorage")],
            importing: ["Clocks"],
            declaringParents: true
        )
        let clocks = ModuleSpyList(module: "Clocks", marked: [], parents: [], macroSpied: ["Store"])

        let problems = check(domain, clocks)

        let expected = [
            "'UserStorage' inherits 'Store', which has no spy for its spy to forward to; mark 'Store' with "
                + "`// understudy:spy` too, in a module the test target depends on and this file imports"
        ]
        #expect(problems.map(\.message) == expected)
    }

    @Test("A parent whose spy the test target writes by hand is an error: the written spy can't forward to it")
    func parentWrittenByHandIsAnError() {
        let domain = list("Domain", marking: ["UserStorage"], parents: [("Store", "UserStorage")])
        let place = SourcePlace(path: "Domain/Store.swift", line: 2, column: 10)
        let replaced = [ModuleSpyList.Marked(name: "Store", place: place)]
        let storage = ModuleSpyList(module: "Domain", marked: [], parents: [], macroSpied: [], replaced: replaced)

        let problems = check(domain, storage)

        let expected = [
            "'UserStorage' inherits 'Store', whose spy the test target writes by hand, which the written spy can't "
                + "forward to; remove the test target's 'StoreSpy', or write 'UserStorageSpy' by hand too"
        ]
        #expect(problems.map(\.message) == expected)
    }

    @Test("A parent the test target writes by hand in one #if branch and the scanner writes in another is let through")
    func parentWrittenByHandInOneBranchOnly() {
        let domain = list("Domain", marking: ["UserStorage", "Store"], parents: [("Store", "UserStorage")])
        let place = SourcePlace(path: "Domain/Store.swift", line: 8, column: 10)
        let replaced = [ModuleSpyList.Marked(name: "Store", place: place, conditions: ["FEATURE"])]
        let handWritten = ModuleSpyList(module: "Domain", marked: [], parents: [], macroSpied: [], replaced: replaced)

        let problems = check(domain, handWritten)

        #expect(problems.isEmpty)
    }

    @Test(
        "Two modules marking one name clash unless their #if conditions differ, never hold or pass the limit",
        arguments: [
            ([String](), ["os(macOS)"], true),
            (["os(macOS)"], ["os(macOS)"], true),
            (["os(macOS)"], ["os(Linux)"], false),
            ([String](), ["FEATURE", "!(FEATURE)"], false),
            ([String](), ["false"], false),
            ([String](), ["true"], true),
            ([String](), [SpyListCheckTests.conditionPastTheLimit], false),
        ]
    )
    func clashDependsOnConditions(domainConditions: [String], remoteConditions: [String], clashes: Bool) {
        let domain = list("Domain", marking: ["TokenCache"], conditions: domainConditions)
        let remote = list("Remote", marking: ["TokenCache"], conditions: remoteConditions)

        let problems = check(domain, remote)

        #expect(problems.count == (clashes ? 2 : 0))
    }

    @Test("A parent written with its module's name is an error that says to write it without")
    func parentWrittenWithItsModuleIsAnError() {
        let domain = list("Domain", marking: ["UserStorage"], parents: [("Storage.Store", "UserStorage")])
        let storage = list("Storage", marking: ["Store"])

        let problems = check(domain, storage)

        let expected = [
            "'UserStorage' inherits 'Storage.Store' with its module's name, which its spy can't forward to; "
                + "write it 'Store'"
        ]
        #expect(problems.map(\.message) == expected)
    }

    @Test("A parent written with its module's name, marked there and given @GenerateSpies under an #if, is let through")
    func parentWrittenWithItsModuleAndAlsoMacroSpiedIsFine() {
        let domain = list("Domain", marking: ["UserStorage"], parents: [("Storage.Store", "UserStorage")])
        let place = SourcePlace(path: "Storage/Store.swift", line: 3, column: 10)
        let marked = [ModuleSpyList.Marked(name: "Store", place: place)]
        let macroSpied = ["Store"]
        let storage = ModuleSpyList(module: "Storage", marked: marked, parents: [], macroSpied: macroSpied)

        #expect(check(domain, storage).isEmpty)
    }

    /// The problems the check finds across `lists`.
    private func check(_ lists: ModuleSpyList...) -> [SpyProblem] {
        SpyListCheck.problems(in: lists)
    }

    /// The list of `module`, marking `names` under `conditions`, each in its own file at line 2,
    /// with `parents` as (parent, child) pairs written at column 24 of the child's line, in a file
    /// that imports `imports`, `scopedImports` of them only through a scoped import, each parent
    /// declared in `module` when `declaringParents`.
    private func list(
        _ module: String,
        marking names: [String],
        parents: [(String, String)] = [],
        importing imports: [String] = [],
        scopedImports: [String] = [],
        conditions: [String] = [],
        declaringParents: Bool = false
    ) -> ModuleSpyList {
        ModuleSpyList(
            module: module,
            marked: names.map { name in
                ModuleSpyList.Marked(
                    name: name,
                    place: SourcePlace(path: "\(module)/\(name).swift", line: 2, column: 10),
                    conditions: conditions
                )
            },
            parents: parents.map { parent, child in
                ModuleSpyList.Parent(
                    name: parent,
                    child: child,
                    place: SourcePlace(path: "\(module)/\(child).swift", line: 2, column: 24),
                    imports: imports,
                    scopedImports: scopedImports,
                    isDeclaredInModule: declaringParents
                )
            },
            macroSpied: []
        )
    }
}

extension SpyListCheckTests {
    /// A condition of 17 names, one more than the check reads, so it can't tell whether it holds.
    static let conditionPastTheLimit = (1...17).map { number in "FLAG\(number)" }.joined(separator: " && ")
}
