//
//  SpyProblem.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

/// Something `understudy-spies` tells the person building, at a line of a source file.
///
/// - `CustomStringConvertible`: printed as `file:line:column: severity: message`, the form SwiftPM
///   and Xcode show at that line.
/// - `Equatable`: tests compare the problems found with the ones expected.
/// - `Sendable`: a result can cross to any task.
public struct SpyProblem: CustomStringConvertible, Equatable, Sendable {
    /// How much the problem matters.
    ///
    /// - `String`: its raw value is the word the build log shows.
    /// - `Sendable`: it is part of a `SpyProblem`.
    public enum Severity: String, Sendable {
        /// The spies can't be written as asked, and the build stops.
        case error
        /// Likely a mistake, such as a misspelled marker; the build goes on.
        case warning
        /// A note on a choice the tool made, such as a spy it left out.
        case remark
    }

    /// How much it matters.
    public let severity: Severity
    /// Where it is.
    public let place: SourcePlace
    /// What is wrong and what to do about it.
    public let message: String

    /// The line the build log shows.
    public var description: String {
        "\(place): \(severity.rawValue): \(message)"
    }

    /// A problem of `severity` at `place`.
    public init(_ severity: Severity, at place: SourcePlace, _ message: String) {
        self.severity = severity
        self.place = place
        self.message = message
    }
}

/// A line and column of a source file, both counted from 1.
///
/// - `Codable`: a module's spy list keeps the place of each marked protocol.
/// - `CustomStringConvertible`: written `file:line:column`.
/// - `Equatable`, `Sendable`: part of `SpyProblem` and `ModuleSpyList`.
public struct SourcePlace: Codable, CustomStringConvertible, Equatable, Sendable {
    /// The file's path, as the tool was given it.
    public let path: String
    /// The line, from 1.
    public let line: Int
    /// The column, from 1.
    public let column: Int

    /// The place as the build log writes it.
    public var description: String {
        "\(path):\(line):\(column)"
    }

    /// The place at `line` and `column` of the file at `path`.
    public init(path: String, line: Int, column: Int) {
        self.path = path
        self.line = line
        self.column = column
    }
}
