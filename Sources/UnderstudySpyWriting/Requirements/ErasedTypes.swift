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
        /// Each part of a tuple converts on its own.
        case parts([Part])
        /// A closure that takes and gives what the spy records calls the one the caller passed.
        case calling(Closure)
    }

    /// One part of a tuple.
    struct Part {
        /// Its label with the colon after it, such as `count: `; empty when it has none.
        let label: String
        /// How it converts; `nil` when it has no generic parameter in it, so it stays as it is.
        let erased: Erased?
    }

    /// A type with a generic parameter in it, as its spy records it. `ErasedValues.swift` writes
    /// the code that turns a value of it into what the spy records and back.
    struct Erased {
        /// The type as the function writes it, such as `[T]`.
        let written: String
        /// The type the spy records, such as `[any Tag]` for `[T]`.
        let type: String
        /// The names of the generic parameters in it, such as `T`.
        let parameters: [String]
        /// The generic parameters whose constraint ``type`` holds: not one of a set, recorded as
        /// `Set<AnyHashable>`, nor one of a metatype, recorded as `Any.Type`.
        let constrained: [String]
        /// How a value of it converts.
        let conversion: Conversion

        /// Whether it is a closure or holds one, which turns into what the spy records but not
        /// back. A class's forwarder takes it as written, and the forwarder's body turns it.
        var holdsClosure: Bool {
            switch conversion {
            case .cast:
                return false
            case .mapping(_, let held):
                return held.holdsClosure
            case .parts(let parts):
                return parts.contains { part in part.erased?.holdsClosure == true }
            case .calling:
                return true
            }
        }

        /// A type with a generic parameter in it that Swift converts and casts.
        init(casting written: String, to type: String, parameter: String, writesConstraint: Bool) {
            self.written = written
            self.type = type
            parameters = [parameter]
            constrained = writesConstraint ? [parameter] : []
            conversion = .cast
        }

        /// A container whose `method` converts the value of type `held` in it. Swift casts the
        /// container whole when it casts that value and `isCastable` is true.
        init(written: String, type: String, holding held: Self, method: String, isCastable: Bool = true) {
            self.written = written
            self.type = type
            parameters = held.parameters
            constrained = held.constrained
            if isCastable, case .cast = held.conversion {
                conversion = .cast
            } else {
                conversion = .mapping(method: method, held)
            }
        }

        /// A closure, recorded as one of `type`.
        init(written: String, type: String, closure: Closure) {
            self.written = written
            self.type = type
            let erased = closure.arguments.map(\.erased) + [closure.result]
            parameters = erased.flatMap { part in part?.parameters ?? [] }
            constrained = erased.flatMap { part in part?.constrained ?? [] }
            conversion = .calling(closure)
        }

        /// A tuple of `parts`.
        init(written: String, type: String, parts: [Part]) {
            self.written = written
            self.type = type
            parameters = parts.flatMap { part in part.erased?.parameters ?? [] }
            constrained = parts.flatMap { part in part.erased?.constrained ?? [] }
            conversion = .parts(parts)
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
    }

    /// How a spy records a type that is a generic parameter, a set of one, or an array, an
    /// optional, a dictionary's value, a `Result`'s success or a tuple of any of these; `nil` for
    /// any other type. A set is recorded as `Set<AnyHashable>`, because `any` of a protocol isn't
    /// `Hashable`.
    /// A closure with a generic parameter in it is recorded only when `keepingClosures` is true: a
    /// spy can hand a test the closure its caller passed, but can't turn one a test wrote back.
    static func erased(_ type: TypeSyntax, generics: [String: String], keepingClosures: Bool) -> Erased? {
        let written = type.trimmedDescription
        if let name = generic(named: written, in: generics), let constraint = generics[name] {
            return Erased(casting: written, to: constraint, parameter: name, writesConstraint: true)
        }
        if let array = type.as(ArrayTypeSyntax.self) {
            return erased(array.element, generics: generics, keepingClosures: keepingClosures).map(Erased.array(of:))
        }
        if let optional = type.as(OptionalTypeSyntax.self) {
            return erased(optional.wrappedType, generics: generics, keepingClosures: keepingClosures).map { wrapped in
                Erased(written: written, type: "(\(wrapped.type))?", holding: wrapped, method: "map")
            }
        }
        if let dictionary = type.as(DictionaryTypeSyntax.self), !mentionsGeneric(dictionary.key, generics) {
            return erased(dictionary.value, generics: generics, keepingClosures: keepingClosures).map { value in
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
        if keepingClosures, let closure = erasedClosure(type, generics: generics) {
            return closure
        }
        return erasedResult(type, generics: generics, keepingClosures: keepingClosures)
            ?? erasedTuple(type, generics: generics, keepingClosures: keepingClosures)
    }

    /// The type in a pair of parentheses that holds one type, which Swift reads as that type,
    /// because it has no tuple of one part: `Value` for `(Value)` and for `(_: Value)`; `nil` for
    /// any other type.
    static func onlyPart(of type: TypeSyntax) -> TypeSyntax? {
        guard let tuple = type.as(TupleTypeSyntax.self), tuple.elements.count == 1 else {
            return nil
        }
        return tuple.elements.first?.type
    }

    /// How a spy records a tuple whose parts are recorded as they are, by
    /// ``erased(_:generics:keepingClosures:)`` or by ``erasedMetatype(_:generics:)``; a type in
    /// parentheses is recorded as the type; `nil` for any other type.
    private static func erasedTuple(
        _ type: TypeSyntax,
        generics: [String: String],
        keepingClosures: Bool
    ) -> Erased? {
        guard let tuple = type.as(TupleTypeSyntax.self), mentionsGeneric(type, generics) else {
            return nil
        }
        if let only = onlyPart(of: type) {
            return erased(only, generics: generics, keepingClosures: keepingClosures)
        }
        // `var` because the loop below adds each part.
        var (parts, types): ([Part], [String]) = ([], [])
        for element in tuple.elements {
            let label = element.firstName.map { name in "\(name.text): " } ?? ""
            let erased =
                erased(element.type, generics: generics, keepingClosures: keepingClosures)
                ?? erasedMetatype(element.type, generics: generics)
            if erased == nil, mentionsGeneric(element.type, generics) {
                return nil
            }
            parts.append(Part(label: label, erased: erased))
            types.append(label + (erased?.type ?? element.type.trimmedDescription))
        }
        return Erased(
            written: type.trimmedDescription,
            type: "(" + types.joined(separator: ", ") + ")",
            parts: parts
        )
    }

    /// How a spy records a `Result` whose success ``erased(_:generics:keepingClosures:)`` records
    /// and whose failure names no generic parameter; `nil` for any other type.
    private static func erasedResult(
        _ type: TypeSyntax,
        generics: [String: String],
        keepingClosures: Bool
    ) -> Erased? {
        guard let result = standardGeneric("Result", in: type), result.count == 2,
            !mentionsGeneric(result[1], generics),
            let success = erased(result[0], generics: generics, keepingClosures: keepingClosures)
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
        if let only = onlyPart(of: type) {
            return erasedMetatype(only, generics: generics)
        }
        guard let metatype = type.as(MetatypeTypeSyntax.self), metatype.metatypeSpecifier.text == "Type",
            let name = generic(named: metatype.baseType.trimmedDescription, in: generics)
        else {
            return nil
        }
        return Erased(casting: type.trimmedDescription, to: "Any.Type", parameter: name, writesConstraint: false)
    }

    /// The generic arguments of a type written as the standard library's `name`, such as `Result`
    /// for `Result<Int, any Error>` or `Swift.Result<Int, any Error>`, with either name in
    /// backticks or not; `nil` for any other type. `modules` are the ones it can be written with.
    static func standardGeneric(
        _ name: String,
        in type: TypeSyntax,
        from modules: Set<String> = ["Swift"]
    ) -> [TypeSyntax]? {
        let written: TokenSyntax
        let clause: GenericArgumentClauseSyntax?
        if let identifier = type.as(IdentifierTypeSyntax.self) {
            (written, clause) = (identifier.name, identifier.genericArgumentClause)
        } else if let member = type.as(MemberTypeSyntax.self),
            modules.contains(unescaped(member.baseType.trimmedDescription))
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
