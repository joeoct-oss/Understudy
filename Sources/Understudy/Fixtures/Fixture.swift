//
//  Fixture.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

#if canImport(Testing)
    import Foundation
    import Testing

    /// Reads the JSON files a test target ships as resources, such as a response the server
    /// sends, so a test reads the same bytes the server would.
    ///
    /// Add the folder to the test target in `Package.swift`, and pass the test target's own
    /// bundle, `.module`, which only the test target can name:
    ///
    /// ```swift
    /// // Package.swift
    /// .testTarget(
    ///     name: "AppTests",
    ///     dependencies: ["App", "Understudy"],
    ///     resources: [.copy("Fixtures")]
    /// )
    ///
    /// // AppTests
    /// let profileData = try Fixture.data(named: "profile", in: .module)
    /// ```
    ///
    /// A name is a file name without `.json`, found in any folder of the bundle's resources, so
    /// `.copy`, which keeps the folders, and `.process`, which puts every file at the top, both
    /// work on Linux and on Apple platforms. A name that is the file's whole path inside the
    /// resources, such as `"Fixtures/profile"`, is always that file. When two folders hold a file
    /// of the name, give the folder too, such as `"v2/profile"`.
    public enum Fixture {
        /// The bytes of the JSON file `name` in `bundle`, exactly as the file holds them.
        ///
        /// - Parameters:
        ///   - name: The file's name without `.json`, such as `"profile"`, optionally after the
        ///     folders it sits in, such as `"v2/profile"`.
        ///   - bundle: The test target's bundle, `.module`.
        ///   - sourceLocation: Where an error from this call is reported: the caller's line.
        /// - Throws: ``FixtureNotFound`` when no `.json` file has that name, naming the ones the
        ///   bundle holds; ``FixtureNameAmbiguous`` when files in several folders do and none is at
        ///   that whole path, naming them; and the error of `Data(contentsOf:)` when the file can't
        ///   be read.
        public static func data(
            named name: String,
            in bundle: Bundle,
            sourceLocation: SourceLocation = #_sourceLocation
        ) throws -> Data {
            try Data(contentsOf: fileURL(named: name, in: bundle, sourceLocation: sourceLocation).url)
        }

        /// The JSON file `name` in `bundle`, decoded as `type` by `decoder`.
        ///
        /// ```swift
        /// let decoder = JSONDecoder()
        /// decoder.keyDecodingStrategy = .convertFromSnakeCase
        /// let profile = try Fixture.decode(
        ///     User.self, named: "profile", in: .module, decoder: decoder
        /// )
        /// ```
        ///
        /// - Parameters:
        ///   - type: The type to decode, such as `User.self`.
        ///   - name: The file's name without `.json`, found as ``data(named:in:sourceLocation:)``
        ///     finds it.
        ///   - bundle: The test target's bundle, `.module`.
        ///   - decoder: The decoder to use, set up as the app's own is, such as with its date and
        ///     key strategies.
        ///   - sourceLocation: Where an error from this call is reported: the caller's line.
        /// - Throws: What ``data(named:in:sourceLocation:)`` throws, and
        ///   ``FixtureDecodingFailed`` when the file doesn't decode as `type`, naming the file and
        ///   the key where decoding stopped, such as `user.address.city`.
        public static func decode<Value: Decodable>(
            _ type: Value.Type,
            named name: String,
            in bundle: Bundle,
            decoder: JSONDecoder = JSONDecoder(),
            sourceLocation: SourceLocation = #_sourceLocation
        ) throws -> Value {
            let file = try fileURL(named: name, in: bundle, sourceLocation: sourceLocation)
            let fileData = try Data(contentsOf: file.url)
            do {
                return try decoder.decode(type, from: fileData)
            } catch {
                throw FixtureDecodingFailed(
                    file: file.path,
                    typeName: "\(type)",
                    underlyingError: error,
                    sourceLocation: sourceLocation
                )
            }
        }

        /// The one `.json` file named `name` in `bundle`'s resources, in any folder: its URL, and
        /// its path inside the resources, such as `Fixtures/profile.json`.
        static func fileURL(
            named name: String,
            in bundle: Bundle,
            sourceLocation: SourceLocation
        ) throws -> (url: URL, path: String) {
            let resourcesURL = bundle.resourceURL ?? bundle.bundleURL
            let paths = itemPaths(under: resourcesURL)
            let fileName = "\(name).json"
            let folderedName = "/\(fileName)"
            // Asking the disk whether each path is a file takes most of a lookup, so only the paths
            // that match the name are asked about, not the hundreds a large bundle holds.
            let matchingFiles = jsonFilePaths(
                in: paths.filter { path in path == fileName || path.hasSuffix(folderedName) },
                under: resourcesURL
            )
            // A name that is a whole path, such as "profile" for a file at the top, is that file,
            // even when a folder holds another file of the same name.
            if matchingFiles.contains(fileName) {
                return (resourcesURL.appendingPathComponent(fileName), fileName)
            }
            guard let matchingFile = matchingFiles.first else {
                throw FixtureNotFound(
                    name: name,
                    bundleURL: bundle.bundleURL,
                    availableFiles: jsonFilePaths(in: paths, under: resourcesURL),
                    sourceLocation: sourceLocation
                )
            }
            guard matchingFiles.count == 1 else {
                throw FixtureNameAmbiguous(name: name, matchingFiles: matchingFiles, sourceLocation: sourceLocation)
            }
            return (resourcesURL.appendingPathComponent(matchingFile), matchingFile)
        }

        /// Every item under `folderURL`, folders included, as a path from it such as
        /// `Fixtures/profile.json`.
        private static func itemPaths(under folderURL: URL) -> [String] {
            FileManager.default.subpaths(atPath: folderURL.path) ?? []
        }

        /// The `.json` files among `paths`, each a path from `folderURL`, sorted so a message lists
        /// them the same way on every platform. A folder whose name ends in `.json` is left out: it
        /// isn't a file to read.
        private static func jsonFilePaths(in paths: [String], under folderURL: URL) -> [String] {
            paths.filter { path in path.hasSuffix(".json") && isFile(folderURL.appendingPathComponent(path)) }
                .sorted()
        }

        /// Whether `itemURL` is a file rather than a folder.
        static func isFile(_ itemURL: URL) -> Bool {
            // `var` because `fileExists(atPath:isDirectory:)` writes the answer into it.
            var isFolder: ObjCBool = false
            return FileManager.default.fileExists(atPath: itemURL.path, isDirectory: &isFolder) && !isFolder.boolValue
        }
    }
#endif
