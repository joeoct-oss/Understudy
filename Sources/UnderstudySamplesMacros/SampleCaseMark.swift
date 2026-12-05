//
//  SampleCaseMark.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// A `@SampleCase` mark on a case of an enum with `@Sample`, and the case declaration it is on.
struct SampleCaseMark {
    /// The `@SampleCase` attribute, where an error about the mark is shown.
    let attribute: AttributeSyntax
    /// The `case` declaration the mark is on.
    let declaration: EnumCaseDeclSyntax

    /// The one mark the enum's cases carry, or `nil` when none is marked. Marks on cases inside
    /// `#if` count too, so a second mark is caught wherever it is written.
    ///
    /// - Throws: `SampleError` at the second mark, when the enum marks more than one case.
    static func onlyMark(in type: EnumDeclSyntax) throws -> SampleCaseMark? {
        let marks = marks(in: type.memberBlock.members)
        guard marks.count < 2 else {
            throw SampleError(
                "mark only one case with @SampleCase, because sample() returns one case; remove this mark "
                    + "or the first one",
                at: marks[1].attribute
            )
        }
        return marks.first
    }

    /// Whether an attribute is `@SampleCase`, written alone or with its module's name, with or
    /// without backticks.
    static func isMark(_ attribute: AttributeSyntax) -> Bool {
        let name = attribute.attributeName.trimmedDescription.filter { character in character != "`" }
        return name == "SampleCase" || name == "UnderstudySamples.SampleCase"
    }

    /// The marks on the cases of a member list, in the order they are written, including the cases
    /// inside each clause of an `#if`, at any depth. A type nested in the enum is not looked into.
    private static func marks(in members: MemberBlockItemListSyntax) -> [SampleCaseMark] {
        members.flatMap { member -> [SampleCaseMark] in
            if let declaration = member.decl.as(EnumCaseDeclSyntax.self) {
                return declaration.attributes
                    .compactMap { element in element.as(AttributeSyntax.self) }
                    .filter { attribute in isMark(attribute) }
                    .map { attribute in SampleCaseMark(attribute: attribute, declaration: declaration) }
            }
            guard let conditional = member.decl.as(IfConfigDeclSyntax.self) else {
                return []
            }
            return conditional.clauses
                .compactMap { clause in clause.elements?.as(MemberBlockItemListSyntax.self) }
                .flatMap { nested in marks(in: nested) }
        }
    }
}
