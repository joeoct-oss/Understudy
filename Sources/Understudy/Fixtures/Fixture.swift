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
            try Data(contentsOf: fileURL(named: name, in: bundle, sourceLocation: sourceLocation))
        }

        /// The URL of the one `.json` file named `name` in `bundle`'s resources, in any folder.
        static func fileURL(named name: String, in bundle: Bundle, sourceLocation: SourceLocation) throws -> URL {
            let resourcesURL = bundle.resourceURL ?? bundle.bundleURL
            let jsonFiles = jsonFilePaths(under: resourcesURL)
            let fileName = "\(name).json"
            // A name that is a whole path, such as "profile" for a file at the top, is that file,
            // even when a folder holds another file of the same name.
            if jsonFiles.contains(fileName) {
                return resourcesURL.appendingPathComponent(fileName)
            }
            let matchingFiles = jsonFiles.filter { path in path.hasSuffix("/\(fileName)") }
            guard let matchingFile = matchingFiles.first else {
                throw FixtureNotFound(
                    name: name,
                    bundleURL: bundle.bundleURL,
                    availableFiles: jsonFiles,
                    sourceLocation: sourceLocation
                )
            }
            guard matchingFiles.count == 1 else {
                throw FixtureNameAmbiguous(name: name, matchingFiles: matchingFiles, sourceLocation: sourceLocation)
            }
            return resourcesURL.appendingPathComponent(matchingFile)
        }

        /// Every `.json` file under `folderURL`, as a path from it such as `Fixtures/profile.json`,
        /// sorted so a message lists them the same way on every platform. A folder whose name ends
        /// in `.json` is left out: it isn't a file to read.
        static func jsonFilePaths(under folderURL: URL) -> [String] {
            let paths = FileManager.default.subpaths(atPath: folderURL.path) ?? []
            return paths.filter { path in path.hasSuffix(".json") && isFile(folderURL.appendingPathComponent(path)) }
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
