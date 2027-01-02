//
//  ModuleSpies+Condition.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

extension ModuleSpies {
    /// The same spies, compiled only when `condition` holds: for a module the test target links on
    /// some platforms only, whose import would stop the build on the others. The list holds the
    /// condition too, so protocols of one name in a macOS module and an iOS one don't clash.
    public func compiled(when condition: String) -> Self {
        let clauses = [CompilationConditions.grouped(condition)]
        let conditions = CompilationConditions(clauses: clauses)
        let marked = { (protocols: [ModuleSpyList.Marked]) in
            protocols.map { found in
                ModuleSpyList.Marked(
                    name: found.name,
                    place: found.place,
                    conditions: clauses + found.conditions
                )
            }
        }
        return Self(
            publicSpies: conditions.wrapping(publicSpies) + "\n",
            internalSpies: conditions.wrapping(internalSpies) + "\n",
            list: ModuleSpyList(
                module: list.module,
                marked: marked(list.marked),
                parents: list.parents,
                macroSpied: list.macroSpied,
                replaced: marked(list.replaced)
            ),
            problems: problems
        )
    }
}
