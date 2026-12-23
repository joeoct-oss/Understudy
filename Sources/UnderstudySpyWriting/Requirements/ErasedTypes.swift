//
//  ErasedTypes.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import SwiftSyntax

extension FunctionRequirement {
    /// How a value of an ``Erased`` type turns into the type the spy records, and back.
    indirect enum Conversion {
        /// Swift converts it, and casts it back with `as?`.
        case cast
        /// The value's own `method`, `map` or `mapValues`, converts the value inside it, since
        /// Swift casts no `Result` to a `Result` of another type.
        case mapping(method: String, Erased)
    }

    /// A type with a generic parameter in it, as its spy records it, and the code that turns a
    /// value of it into what the spy records and back.
    struct Erased {
        /// The name of the value a mapping converts. Mappings inside one another share it, since
        /// each reads only its own.
        private static let part = "__understudy_part"

        /// The type as the function writes it, such as `[T]`.
        let written: String
        /// The type the spy records, such as `[any Tag]` for `[T]`.
        let type: String
        /// The generic parameter's name, such as `T`.
        let parameter: String
        /// Whether ``type`` holds the generic parameter's constraint: `false` for a set of it,
        /// recorded as `Set<AnyHashable>`, and for its metatype, recorded as `Any.Type`.
        let writesConstraint: Bool
        /// How a value of it converts.
        let conversion: Conversion

        /// A type with a generic parameter in it that Swift converts and casts.
        init(casting written: String, to type: String, parameter: String, writesConstraint: Bool) {
            self.written = written
            self.type = type
            self.parameter = parameter
            self.writesConstraint = writesConstraint
            conversion = .cast
        }

        /// A container whose `method` converts the value of type `held` in it. Swift casts the
        /// container whole when it casts that value and `isCastable` is true.
        init(written: String, type: String, holding held: Self, method: String, isCastable: Bool = true) {
            self.written = written
            self.type = type
            parameter = held.parameter
            writesConstraint = held.writesConstraint
            if isCastable, case .cast = held.conversion {
                conversion = .cast
            } else {
                conversion = .mapping(method: method, held)
            }
        }

        /// An array of values of a type with a generic parameter in it.
        static func array(of element: Self) -> Self {
            Self(
                written: "[\(element.written)]",
                type: "[\(element.type)]",
                holding: element,
                method: "map"
            )
        }

        /// The expression that turns `value` into what the spy records, such as
        /// `result.map { part in part as any Tag }`.
        func recording(_ value: String) -> String {
            guard case .mapping(let method, let held) = conversion else {
                return value
            }
            let converted: String
            if case .cast = held.conversion {
                converted = "\(Self.part) as \(held.type)"
            } else {
                converted = held.recording(Self.part)
            }
            return "\(value).\(method) { \(Self.part) in \(converted) }"
        }

        /// The expression that turns `value`, of the type the spy records, back into the type the
        /// function writes; `nil` when `as?` does. A value inside it of a type the caller didn't
        /// ask for runs what `stopping` writes for that value and the type the caller asked for.
        func restoring(_ value: String, stopping: (_ value: String, _ type: String) -> String) -> String? {
            guard case .mapping(let method, let held) = conversion else {
                return nil
            }
            let typed = "__understudy_typed"
            let restored =
                held.restoring(Self.part, stopping: stopping).map { inner in "return \(inner)" }
                    ?? """
                    guard let \(typed) = \(Self.part) as? \(held.written) else {
                    \(stopping(Self.part, held.written))
                    }
                    return \(typed)
                    """
            return "\(value).\(method) { (\(Self.part)) -> \(held.written) in\n\(restored)\n}"
        }
    }

    /// How a spy records a type that is a generic parameter, a set of one, or an array, an
    /// optional, a dictionary's value or a `Result`'s success of any of these; `nil` for any other
    /// type. A set is recorded as `Set<AnyHashable>`, because `any` of a protocol isn't `Hashable`.
    static func erased(_ type: TypeSyntax, generics: [String: String]) -> Erased? {
        let written = type.trimmedDescription
        if let name = generic(named: written, in: generics), let constraint = generics[name] {
            return Erased(casting: written, to: constraint, parameter: name, writesConstraint: true)
        }
        if let array = type.as(ArrayTypeSyntax.self) {
            return erased(array.element, generics: generics).map(Erased.array(of:))
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            return erased(optional.wrappedType, generics: generics).map { wrapped in
                Erased(written: written, type: "(\(wrapped.type))?", holding: wrapped, method: "map")
            }
        }
        if let dictionary = type.as(DictionaryTypeSyntax.self), !mentionsGeneric(dictionary.key, generics) {
            return erased(dictionary.value, generics: generics).map { value in
                let recorded = "[\(dictionary.key.trimmedDescription): \(value.type)]"
                return Erased(written: written, type: recorded, holding: value, method: "mapValues")
            }
        }
        if let set = type.as(IdentifierTypeSyntax.self), set.name.text == "Set",
            let arguments = set.genericArgumentClause?.arguments, arguments.count == 1,
            let element = arguments.first.flatMap({ argument in
                generic(named: argument.argument.trimmedDescription, in: generics)
            })
        {
            return Erased(
                casting: written,
                to: "Swift.Set<Swift.AnyHashable>",
                parameter: element,
                writesConstraint: false
            )
        }
        return erasedResult(type, generics: generics)
    }

    /// How a spy records a `Result` whose success ``erased(_:generics:)`` records and whose
    /// failure names no generic parameter; `nil` for any other type.
    private static func erasedResult(_ type: TypeSyntax, generics: [String: String]) -> Erased? {
        guard let result = standardGeneric("Result", in: type), result.count == 2,
            !mentionsGeneric(result[1], generics), let success = erased(result[0], generics: generics)
        else {
            return nil
        }
        // `Result` or `Swift.Result`, as written.
        let name = type.is(MemberTypeSyntax.self) ? "Swift.Result" : "Result"
        return Erased(
            written: type.trimmedDescription,
            type: "\(name)<\(success.type), \(result[1].trimmedDescription)>",
            holding: success,
            method: "map",
            isCastable: false
        )
    }

    /// Refuses a `Result`, alone or anywhere in a type, whose failure names a generic parameter:
    /// the spy would record the error as a type no `Result` can hold.
    static func refuseGenericFailure(in type: some SyntaxProtocol, generics: [String: String], subject: String) throws {
        guard let written = Syntax(type).as(TypeSyntax.self), let result = standardGeneric("Result", in: written),
            result.count == 2, let named = genericReference(in: result[1], generics)
        else {
            for child in type.children(viewMode: .sourceAccurate) {
                try refuseGenericFailure(in: child, generics: generics, subject: subject)
            }
            return
        }
        throw UnderstudyError(
            "\(subject) uses its generic parameter '\(named.text)' as a Result's error; write its double by hand",
            at: result[1]
        )
    }

    /// How a spy records the metatype of a generic parameter, such as `Failure.Type`: as
    /// `Any.Type`, which every metatype converts to, whether the parameter is constrained to a
    /// protocol, a composition or a class, so a function that throws or returns a type its caller
    /// names can take that type; `nil` for any other type.
    static func erasedMetatype(_ type: TypeSyntax, generics: [String: String]) -> Erased? {
        guard let metatype = type.as(MetatypeTypeSyntax.self), metatype.metatypeSpecifier.text == "Type",
            let name = generic(named: metatype.baseType.trimmedDescription, in: generics)
        else {
            return nil
        }
        return Erased(casting: type.trimmedDescription, to: "Any.Type", parameter: name, writesConstraint: false)
    }

    /// The generic arguments of a type written as the standard library's `name`, such as `Result`
    /// for `Result<Int, any Error>` or `Swift.Result<Int, any Error>`, with either name in
    /// backticks or not; `nil` for any other type.
    static func standardGeneric(_ name: String, in type: TypeSyntax) -> [TypeSyntax]? {
        let written: TokenSyntax
        let clause: GenericArgumentClauseSyntax?
        if let identifier = type.as(IdentifierTypeSyntax.self) {
            (written, clause) = (identifier.name, identifier.genericArgumentClause)
        } else if let member = type.as(MemberTypeSyntax.self),
            unescaped(member.baseType.trimmedDescription) == "Swift"
        {
            (written, clause) = (member.name, member.genericArgumentClause)
        } else {
            return nil
        }
        guard unescaped(written.text) == name else {
            return nil
        }
        return clause?.arguments.compactMap { argument in Syntax(argument.argument).as(TypeSyntax.self) }
    }
}
