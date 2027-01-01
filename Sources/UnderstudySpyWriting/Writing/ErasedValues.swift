//
//  ErasedValues.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The code that turns a value with a generic parameter in its type into what the spy records, and
/// back into the type the caller asks for.
extension FunctionRequirement.Erased {
    /// What a stop message is written from: the value of the wrong type, and the type the caller
    /// asked for.
    typealias Stopping = (_ value: String, _ type: String) -> String

    /// The name of the value a closure converts. Closures inside one another share it, since each
    /// reads only its own.
    private static let part = "__understudy_part"

    /// The tuple of `parts` read from the tuple `name` names, each part with a generic parameter
    /// in it turned by `converting`.
    private static func tuple(
        _ parts: [FunctionRequirement.Part],
        of name: String,
        converting: (_ erased: Self, _ value: String) -> String
    ) -> String {
        let values = parts.enumerated().map { index, part in
            let value = "\(name).\(index)"
            return part.label + (part.erased.map { erased in converting(erased, value) } ?? value)
        }
        return "(" + values.joined(separator: ", ") + ")"
    }

    /// The expression that turns `value` into what the spy records, such as `result.map { part in
    /// part as any Tag }`. A tuple is read once for each part, and a closure each time the test
    /// calls it, so pass `isCall` for a `value` that is a call, which the expression then makes
    /// once. A recorded closure called with a value of a type its caller didn't ask for runs what
    /// `stopping` writes.
    func recording(_ value: String, isCall: Bool, stopping: Stopping) -> String {
        if case .cast = conversion {
            return value
        }
        let turned = converted(isCall ? Self.part : value, stopping: stopping)
        switch conversion {
        case .parts where isCall:
            return "{ (\(Self.part): \(written)) -> \(type) in \(turned) }(\(value))"
        case .calling where isCall:
            return "{ (\(Self.part): @escaping \(written)) -> \(type) in return \(turned) }(\(value))"
        case .cast, .mapping, .parts, .calling:
            return converted(value, stopping: stopping)
        }
    }

    /// The expression that turns the value `name` names, of the type the spy records, back into
    /// the type the function writes; `nil` when `as?` does. A value inside it of a type the caller
    /// didn't ask for runs what `stopping` writes. A closure never turns back:
    /// ``FunctionRequirement/erased(_:generics:keepingClosures:)`` gives none where one would.
    func restoring(_ name: String, stopping: Stopping) -> String? {
        switch conversion {
        case .cast, .calling:
            return nil
        case .mapping(let method, let held):
            return held.restoringEach(of: name, method: method, stopping: stopping)
        case .parts(let parts):
            return Self.tuple(parts, of: name) { erased, value in erased.restored(value, stopping: stopping) }
        }
    }

    /// The expression that turns the value `name` names into what the spy records.
    private func converted(_ name: String, stopping: Stopping) -> String {
        switch conversion {
        case .cast:
            return "\(name) as \(type)"
        case .mapping(let method, let held):
            return "\(name).\(method) { \(Self.part) in \(held.converted(Self.part, stopping: stopping)) }"
        case .parts(let parts):
            return Self.tuple(parts, of: name) { erased, value in erased.converted(value, stopping: stopping) }
        case .calling(let closure):
            return closure.calling(name, as: type, stopping: stopping)
        }
    }

    /// The call of `method` on the container `name` names that turns each value in it back into
    /// this type.
    private func restoringEach(of name: String, method: String, stopping: Stopping) -> String {
        let statements = restoringStatements(Self.part, stopping: stopping)
        return "\(name).\(method) { (\(Self.part)) -> \(written) in\n\(statements.indented)\n}"
    }

    /// The expression that turns the value `name` names back into this type, in a closure of its
    /// own when it takes statements.
    fileprivate func restored(_ name: String, stopping: Stopping) -> String {
        restoring(name, stopping: stopping)
            ?? "{ () -> \(written) in\n\(restoringStatements(name, stopping: stopping).indented)\n}()"
    }

    /// The statements that return the value `name` names as this type.
    private func restoringStatements(_ name: String, stopping: Stopping) -> String {
        if let restored = restoring(name, stopping: stopping) {
            return "return \(restored)"
        }
        let typed = "__understudy_typed"
        return """
            guard let \(typed) = \(name) as? \(written) else {
                \(stopping(name, written))
            }
            return \(typed)
            """
    }
}

extension FunctionRequirement.Closure {
    /// The closure the spy records, which calls the one `name` names: it turns each argument back
    /// into the caller's type, and what the call gives into what the spy records. `type` is its
    /// type.
    fileprivate func calling(
        _ name: String,
        as type: String,
        stopping: FunctionRequirement.Erased.Stopping
    ) -> String {
        let names = arguments.indices.map { index in "__understudy_argument\(index)" }
        let taken = zip(names, arguments).map { name, argument in "\(name): \(argument.type)" }
        let passed = zip(names, arguments).map { name, argument in
            argument.erased?.restored(name, stopping: stopping) ?? name
        }
        let attempt = (throwsError ? "try " : "") + (isAsync ? "await " : "")
        // A tuple's closure is taken out of it first: a `@Sendable` closure can't hold the whole
        // tuple, whose other parts may not be `Sendable`. One named like an argument of the closure
        // gets another name, since the argument would hide it.
        let needsName = name.contains(".") || names.contains(FunctionRequirement.unescaped(name))
        let called = needsName ? "__understudy_called" : name
        let captured = needsName ? "[\(called) = \(name)] " : ""
        let call = "\(attempt)\(called)(\(passed.joined(separator: ", ")))"
        let given = result?.recording(call, isCall: true, stopping: stopping) ?? call
        let closure = """
            { \(attributes)\(captured)(\(taken.joined(separator: ", ")))\(effects) -> \(resultType) in
            \("return \(given)".indented)
            }
            """
        // Swift 6.4 crashes on a closure with a typed `throws` written as an argument of a generic
        // type's method, as a spy's is, so a closure of its own gives it.
        return hasTypedThrow ? "{ () -> \(type) in\n\("return \(closure)".indented)\n}()" : closure
    }
}
