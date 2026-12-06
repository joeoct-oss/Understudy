//
//  FixtureNameAmbiguous.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Testing

    /// The error ``Fixture/data(named:in:sourceLocation:)`` throws when several `.json` files in
    /// the bundle have the name, in different folders, naming them, so the test names the folder
    /// too, such as `"v2/profile"`, instead of reading whichever the platform lists first.
    ///
    /// Conformances:
    /// - `Error`, so the lookup throws it; it stores only strings and a source location, which
    ///   are all `Sendable`.
    /// - `CustomStringConvertible`, so a test that stops on it says which files match.
    public struct FixtureNameAmbiguous: Error, CustomStringConvertible {
        /// The name that was looked for, without `.json`.
        public let name: String

        /// The files the name matches, as paths inside the bundle's resources, sorted.
        public let matchingFiles: [String]

        /// The line of the test that asked for the file, where the failure is reported.
        public let sourceLocation: SourceLocation

        /// The failure in words, such as "Several fixtures are named "profile": v1/profile.json,
        /// v2/profile.json. Name the folder too, such as "v1/profile"."
        public var description: String {
            "Several fixtures are named \"\(name)\": \(matchingFiles.joined(separator: ", ")). Name the"
                + " folder too, such as \"\(matchingFiles[0].dropLast(".json".count))\"."
        }

        /// Creates the error for `name`, which matches `matchingFiles`, two or more files in
        /// folders, reported at `sourceLocation`. Only ``Fixture`` throws it.
        init(name: String, matchingFiles: [String], sourceLocation: SourceLocation) {
            self.name = name
            self.matchingFiles = matchingFiles
            self.sourceLocation = sourceLocation
        }
    }
#endif
