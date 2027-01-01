//
//  SpyCalls.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The code a requirement's body calls its spy with, and writes its `inout` arguments back with.
extension [FunctionRequirement.Parameter] {
    /// The type a spy records these parameters as: nothing, the one parameter's type, or a
    /// labelled tuple of them all.
    var recordedType: String {
        switch count {
        case 0:
            return GeneratedName.void
        case 1:
            return self[0].type
        default:
            return "(" + map { parameter in "\(parameter.name): \(parameter.type)" }.joined(separator: ", ") + ")"
        }
    }

    /// Whether any is `inout`, so the body calls its spy with `changing:`.
    private var hasInout: Bool {
        contains { parameter in parameter.inoutArgument != nil }
    }

    /// The name of the variable a body keeps its arguments in while its spy may change them.
    private var changedInput: String {
        unusedName("__understudy_input")
    }

    /// The `inout` argument itself, when it is the only argument and its spy records it as it's
    /// written, so the spy can change it in place; `nil` otherwise.
    private var changedInPlace: FunctionRequirement.Parameter? {
        count == 1 && first?.inoutArgument != nil && first?.inoutArgument?.erased == nil ? first : nil
    }

    /// The variable a body passes its spy to change: the `inout` argument itself, or the one that
    /// keeps them all.
    private var changedArgument: String {
        "&" + (changedInPlace?.reference ?? changedInput)
    }

    /// The argument a body passes `spy` for these parameters, in the shape of ``recordedType``.
    private func recordedArgument(on spy: String) -> String {
        switch count {
        case 0:
            return ""
        case 1:
            return self[0].recordedValue(on: spy)
        default:
            return "(" + recordedFields(on: spy).joined(separator: ", ") + ")"
        }
    }

    /// Each argument as a field of the tuple the spy records, such as `level: level`.
    private func recordedFields(on spy: String) -> [String] {
        map { parameter in "\(parameter.name): \(parameter.recordedValue(on: spy))" }
    }

    /// `name`, with as many underscores after it as it takes for no parameter to have that name, so
    /// the body's own variable never hides one.
    private func unusedName(_ name: String) -> String {
        let isTaken = contains { parameter in FunctionRequirement.unescaped(parameter.name) == name }
        return isTaken ? unusedName(name + "_") : name
    }

    /// The call that records these arguments on `spy`, a member of `owner` such as `self`, and
    /// gives its answer: through `respond` when the requirement is async, so the test can hold the
    /// call. `attempt` is `try ` when the spy throws. With an `inout` argument, the spy may change
    /// its input, and ``writingBack(from:)`` goes before the call. When `askingForScript`, the
    /// call gives `nil` for one the test scripts no answer for.
    func call(
        on owner: String,
        spy: String,
        attempt: String,
        isAsync: Bool,
        askingForScript: Bool = false
    ) -> String {
        let member = "\(owner).\(spy)"
        guard !askingForScript else {
            let method = isAsync ? "await \(member).scriptedResponse" : "\(member).scriptedAnswer"
            let argument = isEmpty ? "()" : recordedArgument(on: spy)
            return "\(attempt)\(method)(\(hasInout ? "toChanging: " + changedArgument : "to: " + argument))"
        }
        guard hasInout else {
            return isAsync
                ? "\(attempt)await \(member).respond(to: \(isEmpty ? "()" : recordedArgument(on: spy)))"
                : "\(attempt)\(member)(\(recordedArgument(on: spy)))"
        }
        return isAsync
            ? "\(attempt)await \(member).respond(toChanging: \(changedArgument))"
            : "\(attempt)\(member)(changing: \(changedArgument))"
    }

    /// The statements that go before the call on `spy` when it may change more than one plain
    /// `inout` argument: they keep the arguments in the shape the spy records, and write the
    /// `inout` ones back when the body ends, even by throwing. A changed value of another type than
    /// the generic one the caller passed stops the test, naming the spy and both types. Empty when
    /// there is nothing to write back, or the spy changes the argument in place.
    func writingBack(from spy: String) -> String {
        guard hasInout, changedInPlace == nil else {
            return ""
        }
        let writes = enumerated().compactMap { index, parameter -> String? in
            guard let inoutArgument = parameter.inoutArgument else {
                return nil
            }
            // By position, since `input.self` would be the whole input.
            let value = count == 1 ? changedInput : "\(changedInput).\(index)"
            guard let erased = inoutArgument.erased else {
                return "\(parameter.reference) = \(value)"
            }
            let written = unusedName("__understudy_written")
            let plainName = FunctionRequirement.unescaped(parameter.name)
            let stopping = { (changed: String, type: String) in
                "\(GeneratedName.fatalError)(\"@GenerateSpies: \(spy) changed '\(plainName)' to "
                    + "\\(Swift.type(of: \(changed))), not \\((\(type)).self)\")"
            }
            if let restored = erased.restoring(value, stopping: stopping) {
                return "\(parameter.reference) = \(restored)"
            }
            return """
                if let \(written) = \(value) as? \(erased.written) {
                    \(parameter.reference) = \(written)
                } else {
                    \(stopping(value, erased.written))
                }
                """
        }
        return """
            var \(changedInput): \(recordedType) = \(recordedArgument(on: spy))
            defer {
            \(writes.joined(separator: "\n").indented)
            }

            """
    }
}
