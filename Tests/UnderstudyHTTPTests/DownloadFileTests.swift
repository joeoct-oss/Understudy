//
//  DownloadFileTests.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import Testing
import Understudy
import UnderstudyHTTP

// On Linux the stub writes a download's file itself, in the temporary folder. Exit tests need
// the Swift 6 language mode.
#if canImport(FoundationNetworking) && swift(>=6)
    import FoundationNetworking

    /// The file the stub writes for a download on Linux goes when the download doesn't take it, and
    /// one that can't be written fails the download. Each test runs in a process of its own, whose
    /// temporary folder is one no other test writes to.
    @Suite("The files the stub writes for downloads on Linux")
    struct DownloadFileTests {
        /// The request each test downloads.
        private static let reportRequest = URLRequest(url: testURL("https://api.example.com/reports/q3.pdf"))

        /// Makes a new folder the temporary folder of this process, for the files the stub writes.
        private static func useOwnTemporaryFolder() throws -> URL {
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            setenv("TMPDIR", folder.path, 1)
            return folder
        }

        /// The names of the files `folder` still holds once the stub had time to remove its own,
        /// which it does a moment after the session hears that the download ended.
        private static func filesLeft(in folder: URL) async throws -> [String] {
            let start = ContinuousClock.now
            // `var` because each turn reads the folder again.
            var names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            while !names.isEmpty, ContinuousClock.now - start < .seconds(requestWindow) {
                await Task.yield()
                names = try FileManager.default.contentsOfDirectory(atPath: folder.path)
            }
            return names
        }

        /// The `URLError` downloading the report through `session` fails with, or `nil` when it
        /// doesn't fail with one. A `delegate` is told the progress.
        private static func downloadError(
            through session: URLSession,
            delegate: ProgressReader? = nil
        ) async -> URLError? {
            do {
                _ = try await session.download(for: reportRequest, delegate: delegate)
                return nil
            } catch {
                return error as? URLError
            }
        }

        @Test("A download that fails, is cancelled or is resumed twice leaves no file behind")
        func unfinishedDownloadsLeaveNoFile() async {
            await #expect(processExitsWith: .success) {
                let folder = try Self.useOwnTemporaryFolder()
                defer {
                    try? FileManager.default.removeItem(at: folder)
                }
                let server = StubServer()
                let reportRoute = server.route(.get, "/reports/q3.pdf")
                let session = server.session()

                reportRoute.willReturn(.data(Data("quarterly".utf8)).failing(with: URLError(.networkConnectionLost)))
                let failure = await Self.downloadError(through: session)
                let filesOnceFailed = try await Self.filesLeft(in: folder)

                let held = reportRoute.holdNextCall()
                let cancelled = Task {
                    await Self.downloadError(through: session)
                }
                _ = await held.arrived(within: requestWindow)
                cancelled.cancel()
                let cancelFailure = await cancelled.value
                held.resume(returning: .status(200))
                let filesOnceCancelled = try await Self.filesLeft(in: folder)

                let heldAgain = reportRoute.holdNextCall()
                let savedFile = await withCheckedContinuation { continuation in
                    let task = session.downloadTask(with: Self.reportRequest) { savedFile, _, _ in
                        continuation.resume(returning: savedFile)
                    }
                    task.resume()
                    Task {
                        _ = await heldAgain.arrived(within: requestWindow)
                        task.resume()
                        heldAgain.resume(returning: .data(Data("quarterly report".utf8)))
                    }
                }
                try FileManager.default.removeItem(at: #require(savedFile))
                let filesOnceDone = try await Self.filesLeft(in: folder)

                #expect(failure?.code == .networkConnectionLost)
                #expect(filesOnceFailed.isEmpty)
                #expect(cancelFailure?.code == .cancelled)
                #expect(filesOnceCancelled.isEmpty)
                #expect(filesOnceDone.isEmpty)
            }
        }

        @Test("A download whose file can't be written fails with no progress, and the test is told why")
        func unwritableFileFailsTheDownload() async {
            await #expect(processExitsWith: .success) {
                let folder = try Self.useOwnTemporaryFolder()
                try FileManager.default.removeItem(at: folder)
                let server = StubServer()
                server.route(.get, "/reports/q3.pdf").willReturn(.data(Data("quarterly".utf8)))
                let reader = ProgressReader()
                let session = server.session()

                let failure = await Self.downloadError(through: session, delegate: reader)

                await delegateCallsHaveRun(on: session)
                #expect(failure?.code == .cannotCreateFile)
                #expect(reader.recordedSteps().isEmpty)
                withKnownIssue {
                    _ = server.verify()
                } matching: { issue in
                    issue.comments.contains { comment in
                        comment.rawValue.contains("but its file couldn't be written")
                    }
                }
            }
        }
    }
#endif
