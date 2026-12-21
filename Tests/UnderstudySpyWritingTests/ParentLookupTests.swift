//
//  ParentLookupTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Testing
import UnderstudySpyWriting

/// Where the list says a marked protocol's parent can come from: the modules its file brings
/// that name in from, and whether its own module's type of that name hides them.
@Suite("The list names where each parent can come from, as Swift would look it up")
struct ParentLookupTests {
    @Test("A scoped import brings in only the declaration it names")
    func scopedImportBringsOnlyItsName() {
        let child = "import protocol Clocks.Clock\nimport Storage\n\n// understudy:spy\nprotocol Child: Store, Clock {}"

        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let imports = parents.map { parent in "\(parent.name) \(parent.imports)" }
        let expected = ["Store [\"Storage\"]", "Clock [\"Clocks\", \"Storage\"]"]
        #expect(imports == expected)
    }

    @Test("A module the file imports only through a scoped import is listed as scoped, one imported whole isn't")
    func scopedOnlyModulesAreListed() {
        let child =
            "import protocol Clocks.Clock\nimport protocol Storage.Store\nimport Storage\n\n// understudy:spy\n"
            + "protocol Child: Store, Clock {}"
        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let scoped = parents.map { parent in "\(parent.name) \(parent.scopedImports)" }
        let expected = ["Store []", "Clock [\"Clocks\"]"]
        #expect(scoped == expected)
    }

    @Test("A module another spy's file imports whole is seen whole by spies in the same generated file only")
    func wholeImportInTheSameGeneratedFileCounts() {
        let child = "import protocol Clocks.Clock\n\n// understudy:spy\npublic protocol Child: Clock {}"
        let sibling = "import Clocks\n\n// understudy:spy\npublic protocol Sibling {}"
        let internalChild = "import protocol Clocks.Clock\n\n// understudy:spy\nprotocol Cousin: Clock {}"
        let files = [
            "Domain/Child.swift": child,
            "Domain/Cousin.swift": internalChild,
            "Domain/Sibling.swift": sibling,
        ]

        let parents = scan(files).list.parents

        let scoped = parents.map { parent in "\(parent.child) \(parent.scopedImports)" }
        let expected = ["Child []", "Cousin [\"Clocks\"]"]
        #expect(scoped == expected)
    }

    @Test("A whole import under an #if counts only for a child compiled under that #if too")
    func conditionalWholeImportCountsOnlyUnderItsCondition() {
        let sibling = "#if FEATURE\nimport Clocks\n#endif\n\n// understudy:spy\npublic protocol Sibling {}"
        let child = "import protocol Clocks.Clock\n\n// understudy:spy\npublic protocol Child: Clock {}"
        let guardedChild =
            "import protocol Clocks.Clock\n\n#if FEATURE\n// understudy:spy\npublic protocol Guarded: Clock {}\n#endif"
        let files = [
            "Domain/Child.swift": child,
            "Domain/Guarded.swift": guardedChild,
            "Domain/Sibling.swift": sibling,
        ]

        let parents = scan(files).list.parents

        let scoped = parents.map { parent in "\(parent.child) \(parent.scopedImports)" }
        let expected = ["Child [\"Clocks\"]", "Guarded []"]
        #expect(scoped == expected)
    }

    @Test("Whole imports under conditions with more names than the check tries count as covering every build")
    func wholeImportsPastTheConditionLimitCount() {
        let names = (1...17).map { number in "FLAG\(number)" }.joined(separator: " && ")
        let sibling =
            "#if \(names)\nimport Clocks\n#else\nimport Clocks\n#endif\n\n// understudy:spy\nprotocol Sibling {}"
        let child = "import protocol Clocks.Clock\n\n// understudy:spy\nprotocol Child: Clock {}"
        let files = ["Domain/Child.swift": child, "Domain/Sibling.swift": sibling]

        let parents = scan(files).list.parents

        let scoped = parents.map { parent in "\(parent.child) \(parent.scopedImports)" }
        let expected = ["Child []"]
        #expect(scoped == expected)
    }

    @Test("A whole import under an #if in the child's own file doesn't hide its unconditional scoped import")
    func ownConditionalWholeImportCountsOnlyUnderItsCondition() {
        let child =
            "import protocol Clocks.Clock\n#if FEATURE\nimport Clocks\n#endif\n\n// understudy:spy\n"
            + "public protocol Child: Clock {}"
        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let scoped = parents.map { parent in "\(parent.child) \(parent.scopedImports)" }
        let expected = ["Child [\"Clocks\"]"]
        #expect(scoped == expected)
    }

    @Test("Whole imports under an #if and its #else together bring a module in wherever the child is")
    func wholeImportsInEveryBranchCountTogether() {
        let child =
            "import protocol Clocks.Clock\n#if FEATURE\nimport Clocks\n#else\n@preconcurrency import Clocks\n#endif\n\n"
            + "// understudy:spy\npublic protocol Child: Clock {}"
        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let scoped = parents.map { parent in "\(parent.child) \(parent.scopedImports)" }
        let expected = ["Child []"]
        #expect(scoped == expected)
    }

    @Test("A scoped import also brings in its name written with its own module's name, never another module's")
    func scopedImportBringsItsQualifiedName() {
        let child =
            "import protocol Clocks.Clock\n\n// understudy:spy\nprotocol Child: Clocks.Clock, Timers.Timer {}"
        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let imports = parents.map { parent in "\(parent.name) \(parent.imports)" }
        let expected = ["Clocks.Clock [\"Clocks\"]", "Timers.Timer []"]
        #expect(imports == expected)
    }

    @Test("Import, parent and child names written in backticks are matched without them")
    func escapedNamesAreMatchedBare() {
        let child =
            "import protocol Shared.`Store`\nimport `Clocks`\n\n// understudy:spy\nprotocol `Child`: `Store`, Clock {}"
        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let imports = parents.map { parent in "\(parent.child) \(parent.name) \(parent.imports)" }
        let expected = ["Child Store [\"Clocks\", \"Shared\"]", "Child Clock [\"Clocks\"]"]
        #expect(imports == expected)
    }

    @Test("A comment inside a #if condition is no condition, so it neither hides a parent nor reaches the list")
    func commentInAConditionIsIgnored() {
        let child =
            "import Clocks\n\n#if os(Linux) /* && DEBUG && */ && TESTING\n// understudy:spy\n"
            + "protocol Child: Store, Clock {}\n#endif"
        let others = "#if DEBUG\nprotocol Store {}\n#endif\n#if TESTING\nprotocol Clock {}\n#endif"
        let files = ["Domain/Child.swift": child, "Domain/Others.swift": others]

        let spies = scan(files)

        let hidden = spies.list.parents.map { parent in "\(parent.name) \(parent.isDeclaredInModule)" }
        let expectedHidden = ["Store false", "Clock true"]
        #expect(hidden == expectedHidden)
        let expectedConditions = [["(os(Linux) && TESTING)"]]
        #expect(spies.list.marked.map(\.conditions) == expectedConditions)
    }

    @Test("A #if condition spaced another way is the same condition")
    func conditionSpacedAnotherWayIsTheSame() {
        let child =
            "import Clocks\n\n#if os( Linux )&&DEBUG&&canImport(Clocks,_version:2)\n// understudy:spy\n"
            + "protocol Child: Store, Clock, Timer {}\n#endif"
        let others =
            "#if os(Linux)\nprotocol Store {}\n#endif\n#if DEBUG && os(Linux)\nprotocol Clock {}\n#endif\n"
            + "#if canImport(Clocks, _version: 2)\nprotocol Timer {}\n#endif"
        let files = ["Domain/Child.swift": child, "Domain/Others.swift": others]

        let spies = scan(files)

        let hidden = spies.list.parents.map { parent in "\(parent.name) \(parent.isDeclaredInModule)" }
        let expectedHidden = ["Store true", "Clock true", "Timer true"]
        #expect(hidden == expectedHidden)
        let expectedConditions = [["(os(Linux) && DEBUG && canImport(Clocks, _version: 2))"]]
        #expect(spies.list.marked.map(\.conditions) == expectedConditions)
    }

    @Test("Each #if branch's child is matched to its own parents, which a local type hides only in its branch")
    func eachBranchChildKeepsItsOwnConditions() {
        let child =
            "import Clocks\n\n#if os(Linux)\nprotocol Store {}\n#endif\n\n#if os(macOS)\n// understudy:spy\n"
            + "protocol Child: Store {}\n#endif\n\n#if os(Linux)\n// understudy:spy\nprotocol Child: Store {}\n#endif"
        let files = ["Domain/Child.swift": child]

        let parents = scan(files).list.parents

        let hidden = parents.map { parent in "\(parent.place.line) \(parent.isDeclaredInModule)" }
        let expected = ["9 false", "14 true"]
        #expect(hidden == expected)
    }

    @Test("A local type hides the imported one wherever its conditions hold for the child, however they're joined")
    func localTypeUnderTheChildsJoinedConditionHidesTheImportedOne() {
        let child =
            "import Clocks\n\n#if os(Linux) && DEBUG && (os(Linux) || os(macOS))\n// understudy:spy\n"
            + "protocol Child: Store, Clock, Timer, Watch, Alarm {}\n#endif"
        let others =
            "#if os(Linux)\nprotocol Store {}\n#endif\n#if DEBUG && os(Linux)\nprotocol Clock {}\n#endif\n"
            + "#if os(Linux) || os(macOS)\nprotocol Timer {}\n#endif\n#if (DEBUG && (os(Linux) || os(macOS)))\n"
            + "protocol Watch {}\n#endif\n#if (DEBUG) || (TESTING)\nprotocol Alarm {}\n#endif"
        let files = ["Domain/Child.swift": child, "Domain/Others.swift": others]

        let parents = scan(files).list.parents

        let hidden = parents.map { parent in "\(parent.name) \(parent.isDeclaredInModule)" }
        let expected = ["Store true", "Clock true", "Timer true", "Watch true", "Alarm false"]
        #expect(hidden == expected)
    }

    @Test("A child under a condition joined with || needs none of its && parts alone")
    func alternativesRequireNoSinglePart() {
        let child =
            "import Clocks\n\n#if os(Linux) || os(macOS) && DEBUG\n// understudy:spy\nprotocol Child: Store {}\n#endif"
        let others = "#if DEBUG\nprotocol Store {}\n#endif"
        let files = ["Domain/Child.swift": child, "Domain/Others.swift": others]

        let parents = scan(files).list.parents

        let hidden = parents.map { parent in "\(parent.name) \(parent.isDeclaredInModule)" }
        let expected = ["Store false"]
        #expect(hidden == expected)
    }

    @Test(
        "Another file's private type, one under a #if the child isn't under, or a typealias hides no imported parent"
    )
    func unseenLocalTypesHideNothing() {
        let child =
            "import Clocks\n\n#if os(Linux)\n// understudy:spy\nprotocol Child: Store, Clock, Timer, Watch {}\n#endif"
        let others =
            "private protocol Store {}\n#if os(macOS)\nprotocol Clock {}\n#endif\n"
            + "#if os(Linux)\nprotocol Timer {}\n#endif\ntypealias Watch = Clocks.Watch"
        let files = ["Domain/Child.swift": child, "Domain/Others.swift": others]

        let parents = scan(files).list.parents

        let hidden = parents.map { parent in "\(parent.name) \(parent.isDeclaredInModule)" }
        let expected = ["Store false", "Clock false", "Timer true", "Watch false"]
        #expect(hidden == expected)
    }

    @Test("A protocol nested in a type that @GenerateSpies spies isn't listed as a top-level name")
    func nestedMacroSpiedProtocolIsNotListed() {
        let files = ["Domain/Shop.swift": "enum Shop {\n    @GenerateSpies\n    protocol Store {}\n}"]

        let spies = scan(files)

        #expect(spies.list.macroSpied.isEmpty)
    }

    @Test(
        "A protocol @GenerateSpies spies, either name in backticks, is listed by its name without them",
        arguments: [
            "@GenerateSpies\nprotocol `Store` {}",
            "@`GenerateSpies`\nprotocol Store {}",
            "@Understudy.`GenerateSpies`\nprotocol Store {}",
        ]
    )
    func escapedMacroSpiedProtocolIsListedBare(source: String) {
        let files = ["Domain/Store.swift": source]

        let spies = scan(files)

        let expected = ["Store"]
        #expect(spies.list.macroSpied == expected)
    }

    @Test(
        "A protocol @GenerateSpies spies after a type, extension, function, accessor or closure is still top level",
        arguments: [
            "struct Shelf {}",
            "class Shelf {}",
            "enum Shelf {}",
            "actor Shelf {}",
            "extension Int {}",
            "func shelve() {}",
            "struct Shelf {\n    init() {}\n}",
            "var shelf: Int {\n    0\n}",
            "let shelve = {}",
            "do {}",
            "switch 1 {\ndefault:\n    break\n}",
        ]
    )
    func macroSpiedProtocolAfterAScopeIsListed(scope: String) {
        let files = ["Domain/Store.swift": "\(scope)\n@GenerateSpies\nprotocol Store {}"]

        let spies = scan(files)

        let expected = ["Store"]
        #expect(spies.list.macroSpied == expected)
    }

    /// The scan of the module `Domain` made of `files`, by path, in path order.
    private func scan(_ files: [String: String]) -> ModuleSpies {
        let sources = files.sorted { first, second in first.key < second.key }.map { path, text in
            SpySource(path: path, text: text)
        }
        return SpyScanner.spies(of: "Domain", in: sources)
    }
}
