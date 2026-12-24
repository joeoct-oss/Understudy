//
//  JSONReaderContainers.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

extension JSONReader {
    /// What a value starts with: a whole value, such as a string or an empty array, or an array
    /// or object whose contents follow.
    enum Opening {
        /// A whole value.
        case value(RecordedRequest.JSONValue)

        /// An array or object, opened, whose contents follow.
        case container(OpenContainer)
    }

    /// An array or object the reader has opened and not yet closed, with what it holds so far. A
    /// class, so each value read inside it is added in place, however long the array or object.
    final class OpenContainer {
        /// The byte that closes it: `]` for an array, `}` for an object.
        let closer: UInt8

        /// The elements read so far, for an array.
        /// `var` because each element read is added to it.
        var elements: [RecordedRequest.JSONValue]

        /// The fields read so far, for an object; a repeated key keeps its last value.
        /// `var` because each field read is added to it.
        var fields: [String: RecordedRequest.JSONValue]

        /// The key whose value is read next, for an object.
        /// `var` because each key read replaces it.
        var key: String

        /// What it holds, as a value.
        var value: RecordedRequest.JSONValue {
            closer == UInt8(ascii: "}") ? .object(fields) : .array(elements)
        }

        /// An empty container that `closer` closes.
        init(closer: UInt8) {
            elements = []
            fields = [:]
            key = ""
            self.closer = closer
        }

        /// Adds `value` as the next element of an array, or as the value of ``key`` in an object.
        func add(_ value: RecordedRequest.JSONValue) {
            if closer == UInt8(ascii: "}") {
                fields[key] = value
            } else {
                elements.append(value)
            }
        }
    }
}
