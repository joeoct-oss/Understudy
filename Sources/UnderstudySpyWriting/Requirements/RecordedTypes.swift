//
//  RecordedTypes.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// What a spy records a parameter as.
    struct Stored {
        /// The type it records.
        let type: String
        /// How the body turns the argument into that type; `nil` when it passes it as it is.
        let erased: Erased?
    }

    /// Each generic parameter's name, and the type its spy records it as: `any` of its constraints,
    /// as ``recordedType(constrainedTo:)`` gives it, or `Any` when it has none. Refuses what a spy
    /// can't record: a `where` clause or a pack. A constraint that names another generic parameter
    /// is refused only where a spy writes it, by
    /// ``refuseConstraintNamingGeneric(_:near:generics:in:)``.
    static func erasedGenerics(of declaration: FunctionDeclSyntax, in subject: String) throws -> [String: String] {
        guard let clause = declaration.genericParameterClause else {
            return [:]
        }
        if declaration.genericWhereClause != nil || clause.genericWhereClause != nil {
            throw UnderstudyError("\(subject) has a where clause; write its double by hand", at: declaration.name)
        }
        // `var` because the loop below adds each generic parameter.
        var generics: [String: String] = [:]
        for parameter in clause.parameters {
            if parameter.specifier != nil {
                let message = "\(subject) takes a parameter pack; write its double by hand"
                throw UnderstudyError(message, at: declaration.name)
            }
            generics[parameter.name.text] =
                parameter.inheritedType.map(recordedType(constrainedTo:)) ?? "Any"
        }
        return generics
    }

    /// Refuses `erased` when a generic parameter whose constraint it writes has one that
    /// ``refuseConstraintNamingGeneric(_:near:generics:in:)`` refuses.
    static func refuseConstraints(
        of erased: Erased,
        near node: some SyntaxProtocol,
        generics: [String: String],
        in subject: String
    ) throws {
        for constrained in erased.constrained {
            try refuseConstraintNamingGeneric(constrained, near: node, generics: generics, in: subject)
        }
    }

    /// Refuses the generic parameter `name` when its constraint names another generic parameter, as
    /// in `Item: Wrapped<Value>`. Call it only where a spy writes that constraint: a value recorded
    /// as `any` of it, a returned or a thrown generic, which a class's forwarder keeps without the
    /// other parameter. A set of it is recorded as `Set<AnyHashable>` and needs no call, unless a
    /// class's forwarder returns it. `node` is any part of the function that declares the
    /// parameter.
    static func refuseConstraintNamingGeneric(
        _ name: String,
        near node: some SyntaxProtocol,
        generics: [String: String],
        in subject: String
    ) throws {
        // `var` because the loop below climbs to the function that declares `name`.
        var ancestor = node.parent
        while let current = ancestor, !current.is(FunctionDeclSyntax.self) {
            ancestor = current.parent
        }
        guard let clause = ancestor?.as(FunctionDeclSyntax.self)?.genericParameterClause,
            let declared = clause.parameters.first(where: { parameter in
                unescaped(parameter.name.text) == unescaped(name)
            }),
            let inherited = declared.inheritedType,
            let named = inherited.tokens(viewMode: .sourceAccurate).first(where: { token in
                // `Swift.Error` names the standard library's type, not a parameter `Error`, and
                // `@Sendable` names an attribute, not a parameter `Sendable`.
                token.parent?.is(IdentifierTypeSyntax.self) == true
                    && startsTypeLookup(token)
                    && generic(named: token.text, in: generics) != nil
            })
        else {
            return
        }
        let message =
            "\(subject) constrains '\(declared.name.text)' with its generic parameter "
            + "'\(named.text)'; write its double by hand"
        throw UnderstudyError(message, at: named)
    }

    /// `name` without the backticks that let a keyword be a name.
    static func unescaped(_ name: String) -> String {
        name.filter { character in character != "`" }
    }

    /// The generic parameter `name` names, as its declaration writes it; `nil` when it names none.
    /// Names are matched without backticks, so `Failure` and `` `Failure` `` are one name.
    static func generic(named name: String, in generics: [String: String]) -> String? {
        let bare = unescaped(name)
        return generics.keys.first { key in unescaped(key) == bare }
    }

    /// Whether a name token starts a type lookup, so it can name a generic parameter: not a member
    /// after a dot, as in `Codes.Value`, not part of an attribute, as in `@Sendable () -> Void` or
    /// `@convention(c) () -> Void`, and not a tuple label or a function type's parameter name,
    /// right after `(`, `,` or `_` and right before `:`, as in `(Value: Int)` or
    /// `(_ Value: Int)`. A dictionary key, `[Value: Int]`, starts a lookup. A keyword, such as
    /// the `some` of `some Equatable`, never does, even next to a generic named `` `some` ``.
    static func startsTypeLookup(_ token: TokenSyntax) -> Bool {
        guard case .identifier = token.tokenKind else {
            return false
        }
        let before = token.previousToken(viewMode: .sourceAccurate)?.tokenKind
        if before == .period || before == .atSign {
            return false
        }
        // `var` because the loop below climbs out of an attribute, if the token is in one.
        var ancestor = token.parent
        while let current = ancestor {
            if current.is(AttributeSyntax.self) {
                return false
            }
            ancestor = current.parent
        }
        let isBeforeColon = token.nextToken(viewMode: .sourceAccurate)?.tokenKind == .colon
        let isAfterOpening = before == .leftParen || before == .comma || before == .wildcard
        return !(isBeforeColon && isAfterOpening)
    }

    /// The first token of a type that names a generic parameter; `nil` when none does.
    static func genericReference(in type: some SyntaxProtocol, _ generics: [String: String]) -> TokenSyntax? {
        type.tokens(viewMode: .sourceAccurate).first { token in
            generic(named: token.text, in: generics) != nil && startsTypeLookup(token)
        }
    }

    /// Whether a type mentions a generic parameter anywhere in it.
    static func mentionsGeneric(_ type: some SyntaxProtocol, _ generics: [String: String]) -> Bool {
        genericReference(in: type, generics) != nil
    }

    /// Refuses a type that mentions a generic parameter without being it.
    static func refuseNested(_ type: TypeSyntax, generics: [String: String], in subject: String) throws {
        try refuseGenericFailure(in: type, generics: generics, subject: subject)
        let mentioned = genericReference(in: type, generics)
        if let name = mentioned?.text {
            throw UnderstudyError(
                "\(subject) uses '\(name)' inside another type; write its double by hand",
                at: type
            )
        }
    }

    /// What a spy records a parameter as: `@escaping` dropped, `some` turned into `any`, a type
    /// with a generic parameter in it as ``erased(_:generics:keepingClosures:)`` gives it, the
    /// metatype of one as ``erasedMetatype(_:generics:)`` gives it, a variadic parameter as an
    /// array, and an `@autoclosure` as the type of its value.
    static func storedType(
        of parameter: FunctionParameterSyntax,
        generics: [String: String],
        in subject: String
    ) throws -> Stored {
        let autoclosure = try AutoclosureArgument(parameter, generics: generics, in: subject)
        let type = try autoclosure?.valueType ?? storableType(of: parameter, in: subject)
        // A changed closure can't turn back into the caller's, so an `inout` one isn't kept.
        let isInout = parameter.type.as(AttributedTypeSyntax.self)?.specifiers.contains(where: isInout) == true
        let erased =
            erased(type, generics: generics, keepingClosures: !isInout) ?? erasedMetatype(type, generics: generics)
        if let erased {
            if erased.holdsClosure {
                try refuseNonescapingClosure(parameter, in: subject)
            }
            try refuseConstraints(of: erased, near: parameter, generics: generics, in: subject)
            // A variadic argument arrives as an array.
            let stored = parameter.ellipsis == nil ? erased : .array(of: erased)
            return Stored(type: stored.type, erased: stored)
        }
        try refuseNested(type, generics: generics, in: subject)
        // `var` because an opaque type is recorded as `any` of its constraint below.
        var text = type.trimmedDescription
        if let opaque = type.as(SomeOrAnyTypeSyntax.self), opaque.someOrAnySpecifier.text == "some" {
            text = recordedType(constrainedTo: opaque.constraint)
        }
        return Stored(type: parameter.ellipsis == nil ? text : "[\(text)]", erased: nil)
    }

    /// The type a spy can store for `parameter` as written: without `@escaping`, and `T?` for
    /// `T!`, a spelling only a declaration takes. An `inout` parameter's is the type of the value
    /// it passes. Refuses a `borrowing` or `consuming` parameter, which a spy can't copy.
    static func storableType(of parameter: FunctionParameterSyntax, in subject: String) throws -> TypeSyntax {
        // `var` because an `@escaping` attribute is taken off below.
        var type = parameter.type
        if let attributed = type.as(AttributedTypeSyntax.self) {
            let ownership = attributed.specifiers.map(\.trimmedDescription)
                .first { specifier in specifier == "borrowing" || specifier == "consuming" }
            if let ownership {
                let message = "\(subject) takes a \(ownership) parameter; write its double by hand"
                throw UnderstudyError(message, at: parameter)
            }
            let kept = attributed.attributes.filter { attribute in
                attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription != "escaping"
            }
            let specifiers = attributed.specifiers.filter { specifier in !isInout(specifier) }
            // With nothing left before it, the type is the one it wraps, which may be a generic
            // parameter.
            type =
                kept.isEmpty && specifiers.isEmpty
                ? attributed.baseType
                : TypeSyntax(attributed.with(\.attributes, kept).with(\.specifiers, specifiers))
        }
        // A spy can't store `T!`, a spelling only a declaration takes, so it stores `T?`.
        if let unwrapped = type.as(ImplicitlyUnwrappedOptionalTypeSyntax.self) {
            type = TypeSyntax(OptionalTypeSyntax(wrappedType: unwrapped.wrappedType))
        }
        return type
    }
}
