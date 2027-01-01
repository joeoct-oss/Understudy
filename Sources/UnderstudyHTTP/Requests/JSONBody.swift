//
//  JSONBody.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

/// A recorded request's body read as JSON the first time a condition asks for it, then kept. A
/// route asks each of its conditions about the same request, and reading a large body again for
/// each one is most of what the request costs.
///
/// Every copy of a request shares one, which is safe because the body never changes.
///
/// Conformances:
/// - `Sendable`, because ``RecordedRequest`` is and stores one. `@unchecked`, because the compiler
///   can't see that `lock` guards `reading`.
final class JSONBody: @unchecked Sendable {
    /// Whether the body was read yet, and what it held.
    private enum Reading {
        /// No condition asked for the body's JSON yet.
        case unread

        /// The body's value, or `nil` when it isn't JSON.
        case read(RecordedRequest.JSONValue?)
    }

    /// The body's bytes.
    private let body: Data

    /// Guards `reading`, and is held while the body is read, so two tasks never read it twice.
    private let lock: NSLock

    /// What reading the body gave so far. `var` because ``value`` keeps what it read.
    private var reading: Reading

    /// The body's value, or `nil` when it isn't JSON.
    var value: RecordedRequest.JSONValue? {
        lock.lock()
        defer {
            lock.unlock()
        }
        if case .read(let value) = reading {
            return value
        }
        let value = JSONReader.value(of: body)
        reading = .read(value)
        return value
    }

    /// The JSON of `body`, not read yet.
    init(_ body: Data) {
        self.body = body
        lock = NSLock()
        reading = .unread
    }
}
