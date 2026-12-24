//
//  SpyListCheck.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Checks the spy lists of every module a test target tests, together, for what no single module
/// can see: two modules marking protocols of the same name, whose spies would share a name, and a
/// marked protocol whose parent has no spy to forward to. `understudy-spies check` runs it.
public enum SpyListCheck {
    /// The errors across `lists`: each name clash at both protocols, and each parent with no spy
    /// at the child that inherits it.
    public static func problems(in lists: [ModuleSpyList]) -> [SpyProblem] {
        clashes(in: lists) + missingParents(in: lists)
    }

    /// An error at each protocol whose name another module marks too, where both can be compiled
    /// together: when either is compiled everywhere, or both under the same conditions. Spies under
    /// different conditions may never meet, and the compiler still stops any pair that does.
    private static func clashes(in lists: [ModuleSpyList]) -> [SpyProblem] {
        let markings = lists.flatMap { list in
            list.marked.map { marked in (marked: marked, module: list.module) }
        }
        let byName = Dictionary(grouping: markings) { marking in marking.marked.name }
        return lists.flatMap { list in
            list.marked.compactMap { marked -> SpyProblem? in
                let others = (byName[marked.name] ?? [])
                    .filter { other in other.module != list.module && meet(marked, other.marked) }
                    .map(\.module)
                guard !others.isEmpty else {
                    return nil
                }
                let modules = Set(others).sorted().joined(separator: " and ")
                return SpyProblem(
                    .error,
                    at: marked.place,
                    "'\(marked.name)' is marked in \(list.module) and in \(modules), "
                        + "and both spies would be named '\(marked.name)Spy'; rename one of the protocols, or "
                        + "remove `\(SpyMarker.text)` from one and write its spy in the test target as a "
                        + "@GenerateSpies class or actor"
                )
            }
        }
    }

    /// Whether `first` and `second` can be compiled in the same build, as far as their written
    /// conditions tell: never when either's conditions can't all hold, such as
    /// `FEATURE && !FEATURE`. Conditions past the limit of names count as never holding, so no
    /// clash is reported that the check can't prove; the compiler still reports a real one.
    private static func meet(_ first: ModuleSpyList.Marked, _ second: ModuleSpyList.Marked) -> Bool {
        let neverHolds = { (marked: ModuleSpyList.Marked) in
            CompilationConditions.neverHold(marked.conditions, pastLimit: true)
        }
        guard !neverHolds(first), !neverHolds(second) else {
            return false
        }
        return first.conditions.isEmpty || second.conditions.isEmpty || first.conditions == second.conditions
    }

    /// An error at each marked protocol that inherits a protocol with no spy it can forward to:
    /// one neither marked nor given `@GenerateSpies` in its own module or a module its file
    /// imports, or one whose spy the test target writes by hand. A parent its own module declares
    /// is looked for there alone, since Swift picks it over any imported one.
    private static func missingParents(in lists: [ModuleSpyList]) -> [SpyProblem] {
        let spiedByModule = Dictionary(
            lists.map { list in (list.module, Set(list.marked.map(\.name) + list.macroSpied)) },
            uniquingKeysWith: { first, second in first.union(second) }
        )
        let replacedByModule = Dictionary(
            lists.map { list in (list.module, Set(list.replaced.map(\.name))) },
            uniquingKeysWith: { first, second in first.union(second) }
        )
        let markedByModule = Dictionary(
            lists.map { list in (list.module, Set(list.marked.map(\.name))) },
            uniquingKeysWith: { first, second in first.union(second) }
        )
        return lists.flatMap { list in
            list.parents.compactMap { parent in
                let visible = parent.isDeclaredInModule ? [list.module] : [list.module] + parent.imports
                let isIn = { (names: [String: Set<String>], name: String) in
                    visible.contains { module in names[module]?.contains(name) == true }
                }
                // A parent named with its module, such as `Clocks.Clock`, is looked for there
                // alone.
                let parts = parent.name.split(separator: ".").map(String.init)
                let lookedIn = parts.count == 2 ? [parts[0]] : visible
                let bareName = parts.last ?? parent.name
                let providers = lookedIn.filter { module in spiedByModule[module]?.contains(bareName) == true }
                if let unseen = unseenSpy(of: parent, in: providers, markedByModule: markedByModule) {
                    return unseen
                }
                return problem(
                    for: parent,
                    spied: { name in isIn(spiedByModule, name) },
                    replaced: { name in isIn(replacedByModule, name) },
                    spiedIn: { module, name in spiedByModule[module]?.contains(name) == true },
                    // One `@GenerateSpies` also spies there, even under an `#if`, may be what the
                    // child's build reaches, so only the compiler can judge it.
                    writtenIn: { module, name in
                        markedByModule[module]?.contains(name) == true
                            && !lists.contains { other in other.module == module && other.macroSpied.contains(name) }
                    }
                )
            }
        }
    }

    /// The error at `parent` when every module of `providers`, those that spy it, does so only
    /// with `@GenerateSpies` and is imported only through a scoped import, which leaves the
    /// macro's spy out of the written child's sight; a written spy is in the test target itself.
    private static func unseenSpy(
        of parent: ModuleSpyList.Parent,
        in providers: [String],
        markedByModule: [String: Set<String>]
    ) -> SpyProblem? {
        let bareName = parent.name.split(separator: ".").last.map(String.init) ?? parent.name
        let isUnseen = { (module: String) in
            parent.scopedImports.contains(module) && markedByModule[module]?.contains(bareName) != true
        }
        guard !providers.isEmpty, providers.allSatisfy(isUnseen) else {
            return nil
        }
        return SpyProblem(
            .error,
            at: parent.place,
            "'\(parent.child)' inherits '\(parent.name)' through a scoped import of "
                + "\(providers.joined(separator: " and ")), which doesn't bring in the '\(bareName)Spy' "
                + "@GenerateSpies writes there; import \(providers.joined(separator: " or ")) whole in this file"
        )
    }

    /// The error for `parent`, if any, given where a protocol of each name has a spy. A parent
    /// named with its module, such as `Storage.Store`, is looked for in that module: one
    /// `@GenerateSpies` spies there is fine, while one marked there gets its spy in the test
    /// target, where the module's name can't reach it.
    private static func problem(
        for parent: ModuleSpyList.Parent,
        spied: (String) -> Bool,
        replaced: (String) -> Bool,
        spiedIn: (String, String) -> Bool,
        writtenIn: (String, String) -> Bool
    ) -> SpyProblem? {
        let parts = parent.name.split(separator: ".").map(String.init)
        if parts.count == 2, writtenIn(parts[0], parts[1]) {
            return SpyProblem(
                .error,
                at: parent.place,
                "'\(parent.child)' inherits '\(parent.name)' with its module's name, which its spy can't "
                    + "forward to; write it '\(parts[1])'"
            )
        }
        // A parent the test target writes by hand in one place but that is written elsewhere, such
        // as in the other branch of an `#if`, is let through: the compiler judges each build.
        if replaced(parent.name), !spied(parent.name) {
            return SpyProblem(
                .error,
                at: parent.place,
                "'\(parent.child)' inherits '\(parent.name)', whose spy the test target writes by hand, which the "
                    + "written spy can't forward to; remove the test target's '\(parent.name)Spy', or write "
                    + "'\(parent.child)Spy' by hand too"
            )
        }
        let isSpied = parts.count == 2 ? spiedIn(parts[0], parts[1]) : spied(parent.name)
        guard !isSpied else {
            return nil
        }
        let protocolName = parts.last ?? parent.name
        return SpyProblem(
            .error,
            at: parent.place,
            "'\(parent.child)' inherits '\(parent.name)', which has no spy for its spy to forward to; "
                + "mark '\(protocolName)' with `\(SpyMarker.text)` too, in a module the test target depends on "
                + "and this file imports"
        )
    }
}
