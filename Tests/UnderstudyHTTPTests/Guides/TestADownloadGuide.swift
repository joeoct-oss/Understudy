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

/// The guide's progress delegate: it gives how much of the file has arrived.
///
/// Conformances:
/// - `URLSessionDownloadDelegate`, so the session tells it each step.
private final class DownloadProgress: NSObject,
    URLSessionDownloadDelegate
{
    let fractions: AsyncStream<Double>
    private let newFraction: AsyncStream<Double>.Continuation

    override init() {
        (fractions, newFraction) = AsyncStream.makeStream()
        super.init()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let written = Double(totalBytesWritten)
        let total = Double(totalBytesExpectedToWrite)
        newFraction.yield(written / total)
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        newFraction.finish()
    }
}

/// The examples of the "Test a download" guide, as the guide shows them.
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

    @Test("Shows the download advance to its total")
    func showsTheProgress() async throws {
        let server = StubServer()
        let reportAddress = try #require(URL(string: "https://api.example.com/reports/q3.pdf"))

        let reportParts = [
            Data("quarterly ".utf8),
            Data("report".utf8),
        ]
        server.route(.get, "/reports/q3.pdf")
            .willReturn(.parts(reportParts))
        let progress = DownloadProgress()
        let session = URLSession(
            configuration: server.configuration(),
            delegate: progress,
            delegateQueue: nil
        )
        defer {
            session.invalidateAndCancel()
        }
        session.downloadTask(with: reportAddress).resume()

        // `var` because each step adds to it.
        var shownFractions: [Double] = []
        for await fraction in progress.fractions {
            shownFractions.append(fraction)
        }

        #expect(shownFractions == shownFractions.sorted())
        #expect(shownFractions.last == 1)
    }
}
