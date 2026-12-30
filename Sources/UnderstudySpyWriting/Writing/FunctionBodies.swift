//
//  FunctionBodies.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The body that calls a function requirement's spy and returns its answer.
extension FunctionRequirement {
    /// The statements that call `spy` and return its answer, cast back to the generic parameter
    /// the requirement returns, with the spy's error rethrown as the typed `throws` names. A
    /// wrong-typed answer or error stops the test, naming the spy and both types. `isForwarded`
    /// says that the body is a class's forwarder's, which takes the values of autoclosures.
    func body(on spy: String, isForwarded: Bool = false) -> String {
        let arguments = isForwarded ? parameters.map(\.evaluated) : parameters
        let answer = answer(on: spy, passing: arguments)
        return arguments.writingBack(from: spy) + Self.rethrowing(answer, as: typedError, from: spy)
    }

    /// The statements that call `spy` and return its answer, cast back to the generic parameter
    /// the requirement returns. A wrong-typed answer stops the test, naming the spy and both types.
    private func answer(on spy: String, passing arguments: [Parameter]) -> String {
        let call = call(on: spy, passing: arguments)
        let answer = GeneratedName.answer
        guard returnedErased != nil else {
            return "return " + call
        }
        let fetch =
            returnsOptional
            ? "guard let \(answer) = \(call) else {\n    return nil\n}"
            : "let \(answer) = \(call)"
        return fetch + "\n" + returning(answer, from: spy)
    }

    /// The statements that return `answer`, which `spy` gave, cast back to the generic parameter
    /// the requirement returns. A wrong-typed answer stops the test, naming the spy and both types.
    func returning(_ answer: String, from spy: String) -> String {
        guard let erased = returnedErased else {
            return "return " + answer
        }
        let stopping = { (value: String, type: String) in
            "\(GeneratedName.fatalError)(\"@GenerateSpies: \(spy) answered "
                + "\\(Swift.type(of: \(value))), not \\((\(type)).self)\")"
        }
        if let restored = erased.restoring(answer, stopping: stopping) {
            return "return \(restored)"
        }
        return """
            guard let typed = \(answer) as? \(erased.written) else {
                \(stopping(answer, erased.written))
            }
            return typed
            """
    }

    /// The call that records the input and gives the answer: through `respond(to:)` when the
    /// requirement is async, so the test can hold the call.
    private func call(on spy: String, passing arguments: [Parameter]) -> String {
        arguments.call(on: "self", spy: spy, attempt: throwsError ? "try " : "", isAsync: isAsync)
    }
}
