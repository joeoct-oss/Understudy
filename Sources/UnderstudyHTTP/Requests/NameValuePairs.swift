//
//  NameValuePairs.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// One name and its value, as a cookie or a form field carries them.
///
/// Conformances:
/// - `Equatable`, so a test compares what a request sent.
/// - `Sendable`: it stores only strings.
public struct NameValuePair: Equatable, Sendable {
    /// The name, as it was sent.
    public let name: String

    /// The value, decoded.
    public let value: String

    /// Creates a pair of `name` and `value`.
    public init(name: String, value: String) {
        self.name = name
        self.value = value
    }
}

extension RecordedRequest {
    /// The cookies in the `Cookie` header, in the order they were sent (RFC 6265); empty when
    /// there are none.
    public var cookies: [NameValuePair] {
        let pairs = header("Cookie")?.split(separator: ";") ?? []
        return pairs.map { pair in
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let value = parts.count > 1 ? String(parts[1]) : ""
            return NameValuePair(name: trimmed(parts[0]), value: trimmed(value))
        }
    }

    /// The fields of an `application/x-www-form-urlencoded` body, in order and decoded, with `+`
    /// read as a space; empty when the body has none.
    public var formBody: [NameValuePair] {
        let fields = (String(bytes: body, encoding: .utf8) ?? "").split(separator: "&")
        return fields.map { field in
            let parts = field.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let value = parts.count > 1 ? parts[1] : ""
            return NameValuePair(name: formDecoded(parts[0]), value: formDecoded(value))
        }
    }

    /// The value of the cookie `name`, or `nil` when the request didn't send it.
    public func cookie(_ name: String) -> String? {
        cookies.first { cookie in cookie.name == name }?.value
    }

    /// The value of the form field `name`, or `nil` when the body doesn't have it.
    public func formValue(_ name: String) -> String? {
        formBody.first { field in field.name == name }?.value
    }

    /// `text` without the spaces around it.
    private func trimmed(_ text: some StringProtocol) -> String {
        text.trimmingCharacters(in: .whitespaces)
    }

    /// `text` decoded as a form field: `+` is a space, and percent escapes are undone. OAuth's
    /// Basic client credentials are encoded this way too (RFC 6749 §2.3.1).
    func formDecoded(_ text: some StringProtocol) -> String {
        let spaced = text.replacingOccurrences(of: "+", with: " ")
        return spaced.removingPercentEncoding ?? spaced
    }
}
