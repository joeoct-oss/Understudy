//
//  HTTPMethod.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// The method of a request, such as `GET`, which a route matches with its path.
///
/// ```swift
/// let profileRoute = server.route(.get, "/me")
/// let purgeRoute = server.route(HTTPMethod(rawValue: "PURGE"), "/cache")
/// ```
///
/// Conformances:
/// - `RawRepresentable`, so a method is made from, and read as, the name it is sent with.
/// - `Hashable`, so a server keeps its routes by method and path.
/// - `Sendable`, so a recorded request that holds it can cross tasks: it stores only a string.
/// - `CustomStringConvertible`, so a report names the method as it is sent, such as `GET`.
public struct HTTPMethod: RawRepresentable, Hashable, Sendable, CustomStringConvertible {
    /// `GET`.
    public static let get = Self(rawValue: "GET")
    /// `POST`.
    public static let post = Self(rawValue: "POST")
    /// `PUT`.
    public static let put = Self(rawValue: "PUT")
    /// `PATCH`.
    public static let patch = Self(rawValue: "PATCH")
    /// `DELETE`.
    public static let delete = Self(rawValue: "DELETE")
    /// `HEAD`.
    public static let head = Self(rawValue: "HEAD")
    /// `OPTIONS`.
    public static let options = Self(rawValue: "OPTIONS")

    /// The method's name in capitals, as it is sent.
    public let rawValue: String

    /// The method's name, as it is sent: `rawValue`.
    public var description: String {
        rawValue
    }

    /// Creates a method from its name, in any case: `get` and `GET` are the same method.
    public init(rawValue: String) {
        self.rawValue = rawValue.uppercased()
    }
}
