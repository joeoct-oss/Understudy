//
//  DownloadTests.swift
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

/// A download task reaches its route as a data task does, and its answer's body becomes the
/// downloaded file on every platform. A failure and a cancel reach the download on every platform.
@Suite("Download tasks")
struct DownloadTests {
    /// The report most tests download.
    static let reportBytes = Data("quarterly report".utf8)

    /// The request most tests download.
    static let reportRequest = URLRequest(url: testURL("https://api.example.com/reports/q3.pdf"))

    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    /// Starts each test with a server of its own.
    init() {
        server = StubServer()
    }

    @Test("download(for:) gives a file holding the answer's body, with its status and headers")
    func downloadWritesTheBodyToAFile() async throws {
        let headers = ["Content-Type": "application/pdf"]
        server.route(.get, "/reports/q3.pdf").willReturn(.data(Self.reportBytes, status: 203, headers: headers))

        let (savedFile, response) = try await server.session().download(for: Self.reportRequest)
        defer {
            try? FileManager.default.removeItem(at: savedFile)
        }

        #expect(try Data(contentsOf: savedFile) == Self.reportBytes)
        let reply = try #require(response as? HTTPURLResponse)
        #expect(reply.statusCode == 203)
        #expect(reply.value(forHTTPHeaderField: "Content-Type") == "application/pdf")
        #expect(server.verify().isEmpty)
    }

    @Test("download(from:) gives a file holding the answer's body")
    func downloadFromAddressGivesTheFile() async throws {
        server.route(.get, "/reports/q3.pdf").willReturn(.data(Self.reportBytes))

        let (savedFile, _) = try await server.session().download(
            from: testURL("https://api.example.com/reports/q3.pdf")
        )
        defer {
            try? FileManager.default.removeItem(at: savedFile)
        }

        #expect(try Data(contentsOf: savedFile) == Self.reportBytes)
    }

    @Test("A download task's completion handler gets the file before the session removes it")
    func completionHandlerGetsTheFile() async throws {
        server.route(.get, "/reports/q3.pdf").willReturn(.data(Self.reportBytes))
        let session = server.session()

        let savedBytes = await withCheckedContinuation { continuation in
            let task = session.downloadTask(with: Self.reportRequest) { savedFile, _, _ in
                continuation.resume(returning: savedFile.flatMap(readThenRemove))
            }
            task.resume()
        }

        #expect(savedBytes == Self.reportBytes)
    }

    @Test("A download delegate gets the file, in a body sent in parts")
    func delegateGetsTheFile() async throws {
        let reportParts = [Data("quarterly ".utf8), Data("report".utf8)]
        server.route(.get, "/reports/q3.pdf").willReturn(.parts(reportParts))

        let read = await readDownload("https://api.example.com/reports/q3.pdf", from: server)

        #expect(read.error == nil)
        let fileRead = try #require(read.fileRead)
        #expect(try fileRead.get() == Self.reportBytes)
    }

    @Test("A download is recorded by its route and matched by its method and path")
    func downloadIsRecordedAndMatched() async throws {
        let reportRoute = server.route(.get, "/reports/q3.pdf")
        reportRoute.willReturn(.data(Self.reportBytes))
        server.route(.get, "/reports/q2.pdf").willReturn(.status(404))
        // `var` because a header is set after it is made.
        var request = Self.reportRequest
        request.setValue("Bearer token", forHTTPHeaderField: "Authorization")

        let (savedFile, _) = try await server.session().download(for: request)
        try? FileManager.default.removeItem(at: savedFile)

        reportRoute.expect(times: 1, where: { recorded in recorded.bearerToken == "token" })
        #expect(reportRoute.lastCall?.method == .get)
        #expect(reportRoute.lastCall?.url.path == "/reports/q3.pdf")
    }

    @Test("A download of an empty body gives an empty file")
    func emptyBodyGivesAnEmptyFile() async throws {
        server.route(.get, "/reports/q3.pdf").willReturn(.status(200))

        let (savedFile, _) = try await server.session().download(for: Self.reportRequest)
        defer {
            try? FileManager.default.removeItem(at: savedFile)
        }

        #expect(try Data(contentsOf: savedFile).isEmpty)
    }

    @Test("A paced body's parts all reach the downloaded file")
    func pacedBodyReachesTheFile() async throws {
        let clock = TestClock()
        let pacedServer = StubServer(clock: clock)
        let reportParts = [Data("quarterly ".utf8), Data("report".utf8)]
        let reportRoute = pacedServer.route(.get, "/reports/q3.pdf")
        reportRoute.willReturn(.parts(reportParts).paced(every: .seconds(1)))
        let session = pacedServer.session()
        let request = Self.reportRequest

        async let downloading = session.download(for: request)
        _ = try #require(await reportRoute.nextCall(within: requestWindow))
        await clock.advance(by: .seconds(2))
        let (savedFile, _) = try await downloading
        defer {
            try? FileManager.default.removeItem(at: savedFile)
        }

        #expect(try Data(contentsOf: savedFile) == Self.reportBytes)
    }

    @Test("The parts of the body arrive as progress, with the total from the Content-Length the server adds")
    func downloadProgressFollowsParts() async throws {
        let reportParts = [Data("quarterly ".utf8), Data("report, ".utf8), Data("third quarter".utf8)]
        server.route(.get, "/reports/q3.pdf").willReturn(.parts(reportParts))

        let read = await readDownload("https://api.example.com/reports/q3.pdf", from: server)

        // Apple reports progress periodically, so one step can hold more than one part.
        let reportLength: Int64 = 31
        let totals = read.steps.map(\.totalWritten)
        #expect(read.error == nil)
        #expect(!read.steps.isEmpty)
        #expect(read.steps.allSatisfy { step in step.expected == reportLength })
        #expect(totals == totals.sorted())
        #expect(totals.last == reportLength)
        #expect(read.steps.reduce(0) { sum, step in sum + step.written } == reportLength)
        let fileRead = try #require(read.fileRead)
        #expect(try fileRead.get() == Data("quarterly report, third quarter".utf8))
    }
    #if canImport(FoundationNetworking)
        /// The canary for the one private step Linux downloads rest on: the stub records its own
        /// file where Foundation looks for a finished download's file, a property Foundation keeps
        /// internal. If a new Foundation moves or renames it, downloads fall back to failing
        /// cleanly with a reported problem, and this test fails by name, so the change is seen.
        @Test("Canary: on Linux, Foundation finishes a download with the file the stub recorded, its owner's alone")
        func linuxFoundationTakesTheStubsFile() async throws {
            server.route(.get, "/reports/q3.pdf").willReturn(.data(Self.reportBytes))

            let (savedFile, _) = try await server.session().download(for: Self.reportRequest)
            defer {
                try? FileManager.default.removeItem(at: savedFile)
            }

            #expect(savedFile.lastPathComponent.hasPrefix("Understudy_download_"))
            #expect(try Data(contentsOf: savedFile) == Self.reportBytes)
            // Read and write for its owner alone, since other users can read the temporary folder.
            let permissions = try FileManager.default.attributesOfItem(atPath: savedFile.path)[.posixPermissions]
            #expect((permissions as? NSNumber)?.intValue == 0o600)
            #expect(server.verify().isEmpty)
        }

        @Test("On Linux, a download read from a stream fails with the stream's error, and gets the file when it ends")
        func streamedDownloadOnLinux() async throws {
            let failingStream = StubBodyStream()
            let finishingStream = StubBodyStream()
            let reportRoute = server.route(.get, "/reports/q3.pdf")
            reportRoute.willReturn(.stream(failingStream))
            let session = server.session()
            let request = Self.reportRequest

            let failingDownload = Task {
                await downloadError(of: request, through: session)
            }
            try await failingStream.send(Self.reportBytes, within: requestWindow)
            failingStream.fail(with: URLError(.networkConnectionLost))
            let streamError = await failingDownload.value
            reportRoute.willReturn(.stream(finishingStream))
            let finishingDownload = Task {
                try await session.download(for: request)
            }
            try await finishingStream.send(Self.reportBytes, within: requestWindow)
            finishingStream.finish()
            let (savedFile, _) = try await finishingDownload.value
            defer {
                try? FileManager.default.removeItem(at: savedFile)
            }

            #expect(streamError?.code == .networkConnectionLost)
            #expect(try Data(contentsOf: savedFile) == Self.reportBytes)
            #expect(server.verify().isEmpty)
        }

        @Test(
            "On Linux, the delegate given to download(for:delegate:) gets the progress, as Linux's own loader gives it"
        )
        func taskDelegateGetsProgressOnLinux() async throws {
            let reportParts = [Data("quarterly ".utf8), Data("report".utf8)]
            server.route(.get, "/reports/q3.pdf").willReturn(.parts(reportParts))
            let reader = ProgressReader()
            let session = server.session()

            let (savedFile, _) = try await session.download(for: Self.reportRequest, delegate: reader)
            defer {
                try? FileManager.default.removeItem(at: savedFile)
            }
            await delegateCallsHaveRun(on: session)

            let steps = [
                ProgressStep(written: 10, totalWritten: 10, expected: 16),
                ProgressStep(written: 6, totalWritten: 16, expected: 16),
            ]
            #expect(reader.recordedSteps() == steps)
        }

        @Test("On Linux, a completion handler alone gets no progress, even with a session delegate")
        func completionHandlerGetsNoProgressOnLinux() async {
            server.route(.get, "/reports/q3.pdf").willReturn(.parts([Self.reportBytes]))
            let reader = ProgressReader()
            let session = URLSession(configuration: server.configuration(), delegate: reader, delegateQueue: nil)
            defer {
                session.finishTasksAndInvalidate()
            }

            let savedBytes = await withCheckedContinuation { continuation in
                let task = session.downloadTask(with: Self.reportRequest) { savedFile, _, _ in
                    continuation.resume(returning: savedFile.flatMap(readThenRemove))
                }
                task.resume()
            }

            await delegateCallsHaveRun(on: session)
            #expect(savedBytes == Self.reportBytes)
            #expect(reader.recordedSteps().isEmpty)
        }

        @Test("On Linux, a download cancelled after its route answered reports nothing")
        func cancelledAfterTheAnswerReportsNothing() async throws {
            let clock = TestClock()
            let pacedServer = StubServer(clock: clock)
            let reportRoute = pacedServer.route(.get, "/reports/q3.pdf")
            let reportParts = [Self.reportBytes]
            reportRoute.willReturn(.parts(reportParts).paced(every: .seconds(1)))
            let session = pacedServer.session()
            let request = Self.reportRequest

            let download = Task {
                await downloadError(of: request, through: session)
            }
            _ = try #require(await reportRoute.nextCall(within: requestWindow))
            download.cancel()
            let error = await download.value
            await clock.advance(by: .seconds(1))

            #expect(error?.code == .cancelled)
            #expect(pacedServer.verify().isEmpty)
        }
    #endif

    @Test("An answer known up front carries its whole body's Content-Length, on every platform")
    func answerCarriesItsLength() async throws {
        server.route(.get, "/reports/q3.pdf").willReturn(.parts([Data("quarterly ".utf8), Data("report".utf8)]))

        let (_, response) = try await server.session().data(for: Self.reportRequest)

        #expect(contentLength(of: response) == "16")
    }

    @Test("A Content-Length the test gives is kept, in any case")
    func testsOwnLengthIsKept() async throws {
        server.route(.get, "/reports/q3.pdf").willReturn(.data(Self.reportBytes, headers: ["content-length": "99"]))

        let (_, response) = try await server.session().data(for: Self.reportRequest)

        #expect(contentLength(of: response) == "99")
    }

    @Test("A 204 or a 304 answer has no Content-Length, as it carries no body", arguments: [204, 304])
    func bodilessStatusHasNoLength(status: Int) async throws {
        server.route(.get, "/reports/q3.pdf").willReturn(.status(status))

        let (_, response) = try await server.session().data(for: Self.reportRequest)

        #expect(contentLength(of: response) == nil)
    }

    @Test("An answer to a HEAD request, its method in any case, has no Content-Length")
    func headAnswerHasNoLength() async throws {
        server.route(.head, "/reports/q3.pdf").willReturn(.status(200))
        // `var` because the request's method is set to HEAD, in lower case, below.
        var request = Self.reportRequest
        request.httpMethod = "head"

        let (_, response) = try await server.session().data(for: request)

        #expect(contentLength(of: response) == nil)
    }

    @Test("A body the test sends through a stream has no Content-Length")
    func streamedBodyHasNoLength() async throws {
        let reportStream = StubBodyStream()
        server.route(.get, "/reports/q3.pdf").willReturn(.stream(reportStream))
        let session = server.session()
        let request = Self.reportRequest

        async let reading = session.data(for: request)
        try await reportStream.send(Self.reportBytes, within: requestWindow)
        reportStream.finish()
        let (body, response) = try await reading

        #expect(body == Self.reportBytes)
        #expect(contentLength(of: response) == nil)
    }

    @Test("A route that throws fails the download with its error, on every platform")
    func thrownErrorFailsTheDownload() async {
        server.route(.get, "/reports/q3.pdf").willThrow(URLError(.notConnectedToInternet))

        let error = await downloadError(of: Self.reportRequest, through: server.session())

        #expect(error?.code == .notConnectedToInternet)
        #expect(server.verify().isEmpty)
    }

    @Test("Parts that fail halfway fail the download with their error, on every platform")
    func partsThatFailHalfwayFailTheDownload() async {
        let firstHalf = [Data("quarterly ".utf8)]
        server.route(.get, "/reports/q3.pdf").willReturn(
            .parts(firstHalf).failing(with: URLError(.networkConnectionLost))
        )

        let error = await downloadError(of: Self.reportRequest, through: server.session())

        #expect(error?.code == .networkConnectionLost)
        #expect(server.verify().isEmpty)
    }

    @Test("Cancelling a download fails a held answer as cancelled, on every platform")
    func cancelledDownloadStopsTheStub() async throws {
        let held = server.route(.get, "/reports/q3.pdf").holdNextCall()
        let session = server.session()
        let request = Self.reportRequest

        let download = Task {
            await downloadError(of: request, through: session)
        }
        _ = await held.arrived(within: requestWindow)
        download.cancel()
        let error = await download.value
        held.resume(returning: .data(Self.reportBytes))

        #expect(error?.code == .cancelled)
        #expect(server.verify().isEmpty)
    }
}

/// The `URLError` downloading `request` through `session` fails with, or `nil` when it doesn't
/// fail with one. A downloaded file is removed.
private func downloadError(of request: URLRequest, through session: URLSession) async -> URLError? {
    do {
        let (savedFile, _) = try await session.download(for: request)
        try? FileManager.default.removeItem(at: savedFile)
        return nil
    } catch {
        return error as? URLError
    }
}

/// The `Content-Length` header of `response`, or `nil` when it has none.
/// Reads a finished download's file, then removes it,
/// as Linux leaves the file in place once the completion returns.
private func readThenRemove(_ savedFile: URL) -> Data? {
    defer {
        try? FileManager.default.removeItem(at: savedFile)
    }
    return try? Data(contentsOf: savedFile)
}

private func contentLength(of response: URLResponse) -> String? {
    (response as? HTTPURLResponse)?.value(forHTTPHeaderField: "Content-Length")
}
