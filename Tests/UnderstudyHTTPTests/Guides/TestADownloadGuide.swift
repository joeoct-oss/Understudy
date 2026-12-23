//
//  TestADownloadGuide.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// The guide's downloader: it saves each quarter's report in a folder.
private struct ReportDownloader {
    let session: URLSession
    let folder: URL

    func download(quarter: Int) async throws -> URL {
        let name = "q\(quarter).pdf"
        guard
            let address = URL(
                string: "https://api.example.com/reports/\(name)"
            )
        else {
            throw URLError(.badURL)
        }
        let (temporaryFile, _) = try await session.download(
            from: address
        )
        let savedFile = folder.appendingPathComponent(name)
        try FileManager.default.moveItem(
            at: temporaryFile,
            to: savedFile
        )
        return savedFile
    }
}

/// The example of the "Test a download" guide, as the guide shows it.
@Suite("Guide: test a download")
struct TestADownloadGuide {
    @Test("Saves the downloaded report")
    func savesTheDownloadedReport() async throws {
        let temporaryFolder = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: temporaryFolder, withIntermediateDirectories: true)
        defer {
            try? FileManager.default.removeItem(at: temporaryFolder)
        }

        let server = StubServer()
        let reportBytes = Data("quarterly report".utf8)
        server.route(.get, "/reports/q3.pdf")
            .willReturn(.data(reportBytes))
        let downloader = ReportDownloader(
            session: server.session(),
            folder: temporaryFolder
        )

        let savedFile = try await downloader.download(quarter: 3)

        #expect(try Data(contentsOf: savedFile) == reportBytes)
    }
}
