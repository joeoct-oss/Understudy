//
//  ModuleScan+Parents.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension ModuleScan {
    /// The parents `spy` forwards to, each at the place `declaration` writes it, with the modules
    /// its file imports.
    static func parents(
        of spy: ProtocolSpy,
        in declaration: ProtocolDeclSyntax,
        importing imported: [String],
        converter: SourceLocationConverter
    ) -> [ModuleSpyList.Parent] {
        let inherited = declaration.inheritanceClause?.inheritedTypes.map(\.type) ?? []
        return spy.parents.map { parent in
            let written = inherited.first { type in type.trimmedDescription == parent.type }
            return ModuleSpyList.Parent(
                name: parent.type,
                child: spy.name,
                place: place(of: written.map(Syntax.init) ?? Syntax(declaration.name), converter: converter),
                imports: imported
            )
        }
    }

    /// `parents`, each told whether the module declares a type of its name itself: only files
    /// that name it are parsed.
    static func marking(
        _ parents: [ModuleSpyList.Parent],
        declaredIn sources: [SpySource]
    ) -> [ModuleSpyList.Parent] {
        let unqualified = Set(parents.map(\.name).filter { name in !name.contains(".") })
        let naming = sources.filter { source in unqualified.contains { name in source.text.contains(name) } }
        let declared = DeclaredTypeNames.names(in: naming)
        return parents.map { parent in
            ModuleSpyList.Parent(
                name: parent.name,
                child: parent.child,
                place: parent.place,
                imports: parent.imports,
                isDeclaredInModule: declared.everywhere.contains(parent.name)
                    || declared.conditional[parent.name] != nil
            )
        }
    }
}
