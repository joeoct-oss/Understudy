//
//  FixtureDecodingFailed.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Foundation
    import Testing

    /// The error ``Fixture/decode(_:named:in:decoder:sourceLocation:)`` throws when a fixture
    /// file doesn't decode, naming the file and the key where decoding stopped, in
    /// `user.address.city` form, so the field to fix is plain without a debugger.
    ///
    /// Conformances:
    /// - `Error`, so the decode throws it; it stores only strings, the decoder's error and a
    ///   source location, which are all `Sendable`.
    /// - `CustomStringConvertible`, so a test that stops on it says which file, which key and why.
    public struct FixtureDecodingFailed: Error, CustomStringConvertible {
        /// The file, as a path inside the bundle's resources, such as `Fixtures/profile.json`.
        public let file: String

        /// The type the file was decoded as, such as `User`.
        public let typeName: String

        /// The key where decoding stopped, such as `user.address.city` or `items[2].name`; empty
        /// when the file itself isn't the JSON the type needs, such as a file that isn't JSON.
        public let keyPath: String

        /// The error the decoder threw.
        public let underlyingError: any Error

        /// The line of the test that asked for the value, where the failure is reported.
        public let sourceLocation: SourceLocation

        /// The failure in words, such as "Fixtures/profile.json didn't decode as User at
        /// user.address.city: …".
        public var description: String {
            let place = keyPath.isEmpty ? "" : " at \(keyPath)"
            return "\(file) didn't decode as \(typeName)\(place): \(reason)"
        }

        /// What the decoder said went wrong, without the coding path the key path already gives.
        var reason: String {
            Self.failurePlace(of: underlyingError).reason
        }

        /// Creates the error for `file`, which didn't decode as the type named `typeName`
        /// because of `underlyingError`, reported at `sourceLocation`. The key path is read from
        /// `underlyingError` when it is a `DecodingError`.
        public init(
            file: String,
            typeName: String,
            underlyingError: any Error,
            sourceLocation: SourceLocation = #_sourceLocation
        ) {
            self.file = file
            self.typeName = typeName
            self.keyPath = Self.keyPath(of: underlyingError)
            self.underlyingError = underlyingError
            self.sourceLocation = sourceLocation
        }

        /// The coding path of `error` in `user.address.city` form, with an array's place as
        /// `[2]`, and the missing key at its end for a key that wasn't found.
        static func keyPath(of error: any Error) -> String {
            failurePlace(of: error).codingPath.reduce(into: "") { path, codingKey in
                if let place = codingKey.intValue {
                    path += "[\(place)]"
                } else {
                    path += path.isEmpty ? codingKey.stringValue : ".\(codingKey.stringValue)"
                }
            }
        }

        /// Where decoding stopped and why, read from `error` when it is a `DecodingError`; for any
        /// other error, no place and the error itself.
        static func failurePlace(of error: any Error) -> (codingPath: [any CodingKey], reason: String) {
            if case .keyNotFound(let missingKey, let context)? = error as? DecodingError {
                return (context.codingPath + [missingKey], "no value for the key \"\(missingKey.stringValue)\"")
            }
            if let context = context(of: error) {
                return (context.codingPath, context.debugDescription)
            }
            return ([], "\(error)")
        }

        /// The context of a `DecodingError` that carries one beside a type, or `nil`. Written
        /// with `if case` rather than a `switch`, which would need an `@unknown default` that no
        /// test can reach.
        static func context(of error: any Error) -> DecodingError.Context? {
            if case .typeMismatch(_, let context)? = error as? DecodingError {
                return context
            }
            if case .valueNotFound(_, let context)? = error as? DecodingError {
                return context
            }
            if case .dataCorrupted(let context)? = error as? DecodingError {
                return context
            }
            return nil
        }
    }
#endif
