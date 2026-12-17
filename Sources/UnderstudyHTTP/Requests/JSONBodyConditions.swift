//
//  JSONBodyConditions.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing

extension RecordedRequest {
    /// Whether the body is JSON and every path in `fields` holds its value, such as
    /// `["user.name": "ada", "remember": true]`; fields the body has beyond these don't matter.
    ///
    /// ```swift
    /// loginRoute.willReturn(try .json(["token": "good"]), when: { request in
    ///     request.hasJSONBody(containing: ["username": "ada"])
    /// })
    /// ```
    ///
    /// Each path reads as in ``jsonField(_:)``, so a key that holds a dot is checked with
    /// ``jsonField(_:_:)`` instead. A value is compared whole: an object listed as a value must
    /// equal the body's object, so a single field deeper down is listed by its own path. An empty
    /// `fields` is true for any JSON body and false for one that isn't JSON.
    public func hasJSONBody(containing fields: [String: JSONValue]) -> Bool {
        let root = JSONReader.value(of: body)
        return root != nil
            && fields.allSatisfy { path, expected in
                JSONValue.value(atKeys: JSONValue.keys(of: path), in: root) == expected
            }
    }

    /// Whether the body is the JSON `encoder` gives for `expected`, whatever the order of its keys
    /// and its spacing, with numbers compared by value.
    ///
    /// A `when:` condition can't throw, so a route that picks its answer by the whole body does it
    /// in `willAnswer`, where a value that doesn't encode fails the request and the test at this
    /// call's line:
    ///
    /// ```swift
    /// loginRoute.willAnswer { request in
    ///     try request.hasJSONBody(equalTo: Login(username: "ada", password: "secret"))
    ///         ? .json(["token": "good"]) : .status(401)
    /// }
    /// ```
    ///
    /// - Throws: ``StubEncodingFailed``, with the encoder's error and `sourceLocation`, when
    ///   `expected` doesn't encode, such as a `Double.nan` with the default encoder.
    public func hasJSONBody(
        equalTo expected: some Encodable,
        using encoder: JSONEncoder = JSONEncoder(),
        sourceLocation: SourceLocation = #_sourceLocation
    ) throws -> Bool {
        let encoded: Data
        do {
            encoded = try encoder.encode(expected)
        } catch {
            throw StubEncodingFailed(error, sourceLocation: sourceLocation)
        }
        let expectedValue = JSONReader.value(of: encoded)
        return expectedValue != nil && JSONReader.value(of: body) == expectedValue
    }
}
