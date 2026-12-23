//
//  RecordedTypes.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// A type with a generic parameter in it, as its spy records it.
    struct Erased {
        /// The type the spy records, such as `[any Tag]` for `[T]`.
        let type: String
        /// The generic parameter's name, such as `T`.
        let parameter: String
    }

    /// The type a spy records for a set of a generic parameter.
    static let setOfAnyHashable = "Swift.Set<Swift.AnyHashable>"

    /// Each generic parameter's name, and the type its spy records it as: `any` of its constraints,
    /// or `Any` when it has none. Refuses what a spy can't record: a `where` clause or a pack. A
    /// constraint that names another generic parameter is refused only where a spy writes it, by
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
                parameter.inheritedType.map { inherited in "any " + inherited.trimmedDescription } ?? "Any"
        }
        return generics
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

    /// The type a spy records for a type that is a generic parameter, or an array, an optional, a
    /// dictionary's value or a set of one, with that parameter's name; `nil` for any other type.
    /// A set is recorded as `Set<AnyHashable>`, because `any` of a protocol isn't `Hashable`.
    static func erased(_ type: TypeSyntax, generics: [String: String]) -> Erased? {
        func generic(_ element: some SyntaxProtocol) -> Erased? {
            guard let name = FunctionRequirement.generic(named: element.trimmedDescription, in: generics),
                let erased = generics[name]
            else {
                return nil
            }
            return Erased(type: erased, parameter: name)
        }
        if let whole = generic(type) {
            return whole
        }
        if let array = type.as(ArrayTypeSyntax.self), let element = generic(array.element) {
            return Erased(type: "[\(element.type)]", parameter: element.parameter)
        }
        if let optional = type.as(OptionalTypeSyntax.self), let wrapped = generic(optional.wrappedType) {
            return Erased(type: "(\(wrapped.type))?", parameter: wrapped.parameter)
        }
        if let dictionary = type.as(DictionaryTypeSyntax.self), !mentionsGeneric(dictionary.key, generics),
            let value = generic(dictionary.value)
        {
            return Erased(type: "[\(dictionary.key.trimmedDescription): \(value.type)]", parameter: value.parameter)
        }
        if let set = type.as(IdentifierTypeSyntax.self), set.name.text == "Set",
            let arguments = set.genericArgumentClause?.arguments, arguments.count == 1,
            let element = arguments.first.flatMap({ argument in generic(argument.argument) })
        {
            return Erased(type: setOfAnyHashable, parameter: element.parameter)
        }
        return nil
    }

    /// The type a spy records for the metatype of a generic parameter, such as `Failure.Type`:
    /// `Any.Type`, which every metatype converts to, whether the parameter is constrained to a
    /// protocol, a composition or a class, so a function that throws or returns a type its caller
    /// names can take that type; `nil` for any other type.
    static func erasedMetatype(_ type: TypeSyntax, generics: [String: String]) -> String? {
        guard let metatype = type.as(MetatypeTypeSyntax.self), metatype.metatypeSpecifier.text == "Type",
            generic(named: metatype.baseType.trimmedDescription, in: generics) != nil
        else {
            return nil
        }
        return "Any.Type"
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
    private static func genericReference(in type: some SyntaxProtocol, _ generics: [String: String]) -> TokenSyntax? {
        type.tokens(viewMode: .sourceAccurate).first { token in
            generic(named: token.text, in: generics) != nil && startsTypeLookup(token)
        }
    }

    /// Whether a type mentions a generic parameter anywhere in it.
    private static func mentionsGeneric(_ type: some SyntaxProtocol, _ generics: [String: String]) -> Bool {
        genericReference(in: type, generics) != nil
    }

    /// Refuses a type that mentions a generic parameter without being it.
    static func refuseNested(_ type: some SyntaxProtocol, generics: [String: String], in subject: String) throws {
        let mentioned = genericReference(in: type, generics)
        if let name = mentioned?.text {
            throw UnderstudyError(
                "\(subject) uses '\(name)' inside another type; write its double by hand",
                at: type
            )
        }
    }

    /// The type a spy records for a parameter: `@escaping` dropped, `some` turned into `any`, a
    /// generic parameter as the type ``erasedGenerics(of:in:)`` gives it, the metatype of one as
    /// ``erasedMetatype(_:generics:)`` gives it, and a variadic parameter as an array.
    static func storedType(
        of parameter: FunctionParameterSyntax,
        generics: [String: String],
        in subject: String
    ) throws -> String {
        let type = try storableType(of: parameter, in: subject)
        // `var` because a generic, a `some` or a variadic parameter replaces it below.
        var text = type.trimmedDescription
        if let erased = erased(type, generics: generics) {
            if erased.type != setOfAnyHashable {
                try refuseConstraintNamingGeneric(erased.parameter, near: parameter, generics: generics, in: subject)
            }
            text = erased.type
        } else if let metatype = erasedMetatype(type, generics: generics) {
            text = metatype
        } else {
            try refuseNested(type, generics: generics, in: subject)
        }
        if let someOrAny = type.as(SomeOrAnyTypeSyntax.self), someOrAny.someOrAnySpecifier.text == "some" {
            text = "any " + someOrAny.constraint.trimmedDescription
        }
        if parameter.ellipsis != nil {
            text = "[\(text)]"
        }
        return text
    }

    /// The type a spy can store for `parameter` as written: without `@escaping`, and `T?` for
    /// `T!`, a spelling only a declaration takes. An `inout` parameter's is the type of the value
    /// it passes. Refuses a `borrowing` or `consuming` parameter, which a spy can't copy, and an
    /// autoclosure.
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
                let name = attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription
                if name == "autoclosure" {
                    return true
                }
                return name != "escaping"
            }
            let isAutoclosure = kept.contains { attribute in
                attribute.as(AttributeSyntax.self)?.attributeName.trimmedDescription == "autoclosure"
            }
            if isAutoclosure {
                throw UnderstudyError("\(subject) takes an autoclosure; write its double by hand", at: parameter)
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
