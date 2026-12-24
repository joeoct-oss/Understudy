//
//  ModuleScan+Parents.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftParser
import SwiftSyntax

extension ModuleScan {
    /// The parents `spy` forwards to, each at the place `declaration` writes it, with the modules
    /// its file's `imports` bring it from: a module imported whole, or one whose scoped import,
    /// such as `import protocol Clocks.Store`, names it, written `Store` or with that module's
    /// name, `Clocks.Store`.
    static func parents(
        of spy: ProtocolSpy,
        in declaration: ProtocolDeclSyntax,
        importing imports: [MarkedProtocolFinder.Import],
        converter: SourceLocationConverter
    ) -> [ModuleSpyList.Parent] {
        let inherited = declaration.inheritanceClause?.inheritedTypes.map(\.type) ?? []
        return spy.parents.map { parent in
            // Names are matched without backticks, as the marked and macro-spied names are, so
            // `` `Store` `` is `Store`.
            let name = FunctionRequirement.unescaped(parent.type)
            let written = inherited.first { type in FunctionRequirement.unescaped(type.trimmedDescription) == name }
            let parts = name.split(separator: ".").map(String.init)
            let unqualified = parts.last ?? name
            let qualifier = parts.dropLast().joined(separator: ".")
            let modules = imports.filter { found in
                found.declaration.map { name in
                    name == unqualified && (qualifier.isEmpty || qualifier == found.module)
                } ?? true
            }
            // A module imported whole is taken off later, once the generated file's whole imports
            // and their `#if`s are known, so a whole import under an `#if` counts only there.
            let scoped = Set(modules.filter { found in found.declaration != nil }.map(\.module))
            return ModuleSpyList.Parent(
                name: name,
                child: FunctionRequirement.unescaped(spy.name),
                place: place(of: written.map(Syntax.init) ?? Syntax(declaration.name), converter: converter),
                imports: Set(modules.map(\.module)).sorted(),
                scopedImports: scoped.sorted()
            )
        }
    }

    /// The modules that `imports`, the whole imports of a generated file, bring in wherever `spy`
    /// is compiled: those whose imports' `#if` conditions together hold wherever the spy's do,
    /// such as one with no `#if`, or one under `#if FEATURE` and one under its `#else`. Imports
    /// under conditions too many to try all count, so the check refuses no build the compiler
    /// would take.
    static func modules(
        importedWholeBy imports: [MarkedProtocolFinder.Import],
        whereverIs spy: WrittenSpy
    ) -> Set<String> {
        let spyConditions = CompilationConditions.conjuncts(of: spy.conditions.clauses)
        let conditionsByModule = Dictionary(grouping: imports, by: \.module).mapValues { found in
            found.map { found in CompilationConditions.conjuncts(of: found.conditions.clauses) }
        }
        return Set(
            conditionsByModule.filter { _, alternatives in
                CompilationConditions.alternatives(alternatives, cover: spyConditions, pastLimit: true)
            }.keys
        )
    }

    /// `parent` with the modules in `wholeModules` no longer counted as imported only in part,
    /// since its child's generated file imports them whole.
    static func parent(
        _ parent: ModuleSpyList.Parent,
        importedWholeIn wholeModules: Set<String>
    ) -> ModuleSpyList.Parent {
        ModuleSpyList.Parent(
            name: parent.name,
            child: parent.child,
            place: parent.place,
            imports: parent.imports,
            scopedImports: parent.scopedImports.filter { module in !wholeModules.contains(module) }
        )
    }

    /// `parents`, each told whether a type of its name in its own module hides any imported one
    /// from the child in `marked`: one the child's file can see, compiled wherever the child is.
    /// Only files that name a parent are parsed.
    static func marking(
        _ parents: [ModuleSpyList.Parent],
        of marked: [ModuleSpyList.Marked],
        declaredIn sources: [SpySource]
    ) -> [ModuleSpyList.Parent] {
        let unqualified = Set(parents.map(\.name).filter { name in !name.contains(".") })
        let declared = sources.filter { source in unqualified.contains { name in source.text.contains(name) } }
            .flatMap { source in
                let finder = TopLevelTypeFinder()
                finder.walk(Parser.parse(source: source.text))
                return finder.found.map { found in (path: source.path, found: found) }
            }
        return parents.map { parent in
            // The child is the last protocol of its name in its file that starts at or above the
            // parent, since one file can mark a name once in each branch of an #if.
            let child = marked.last { marking in
                marking.name == parent.child && marking.place.path == parent.place.path
                    && marking.place.line <= parent.place.line
            }
            // A local type hides the imported one when every condition it is compiled under also
            // holds wherever the child is compiled. A typealias doesn't: it may name the imported
            // protocol itself, such as `typealias Store = Clocks.Store`.
            let childConditions = CompilationConditions.conjuncts(of: child?.conditions ?? [])
            let hides = declared.contains { path, found in
                found.name == parent.name && !found.isAlias
                    && (!found.isFileScoped || path == parent.place.path)
                    && CompilationConditions.conjuncts(of: found.clauses).isSubset(of: childConditions)
            }
            return ModuleSpyList.Parent(
                name: parent.name,
                child: parent.child,
                place: parent.place,
                imports: parent.imports,
                scopedImports: parent.scopedImports,
                isDeclaredInModule: hides
            )
        }
    }
}
