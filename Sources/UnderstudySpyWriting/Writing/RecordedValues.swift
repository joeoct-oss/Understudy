//
//  RecordedValues.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The code that reads a parameter's value, for the spy to record and for a class's forwarder.
extension FunctionRequirement.Parameter {
    /// Whether a class's forwarder takes it as written, generic parameters included, and its
    /// body turns it into what the spy records: an `inout` one, which it writes back, and one
    /// with a closure in it, whose stop message names the spy.
    var isForwardedAsWritten: Bool {
        inoutArgument != nil || erased?.holdsClosure == true
    }

    /// The value a `@Spied` body passes to the forwarder.
    var forwardedValue: String {
        guard isForwardedAsWritten else {
            // It holds no closure a test could call, so there is nothing to stop.
            return erased?.recording(value, isCall: autoclosure != nil) { _, _ in "" } ?? value
        }
        return inoutArgument == nil ? value : "&" + reference
    }

    /// The parameter's own value, or what its autoclosure gives, such as `try message()`.
    private var value: String {
        autoclosure.map { closure in "\(closure.effects)\(reference)()" } ?? reference
    }

    /// The value the body records on `spy`, as the type the spy records.
    func recordedValue(on spy: String) -> String {
        let plainName = FunctionRequirement.unescaped(name)
        let recorded = erased?.recording(value, isCall: autoclosure != nil) { value, type in
            "\(GeneratedName.fatalError)(\"@GenerateSpies: '\(plainName)' from \(spy) was called with "
                + "\\(Swift.type(of: \(value))), not \\((\(type)).self)\")"
        }
        return recorded ?? value
    }
}
