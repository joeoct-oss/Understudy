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

    /// The expression that turns `value` into what the spy records, such as
    /// `result.map { part in part as any Tag }`. A tuple is read once for each part, so pass
    /// `isCall` for a `value` that is a call, which the expression then makes once.
    func recording(_ value: String, isCall: Bool) -> String {
        if case .cast = conversion {
            return value
        }
        if case .parts = conversion, isCall {
            return "{ (\(Self.part): \(written)) -> \(type) in \(converted(Self.part)) }(\(value))"
        }
        return converted(value)
    }

    /// The expression that turns the value `name` names, of the type the spy records, back into
    /// the type the function writes; `nil` when `as?` does. A value inside it of a type the caller
    /// didn't ask for runs what `stopping` writes.
    func restoring(_ name: String, stopping: Stopping) -> String? {
        switch conversion {
        case .cast:
            return nil
        case .mapping(let method, let held):
            return held.restoringEach(of: name, method: method, stopping: stopping)
        case .parts(let parts):
            return Self.tuple(parts, of: name) { erased, value in erased.restored(value, stopping: stopping) }
        }
    }

    /// The expression that turns the value `name` names into what the spy records.
    private func converted(_ name: String) -> String {
        switch conversion {
        case .cast:
            return "\(name) as \(type)"
        case .mapping(let method, let held):
            return "\(name).\(method) { \(Self.part) in \(held.converted(Self.part)) }"
        case .parts(let parts):
            return Self.tuple(parts, of: name) { erased, value in erased.converted(value) }
        }
    }

    /// The call of `method` on the container `name` names that turns each value in it back into
    /// this type.
    private func restoringEach(of name: String, method: String, stopping: Stopping) -> String {
        let statements = restoringStatements(Self.part, stopping: stopping)
        return "\(name).\(method) { (\(Self.part)) -> \(written) in\n\(statements)\n}"
    }

    /// The expression that turns the value `name` names back into this type, in a closure of its
    /// own when it takes statements.
    private func restored(_ name: String, stopping: Stopping) -> String {
        restoring(name, stopping: stopping)
            ?? "{ () -> \(written) in\n\(restoringStatements(name, stopping: stopping))\n}()"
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
