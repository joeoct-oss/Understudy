//
//  ProgressReader.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// One `didWriteData` a download delegate got.
struct ProgressStep: Equatable {
    /// The bytes written in this step.
    let written: Int64
    /// The bytes written so far, this step's included.
    let totalWritten: Int64
    /// The bytes the session expects in all, from `Content-Length`, or -1 without one.
    let expected: Int64
}

/// What a download delegate saw: each progress step, how reading the downloaded file went,
/// and the error the download ended with.
struct ReadDownload {
    /// The progress steps, in order.
    let steps: [ProgressStep]
    /// The downloaded file's bytes, or the error reading it threw, both taken in
    /// `didFinishDownloadingTo`, before Apple's session removes the file (Linux's leaves it, so
    /// the reader removes it); `nil` when the download gave no file.
    let fileRead: Result<Data, any Error>?
    /// The error the download ended with, whatever its type, or `nil` when it ended normally.
    let error: (any Error)?
}

/// Downloads through a download delegate, the way code that shows a progress bar does.
///
/// `@unchecked Sendable`, as the session calls it on its own queue: ``steps``, ``fileRead``
/// and ``ending`` are read and written only under ``lock``.
final class ProgressReader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {
    /// Guards ``steps``, ``fileRead`` and ``ending``.
    private let lock: NSLock
    /// The progress steps so far. `var` because each step is added as it comes.
    private var steps: [ProgressStep]
    /// How reading the downloaded file went. `var` because it comes once the download ends.
    private var fileRead: Result<Data, any Error>?
    /// Resumed with what was seen once the download ends. `var` because it is set once, then
    /// taken.
    private var ending: CheckedContinuation<ReadDownload, Never>?

    /// Creates a reader that has seen no progress yet.
    override init() {
        lock = NSLock()
        steps = []
        super.init()
    }

    /// The progress steps so far.
    func recordedSteps() -> [ProgressStep] {
        lock.lock()
        defer {
            lock.unlock()
        }
        return steps
    }

    /// Starts `task` and gives what was seen once it ends.
    func read(_ task: URLSessionDownloadTask) async -> ReadDownload {
        await withCheckedContinuation { continuation in
            lock.lock()
            ending = continuation
            lock.unlock()
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData written: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        let step = ProgressStep(
            written: written,
            totalWritten: totalBytesWritten,
            expected: totalBytesExpectedToWrite
        )
        lock.lock()
        steps.append(step)
        lock.unlock()
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        // Read here: Apple removes the file once this returns. Linux leaves it, so remove it here.
        let read = Result { try Data(contentsOf: location) }
        try? FileManager.default.removeItem(at: location)
        lock.lock()
        fileRead = read
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        lock.lock()
        let read = ReadDownload(steps: steps, fileRead: fileRead, error: error)
        let continuation = ending
        ending = nil
        lock.unlock()
        continuation?.resume(returning: read)
    }
}

/// Waits until every call already queued on `session`'s delegate queue has run, through a
/// barrier, which runs only once every operation added before it has finished. A download's
/// `async` call can return before its delegate calls have run.
func delegateCallsHaveRun(on session: URLSession) async {
    await withCheckedContinuation { continuation in
        session.delegateQueue.addBarrierBlock {
            continuation.resume()
        }
    }
}

/// What a download delegate sees downloading `address` from `server`.
func readDownload(_ address: String, from server: StubServer) async -> ReadDownload {
    let reader = ProgressReader()
    let session = URLSession(configuration: server.configuration(), delegate: reader, delegateQueue: nil)
    defer {
        session.finishTasksAndInvalidate()
    }
    return await reader.read(session.downloadTask(with: testURL(address)))
}
