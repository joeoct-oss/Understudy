//
//  RethrownClosures.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

/// How the macros read the closures a `rethrows` requirement takes: which ones throw, which ones
/// the spy can keep, and which shapes it refuses.
extension FunctionRequirement {
    /// Whether a type is a closure that throws, such as `() throws -> Void`,
    /// `@escaping (Int) async throws -> Void`, `(() throws -> Void)` or `(() throws -> Void)?`.
    static func isThrowingFunction(_ type: TypeSyntax) -> Bool {
        if let function = type.as(FunctionTypeSyntax.self) {
            return function.effectSpecifiers?.throwsClause != nil
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return isThrowingFunction(attributed.baseType)
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            return isThrowingFunction(optional.wrappedType)
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1,
            let only = tuple.elements.first, only.firstName == nil
        {
            return isThrowingFunction(only.type)
        }
        return false
    }

    /// Whether a type is a closure, such as `() -> Void`, `@Sendable () -> Void` or `(() -> Void)`.
    static func isFunction(_ type: TypeSyntax) -> Bool {
        if type.is(FunctionTypeSyntax.self) {
            return true
        }
        if let attributed = type.as(AttributedTypeSyntax.self) {
            return isFunction(attributed.baseType)
        }
        if let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1,
            let only = tuple.elements.first, only.firstName == nil
        {
            return isFunction(only.type)
        }
        return false
    }

    /// Refuses a `rethrows` function whose throwing closure the macros can't see, because its
    /// type is a name, such as `_ body: Body` with `typealias Body = () throws -> Void`. Swift
    /// needs a throwing closure parameter for `rethrows`, so when none is written out, one is
    /// behind a name, and the spy would try to keep that closure, which doesn't escape. Also
    /// refuses one that takes a closure that doesn't throw or escape, such as
    /// `after finished: () -> Void`, which the spy records and so would try to keep.
    static func refuseHiddenRethrownClosure(
        in parameters: FunctionParameterListSyntax,
        named name: TokenSyntax,
        subject: String
    ) throws {
        let isWrittenOut = parameters.contains { parameter in
            isThrowingFunction(parameter.type)
        }
        if !isWrittenOut {
            throw UnderstudyError(
                "\(subject) rethrows a closure whose type is a name; write the type out or write it by hand",
                at: name
            )
        }
        // A closure that doesn't throw is recorded, so it must escape for the spy to keep it.
        let kept = parameters.first { parameter in
            isFunction(parameter.type)
                && !isThrowingFunction(parameter.type)
                && !isEscaping(parameter.type)
        }
        if let kept {
            let keptName = (kept.secondName ?? kept.firstName).text
            let message =
                "\(subject) takes '\(keptName)', a closure its spy can't keep; "
                + "make it @escaping or write it by hand"
            throw UnderstudyError(message, at: kept.secondName ?? kept.firstName)
        }
    }

    /// Whether a type is marked `@escaping`, such as `@escaping () -> Void`.
    private static func isEscaping(_ type: TypeSyntax) -> Bool {
        type.as(AttributedTypeSyntax.self)?.attributes.contains { attribute in
            attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "escaping"
        } ?? false
    }
}
