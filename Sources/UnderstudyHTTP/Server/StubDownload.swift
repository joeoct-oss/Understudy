//
//  StubDownload.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Whether `task` is a download whose file the stub must write itself.
///
/// On Linux, Foundation finishes a download with the file its own loader wrote, and a stub's
/// download has none. So the stub writes the body to a file of its own and records it where
/// Foundation looks for it. Apple's loading system writes the file itself from the body the stub
/// gives, so there it is always `false`.
func needsStubDownloadFile(_ task: URLSessionTask?) -> Bool {
    #if canImport(FoundationNetworking)
        return task is URLSessionDownloadTask
    #else
        return false
    #endif
}

/// A download whose file the stub writes, as on Linux: the file, and how the test is told when
/// the file can't be handed to the session.
///
/// Conformances:
/// - `Sendable`, so the task that answers the request can take it: a ``DownloadFile``, itself
///   `Sendable`, a `String` and a `Sendable` closure.
struct StubDownload: Sendable {
    /// The file the body is written to.
    let file: DownloadFile

    /// The request, as every report names it, never with the route's path, which can hold a
    /// credential.
    let requestDescription: String

    /// Tells the test, at the route's line, why the download failed.
    let reportProblem: @Sendable (String) -> Void
}

/// The temporary file a stub's download is written to, which Foundation takes once the body ends,
/// as it takes the file its own loader writes.
///
/// The file is made empty when this is, and each part is added to its end, in the order the stub
/// sends them. Once handed over, the file is Foundation's, and the app's after that: it is never
/// removed here. A download that fails or is cancelled first never hands it over, and the file is
/// removed when it fails or its loading stops, or at the latest when this goes away, so nothing
/// is left behind.
///
/// Conformances:
/// - `@unchecked Sendable`, so the task that answers the request can take it: ``written``,
///   ``byteCount`` and ``handedOver`` are read and written only under ``lock``. The parts come on
///   the task's queue, but the loading system may stop the request from another, and the last
///   owner to let go of it runs `deinit` wherever that is.
final class DownloadFile: @unchecked Sendable {
    /// Guards ``written``, ``byteCount`` and ``handedOver``.
    private let lock: NSLock

    /// Where the file is, in the temporary folder, as Foundation's own loader keeps it.
    let location: URL

    /// Whether every write so far worked, or the first error one threw. `var` because each part
    /// adds a write.
    private var written: Result<Void, any Error>

    /// The bytes of the parts so far. `var` because each part adds to it.
    private var byteCount: Int64

    /// Whether Foundation took the file. `var` because ``handOver(to:)`` sets it.
    private var handedOver: Bool

    /// Makes an empty file with a name no other download has.
    init() {
        lock = NSLock()
        byteCount = 0
        handedOver = false
        let name = "Understudy_download_\(UUID().uuidString).tmp"
        location = URL(fileURLWithPath: NSTemporaryDirectory()).appendingPathComponent(name)
        // Read and write for its owner alone, since other users can read the temporary folder.
        let ownerOnly: [FileAttributeKey: Any] = [.posixPermissions: 0o600]
        let isMade = FileManager.default.createFile(atPath: location.path, contents: nil, attributes: ownerOnly)
        let failedPath: [String: Any] = [NSFilePathErrorKey: location.path]
        let notMade = CocoaError(.fileWriteUnknown, userInfo: failedPath)
        written = isMade ? .success(()) : .failure(notMade)
    }

    /// Removes the file, unless Foundation took it.
    deinit {
        remove()
    }

    /// Adds `part` to the end of the file, and gives the bytes written so far, or `nil` once a
    /// write failed. After a failed write, nothing more is written or counted, so the download
    /// fails when it ends.
    func append(_ part: Data) -> Int64? {
        lock.lock()
        defer {
            lock.unlock()
        }
        written = written.flatMap { Result { try appendToFile(part) } }
        let isWritten = if case .success = written { true } else { false }
        byteCount += isWritten ? Int64(part.count) : 0
        return isWritten ? byteCount : nil
    }

    /// Records the file in `loading`, where Foundation looks for a finished download's file, and
    /// gives whether it did: `false` when a write failed, or when this Foundation keeps that
    /// record where the stub can't reach it.
    func handOver(to loading: URLProtocol) -> Bool {
        lock.lock()
        defer {
            lock.unlock()
        }
        let isWritten = if case .success = written { true } else { false }
        handedOver = isWritten && recordTemporaryFile(location, on: loading)
        return handedOver
    }

    /// The error the first failed write threw, or `nil` when every write so far worked.
    func writeFailure() -> (any Error)? {
        lock.lock()
        defer {
            lock.unlock()
        }
        return if case .failure(let thrown) = written { thrown } else { nil }
    }

    /// Removes the file, unless Foundation took it. A file already gone is no error.
    func remove() {
        lock.lock()
        defer {
            lock.unlock()
        }
        if !handedOver {
            // The file may be gone already, removed by an earlier stop; nothing is left either way.
            _ = Result { try FileManager.default.removeItem(at: location) }
        }
    }

    /// Writes `part` at the end of the file. A handle a write threw from is closed when it goes.
    private func appendToFile(_ part: Data) throws {
        let handle = try FileHandle(forWritingTo: location)
        try handle.seekToEnd()
        try handle.write(contentsOf: part)
        try handle.close()
    }
}

/// Gives `part` of the body to `loading`'s session: through `didLoad`, or, for a `download` the
/// stub writes the file of, at the end of that file, then, once written, tells the download's
/// delegate the progress, as Linux's own loader would, with the total from the response's
/// `Content-Length`, else -1. Call it inside the attempt's gate, on the task's queue.
func load(_ part: Data, through loading: URLProtocol, download: StubDownload?) {
    guard let download else {
        loading.client?.urlProtocol(loading, didLoad: part)
        return
    }
    // An empty part writes nothing, and a part that couldn't be written reached no file, so,
    // as with Foundation's own loader, neither is progress.
    guard let totalWritten = download.file.append(part), !part.isEmpty else {
        return
    }
    let expected = loading.task?.response?.expectedContentLength ?? -1
    let progressTarget = downloadProgressTarget(of: loading.task)
    progressTarget?.tell(written: Int64(part.count), totalWritten: totalWritten, expected: expected)
}

/// Ends `request`'s body normally, or, for a `download` the stub writes the file of, hands that
/// file to the session first. Call it inside the attempt's gate, so a download cancelled first,
/// whether its loading has stopped yet or not, is left to URLSession to end as cancelled.
func endBody(of request: LoadingRequest, download: StubDownload?) {
    let loading = request.loading
    guard let download else {
        endLoading(loading, failingWith: nil, download: nil)
        return
    }
    if !isCancelled(loading.task) {
        let handedOver = download.file.handOver(to: loading)
        // A file that can't be handed over would leave Foundation looking for one in vain, which
        // stops the process. So the download fails as in 1.5.0: the test is told why, and the
        // session gets `URLError(.cannotCreateFile)`, so Foundation never looks for the file.
        let writeFailure = download.file.writeFailure()
        let unrecordedReason = "this FoundationNetworking keeps a download's file where a stub can't record it"
        let reason = writeFailure.map { error in "its file couldn't be written (\(error))" } ?? unrecordedReason
        let problem = "\(download.requestDescription) was answered as a download, but \(reason), so it fails."
        _ = handedOver ? () : download.reportProblem(problem)
        endLoading(loading, failingWith: handedOver ? nil : URLError(.cannotCreateFile), download: download)
    }
}

/// Ends `loading`'s request: normally, or with `error`, removing the file of a `download` the
/// stub writes, which then never reaches the session.
func endLoading(_ loading: URLProtocol, failingWith error: (any Error)?, download: StubDownload?) {
    guard let error else {
        loading.client?.urlProtocolDidFinishLoading(loading)
        return
    }
    loading.client?.urlProtocol(loading, didFailWithError: error)
    download?.file.remove()
}

/// How a body sent through a ``StubBodyStream`` ends when the test ends it normally: with the
/// response's scripted failure, if any, or else normally, handing a stub's download its file.
///
/// Conformances:
/// - `Sendable`, so the reader's callbacks can take it: it stores only a `URLError` and a
///   ``StubDownload``, both `Sendable`.
struct StreamEnding: Sendable {
    /// The error the body fails with when it ends normally, or `nil`.
    let scriptedFailure: URLError?

    /// The download whose file the stub writes, or `nil`.
    let download: StubDownload?
}
