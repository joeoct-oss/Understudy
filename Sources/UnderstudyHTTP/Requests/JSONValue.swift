//
//  JSONValue.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

extension RecordedRequest {
    /// One value of a JSON body, as ``RecordedRequest/jsonField(_:)`` reads it, so a `when:`
    /// condition compares a field with a literal instead of declaring a `Decodable` type for it.
    ///
    /// ```swift
    /// loginRoute.willReturn(.status(401), when: { request in
    ///     request.jsonField("user.name") == "mallory"
    /// })
    /// ```
    ///
    /// A number keeps the text it had in the body, so an id above 2^53 keeps every digit that a
    /// `Double` would round away, and two numbers compare by value: `1.0`, `1` and `1e0` are equal,
    /// unless an exponent is too large for an `Int`, as ``==(_:_:)`` says.
    /// A JSON `null` is ``null``, which `nil` is not: a field that is missing reads as `nil`.
    /// Strings and object keys compare as Swift strings do, so two spellings of one character,
    /// such as `é` and `e` followed by a combining accent, are equal.
    ///
    /// Conformances:
    /// - `Equatable`, so a condition compares a field with what the test expects.
    /// - `Sendable`: it stores only strings, booleans and other values of its own.
    /// - Expressible by string, integer, float, boolean, array and dictionary literals, so a test
    ///   writes the value it expects as plain Swift.
    public enum JSONValue: Equatable, Sendable {
        /// A JSON string.
        case string(String)

        /// A JSON number, with the text it had in the body, such as `"9007199254740993"`.
        case number(String)

        /// A JSON `true` or `false`.
        case bool(Bool)

        /// A JSON `null`.
        case null

        /// A JSON array, in order.
        case array([JSONValue])

        /// A JSON object, by key. When a body repeats a key, the last value counts.
        case object([String: JSONValue])

        /// Whether `left` and `right` are the same JSON value. Numbers compare by value, so `10`
        /// equals `1e1` and `10.0`. A number compares by its text instead when its text isn't JSON,
        /// when its written exponent doesn't fit an `Int`, such as `1e99999999999999999999` or
        /// `0.1e9223372036854775808`, even where the value's power of ten would, or when the power
        /// of ten doesn't fit an `Int` once its digits are counted in, such as
        /// `10e9223372036854775807`.
        public static func == (left: JSONValue, right: JSONValue) -> Bool {
            switch (left, right) {
            case (.string(let leftText), .string(let rightText)):
                return leftText == rightText
            case (.number(let leftText), .number(let rightText)):
                return DecimalText.sameNumber(leftText, rightText)
            case (.bool(let leftFlag), .bool(let rightFlag)):
                return leftFlag == rightFlag
            case (.null, .null):
                return true
            case (.array(let leftElements), .array(let rightElements)):
                return leftElements == rightElements
            case (.object(let leftFields), .object(let rightFields)):
                return leftFields == rightFields
            case (.string, _), (.number, _), (.bool, _), (.null, _), (.array, _), (.object, _):
                return false
            }
        }

        /// The keys of a dot path, one per level, such as `["items", "0", "id"]` for
        /// `"items.0.id"`.
        static func keys(of path: String) -> [String] {
            let keys = path.unicodeScalars.split(separator: ".", omittingEmptySubsequences: false)
            return keys.map { key in String(String.UnicodeScalarView(key)) }
        }

        /// The value at `keys`, one per level, under `root`; `nil` when `root` is `nil` or nothing
        /// is there.
        static func value(atKeys keys: [String], in root: JSONValue?) -> JSONValue? {
            keys.reduce(root) { value, key in value?.child(key) }
        }

        /// The element of `elements` at the index `key` writes in decimal digits only, or `nil`
        /// when `key` isn't such an index or is past the end.
        private static func element(_ key: String, of elements: [JSONValue]) -> JSONValue? {
            let index = key.allSatisfy(\.isWholeNumber) ? Int(key) : nil
            return index.flatMap { position in elements.indices.contains(position) ? elements[position] : nil }
        }

        /// The value one level down: the field `key` of an object, or the element at index `key`
        /// of an array, where `key` is written in decimal digits only; `nil` otherwise.
        func child(_ key: String) -> JSONValue? {
            switch self {
            case .object(let fields):
                return fields[key]
            case .array(let elements):
                return Self.element(key, of: elements)
            case .string, .number, .bool, .null:
                return nil
            }
        }
    }

    /// The value at `path` in the body read as JSON, with one key per level joined by dots and an
    /// array's elements read by index, such as `"items.0.id"`; `nil` when the body isn't JSON or
    /// nothing is at that path.
    ///
    /// ```swift
    /// #expect(request.jsonField("user.name") == "ada")
    /// ```
    ///
    /// A key that holds a dot is read with ``jsonField(_:_:)``, one key per argument.
    public func jsonField(_ path: String) -> JSONValue? {
        JSONValue.value(atKeys: JSONValue.keys(of: path), in: JSONReader.value(of: body))
    }

    /// The value one key per level down in the body read as JSON, for a key that holds a dot,
    /// such as `jsonField("headers", "x.trace")`; an array's elements are read by index, such
    /// as `"0"`; `nil` when the body isn't JSON or nothing is at those keys.
    ///
    /// Swift calls ``jsonField(_:)`` for a single key, which reads its dots as levels, so a key
    /// with a dot at the top of the body is read with ``decodedBody(as:using:)`` instead.
    public func jsonField(_ firstKey: String, _ moreKeys: String...) -> JSONValue? {
        let keys = [firstKey] + moreKeys
        return JSONValue.value(atKeys: keys, in: JSONReader.value(of: body))
    }
}

extension RecordedRequest.JSONValue: ExpressibleByStringLiteral {
    /// A JSON string with `value`'s text.
    public init(stringLiteral value: String) {
        self = .string(value)
    }
}

extension RecordedRequest.JSONValue: ExpressibleByIntegerLiteral {
    /// A JSON number with `value`'s digits. The literal is an `Int64` on every platform, so a
    /// 64-bit id such as `9007199254740993` is written the same way on watchOS, where `Int` has
    /// 32 bits.
    public init(integerLiteral value: Int64) {
        self = .number(String(value))
    }
}

extension RecordedRequest.JSONValue: ExpressibleByFloatLiteral {
    /// A JSON number with `value`'s shortest text, such as `0.5`.
    public init(floatLiteral value: Double) {
        self = .number(String(value))
    }
}

extension RecordedRequest.JSONValue: ExpressibleByBooleanLiteral {
    /// A JSON `true` or `false`.
    public init(booleanLiteral value: Bool) {
        self = .bool(value)
    }
}

extension RecordedRequest.JSONValue: ExpressibleByArrayLiteral {
    /// A JSON array of `elements`, in order.
    public init(arrayLiteral elements: RecordedRequest.JSONValue...) {
        self = .array(elements)
    }
}

extension RecordedRequest.JSONValue: ExpressibleByDictionaryLiteral {
    /// A JSON object of `fields`; when a key repeats, the last value counts, as in a body.
    public init(dictionaryLiteral fields: (String, RecordedRequest.JSONValue)...) {
        self = .object(Dictionary(fields) { _, later in later })
    }
}
