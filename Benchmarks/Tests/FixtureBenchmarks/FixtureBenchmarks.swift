//
//  FixtureBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BenchmarkTable
import Foundation
import Testing
import Understudy

/// What loading a JSON fixture costs from a bundle that holds only it, and from one that holds 500
/// files, since a load looks through the bundle for the name.
@Suite("Fixtures", .serialized)
struct FixtureBenchmarks {
    /// The loads each run makes.
    private static let loads = 10

    /// A new folder, usable as a bundle, with `files` JSON files of 10 KB in 10 folders.
    private static func makeBundle(files: Int) throws -> URL {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("fixtures-\(UUID().uuidString)")
        let entries = (0..<100).map { number in
            Entry(title: "Entry number \(number)", note: "A note that brings each entry near 100 bytes", count: number)
        }
        let contents = try JSONEncoder().encode(entries)
        for file in 0..<files {
            let subfolder = folder.appendingPathComponent("group-\(file % 10)")
            try FileManager.default.createDirectory(at: subfolder, withIntermediateDirectories: true)
            try contents.write(to: subfolder.appendingPathComponent("fixture-\(file).json"))
        }
        return folder
    }

    /// Times decoding a fixture of 10 KB, the same file each time.
    @Test("Decoding a 10 KB fixture", arguments: [1, 500])
    func decodingAFixture(_ files: Int) async throws {
        let folder = try Self.makeBundle(files: files)
        defer {
            try? FileManager.default.removeItem(at: folder)
        }
        let bundle = try #require(Bundle(url: folder))
        let name = "Decoding a 10 KB fixture from a bundle of \(files)"
        try await Measure.time("Fixtures", name, count: Self.loads, unit: "µs") {
            for _ in 0..<Self.loads {
                _ = try Fixture.decode([Entry].self, named: "fixture-0", in: bundle)
            }
        }
    }

    /// Times the first load from a bundle of 500, a bundle made anew for each run.
    @Test("The first load from a bundle of 500")
    func firstLoad() async throws {
        // `var` because each run takes a bundle nothing was loaded from.
        var bundles = try (0..<Measure.passes).map { _ in
            try Self.makeBundle(files: 500)
        }
        let folders = bundles
        defer {
            for folder in folders {
                try? FileManager.default.removeItem(at: folder)
            }
        }
        try await Measure.time("Fixtures", "The first load from a bundle of 500", count: 1, unit: "µs") {
            let last = bundles.popLast()
            let folder = try #require(last)
            let bundle = try #require(Bundle(url: folder))
            _ = try Fixture.decode([Entry].self, named: "fixture-0", in: bundle)
        }
    }
}

/// One entry of the fixture, about 100 bytes of JSON.
private struct Entry: Codable {
    let title: String
    let note: String
    let count: Int
}
