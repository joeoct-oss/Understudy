//
//  FixtureDataTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy

/// A test reads a JSON file its target ships as a resource by name, in one line, and a name that
/// finds no file, or several, says what the bundle holds.
///
/// The files are in `JSONFixtures`, which the test target copies with its folders. These tests
/// read `profile.json`, `Orders/order.json`, `Archive/v1/receipt.json` and
/// `Archive/v2/receipt.json`; the decode tests read the rest.
@Suite("Fixture files are read from the test bundle")
struct FixtureDataTests {
    /// Every `.json` file the test bundle holds, as the lookup lists them.
    static let bundledFiles = [
        "JSONFixtures/Archive/v1/receipt.json",
        "JSONFixtures/Archive/v2/receipt.json",
        "JSONFixtures/Broken/not-json.json",
        "JSONFixtures/Broken/order-with-text-quantity.json",
        "JSONFixtures/Broken/user-with-null-city.json",
        "JSONFixtures/Broken/user-without-city.json",
        "JSONFixtures/Orders/order.json",
        "JSONFixtures/Subscribers/subscriber.json",
        "JSONFixtures/profile.json",
    ]

    @Test("A fixture's bytes are the file's, exactly")
    func fixtureDataReadsTheFile() throws {
        let profileData = try Fixture.data(named: "profile", in: .module)

        #expect(profileData == Data("{\"name\": \"Ana\", \"city\": \"Cairo\"}\n".utf8))
    }

    @Test("A fixture in a subfolder of the resources is found by its name alone")
    func fixtureInASubfolderIsFound() throws {
        let orderData = try Fixture.data(named: "order", in: .module)

        #expect(orderData == Data("{\"number\": 7, \"total\": 12.5}\n".utf8))
    }

    @Test("A name with its folder picks that folder's file when two folders hold one")
    func nameWithItsFolderPicksThatFile() throws {
        let receiptData = try Fixture.data(named: "v2/receipt", in: .module)

        #expect(receiptData == Data("{\"version\": 2}\n".utf8))
    }

    @Test("A name that is the file's whole path inside the resources is that file")
    func wholePathNameIsThatFile() throws {
        let receiptData = try Fixture.data(named: "JSONFixtures/Archive/v1/receipt", in: .module)

        #expect(receiptData == Data("{\"version\": 1}\n".utf8))
    }

    @Test("A name that is a top file's whole path is that file, though a folder holds one of the name too")
    func topFileWinsOverANestedOne() throws {
        let files = ["profile.json": "top", "Drafts/profile.json": "nested"]
        let folder = try temporaryFolder(holding: files)
        defer {
            try? FileManager.default.removeItem(at: folder)
        }
        let bundle = try #require(Bundle(url: folder))

        let profileData = try Fixture.data(named: "profile", in: bundle)

        #expect(profileData == Data("top".utf8))
    }

    @Test("A folder whose name ends in .json is no fixture")
    func folderNamedLikeJSONIsNoFixture() throws {
        let files = ["Exports.json/notes.txt": "not JSON", "profile.json": "{}"]
        let folder = try temporaryFolder(holding: files)
        defer {
            try? FileManager.default.removeItem(at: folder)
        }
        let bundle = try #require(Bundle(url: folder))

        let failure = #expect(throws: FixtureNotFound.self) {
            try Fixture.data(named: "Exports", in: bundle)
        }

        let fixtureFiles = ["profile.json"]
        #expect(failure?.availableFiles == fixtureFiles)
    }

    @Test("A wrong name throws FixtureNotFound with the name, the files the bundle has and the line")
    func missingFixtureThrowsWithTheFilesItHas() {
        let lookupSite = #_sourceLocation

        let failure = #expect(throws: FixtureNotFound.self) {
            try Fixture.data(named: "profil", in: .module, sourceLocation: lookupSite)
        }

        #expect(failure?.name == "profil")
        #expect(failure?.availableFiles == Self.bundledFiles)
        #expect(failure?.sourceLocation == lookupSite)
        let bundleName = Bundle.module.bundleURL.lastPathComponent
        let listedFiles = Self.bundledFiles.joined(separator: ", ")
        let expected = "No fixture named \"profil\" in \(bundleName). Its .json files: \(listedFiles)."
        #expect(failure?.description == expected)
    }

    @Test("A bundle with no JSON files throws FixtureNotFound that names the resources line")
    func bundleWithNoFilesNamesTheResourcesLine() throws {
        let noContents: [String: String] = [:]
        let emptyFolder = try temporaryFolder(holding: noContents)
        defer {
            try? FileManager.default.removeItem(at: emptyFolder)
        }
        let emptyBundle = try #require(Bundle(url: emptyFolder))

        let failure = #expect(throws: FixtureNotFound.self) {
            try Fixture.data(named: "profile", in: emptyBundle)
        }

        let noFiles: [String] = []
        #expect(failure?.availableFiles == noFiles)
        let expected =
            "No fixture named \"profile\" in \(emptyFolder.lastPathComponent). It holds no .json files: add"
            + " their folder to the test target's resources in Package.swift, such as resources: [.copy(\"Fixtures\")]."
        #expect(failure?.description == expected)
    }

    @Test("A FixtureNotFound made by hand says what a failed lookup says")
    func fixtureNotFoundMadeByHand() throws {
        let failure = try #require(throws: FixtureNotFound.self) {
            try Fixture.data(named: "profil", in: .module)
        }

        let made = FixtureNotFound(
            name: "profil",
            bundleURL: Bundle.module.bundleURL,
            availableFiles: Self.bundledFiles,
            sourceLocation: failure.sourceLocation
        )

        #expect(made.description == failure.description)
        #expect(made.bundleURL == failure.bundleURL)
        #expect(made.sourceLocation == failure.sourceLocation)
    }

    @Test("A name two folders hold throws FixtureNameAmbiguous with both files and the line")
    func ambiguousNameThrowsWithTheMatches() {
        let lookupSite = #_sourceLocation

        let failure = #expect(throws: FixtureNameAmbiguous.self) {
            try Fixture.data(named: "receipt", in: .module, sourceLocation: lookupSite)
        }

        let matches = ["JSONFixtures/Archive/v1/receipt.json", "JSONFixtures/Archive/v2/receipt.json"]
        #expect(failure?.name == "receipt")
        #expect(failure?.matchingFiles == matches)
        #expect(failure?.sourceLocation == lookupSite)
        let expected =
            "Several fixtures are named \"receipt\": \(matches.joined(separator: ", ")). Name the folder too,"
            + " such as \"JSONFixtures/Archive/v1/receipt\"."
        #expect(failure?.description == expected)
    }

    @Test("A test can make the error of an ambiguous name, with no file named too")
    func ambiguousNameErrorCanBeMade() {
        let lineAbove = #line
        let made = FixtureNameAmbiguous(name: "receipt", matchingFiles: ["v1/receipt.json", "v2/receipt.json"])
        let bare = FixtureNameAmbiguous(name: "receipt", matchingFiles: [])

        #expect(
            made.description == "Several fixtures are named \"receipt\": v1/receipt.json, v2/receipt.json."
                + " Name the folder too, such as \"v1/receipt\"."
        )
        #expect(made.sourceLocation.line == lineAbove + 1)
        #expect(bare.description == "Several fixtures are named \"receipt\". Name the folder too.")
    }

    /// A new folder in the temporary directory holding `files`, each a path inside it and the
    /// text it holds, to stand in for a test bundle laid out as a test needs.
    func temporaryFolder(holding files: [String: String]) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        for (path, contents) in files {
            let fileURL = folder.appendingPathComponent(path)
            try FileManager.default.createDirectory(
                at: fileURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try Data(contents.utf8).write(to: fileURL)
        }
        return folder
    }
}
