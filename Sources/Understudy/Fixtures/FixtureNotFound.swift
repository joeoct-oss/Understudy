//
//  FixtureNotFound.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Foundation
    import Testing

    /// The error ``Fixture/data(named:in:sourceLocation:)`` throws when the bundle holds no
    /// `.json` file of that name, naming the files it does hold, so a typo or a missing
    /// `resources:` line is plain from the message.
    ///
    /// Conformances:
    /// - `Error`, so the lookup throws it; it stores only strings, a URL and a source location,
    ///   which are all `Sendable`.
    /// - `CustomStringConvertible`, so a test that stops on it says what it looked for and what
    ///   is there.
    public struct FixtureNotFound: Error, CustomStringConvertible {
        /// The name that was looked for, without `.json`.
        public let name: String

        /// The bundle that was searched.
        public let bundleURL: URL

        /// Every `.json` file the bundle holds, as a path inside its resources, such as
        /// `Fixtures/profile.json`, sorted.
        public let availableFiles: [String]

        /// The line of the test that asked for the file, where the failure is reported.
        public let sourceLocation: SourceLocation

        /// The failure in words, such as "No fixture named "profil" in AppTests.bundle. Its .json
        /// files: Fixtures/profile.json."
        public var description: String {
            let searched = "No fixture named \"\(name)\" in \(bundleURL.lastPathComponent)."
            guard !availableFiles.isEmpty else {
                return "\(searched) It holds no .json files: add their folder to the test target's"
                    + " resources in Package.swift, such as resources: [.copy(\"Fixtures\")]."
            }
            return "\(searched) Its .json files: \(availableFiles.joined(separator: ", "))."
        }

        /// Creates the error for `name`, looked for in the bundle at `bundleURL`, which holds
        /// `availableFiles`, reported at `sourceLocation`.
        public init(
            name: String,
            bundleURL: URL,
            availableFiles: [String],
            sourceLocation: SourceLocation = #_sourceLocation
        ) {
            self.name = name
            self.bundleURL = bundleURL
            self.availableFiles = availableFiles
            self.sourceLocation = sourceLocation
        }
    }
#endif
