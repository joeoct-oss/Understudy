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

    /// An error at each protocol whose name another module marks too.
    private static func clashes(in lists: [ModuleSpyList]) -> [SpyProblem] {
        let markings = lists.flatMap { list in list.marked.map { marked in (name: marked.name, module: list.module) } }
        let modulesByName = Dictionary(grouping: markings, by: \.name).mapValues { group in group.map(\.module) }
        return lists.flatMap { list in
            list.marked.compactMap { marked -> SpyProblem? in
                let modules = modulesByName[marked.name] ?? []
                guard Set(modules).count > 1 else {
                    return nil
                }
                let others = modules.filter { module in module != list.module }
                return SpyProblem(
                    .error,
                    at: marked.place,
                    "'\(marked.name)' is marked in \(list.module) and in \(others.joined(separator: " and ")), "
                        + "and both spies would be named '\(marked.name)Spy'; rename one of the protocols, or "
                        + "remove `\(SpyMarker.text)` from one and write its spy in the test target as a "
                        + "@GenerateSpies class or actor"
                )
            }
        }
    }

    /// An error at each marked protocol that inherits a protocol with no spy: one neither marked
    /// in a tested module nor given `@GenerateSpies` in its own.
    private static func missingParents(in lists: [ModuleSpyList]) -> [SpyProblem] {
        let modules = Set(lists.map(\.module))
        let spied = Set(lists.flatMap { list in list.marked.map(\.name) + list.macroSpied })
        return lists.flatMap(\.parents).compactMap { parent -> SpyProblem? in
            let parts = parent.name.split(separator: ".").map(String.init)
            if parts.count == 2, modules.contains(parts[0]), spied.contains(parts[1]) {
                return SpyProblem(
                    .error,
                    at: parent.place,
                    "'\(parent.child)' inherits '\(parent.name)' with its module's name, which its spy can't "
                        + "forward to; write it '\(parts[1])'"
                )
            }
            guard !spied.contains(parent.name) else {
                return nil
            }
            let protocolName = parts.last ?? parent.name
            return SpyProblem(
                .error,
                at: parent.place,
                "'\(parent.child)' inherits '\(parent.name)', which has no spy for its spy to forward to; "
                    + "mark '\(protocolName)' with `\(SpyMarker.text)` too, in a module the test target depends on"
            )
        }
    }
}
