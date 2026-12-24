//
//  PartReader.swift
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

/// What a data delegate read: each piece of the body as it came, the response's headers, and the
/// error the task ended with.
struct ReadParts {
    /// The body's pieces, in the order they came.
    let pieces: [Data]
    /// The response's headers.
    let headers: [String: String]
    /// The error the task ended with, or `nil` when the body ended normally.
    let error: URLError?

    /// The pieces, joined.
    var body: Data {
        pieces.reduce(into: Data()) { joined, piece in joined.append(piece) }
    }
}

/// Reads a body piece by piece through a data delegate, the way code that shows progress or reads
/// server-sent events does, on every platform.
///
/// `@unchecked Sendable`, as the session calls it on its own queue: ``pieces``, ``headers`` and
/// ``ending`` are read and written only under ``lock``.
private final class PartReader: NSObject, URLSessionDataDelegate, @unchecked Sendable {
    /// Guards ``pieces``, ``headers`` and ``ending``.
    private let lock: NSLock
    /// The pieces read so far. `var` because each piece is added as it comes.
    private var pieces: [Data]
    /// The response's headers. `var` because they come after the reader is made.
    private var headers: [String: String]
    /// Resumed with what was read once the task ends. `var` because it is set once, then taken.
    private var ending: CheckedContinuation<ReadParts, Never>?

    /// Creates a reader that has read no parts and no headers yet.
    override init() {
        lock = NSLock()
        pieces = []
        headers = [:]
        super.init()
    }

    /// Starts `task` and gives what it read once it ends.
    func read(_ task: URLSessionDataTask) async -> ReadParts {
        await withCheckedContinuation { continuation in
            lock.lock()
            ending = continuation
            lock.unlock()
            task.resume()
        }
    }

    func urlSession(
        _ session: URLSession,
        dataTask: URLSessionDataTask,
        didReceive response: URLResponse,
        completionHandler: @escaping @Sendable (URLSession.ResponseDisposition) -> Void
    ) {
        lock.lock()
        headers = ((response as? HTTPURLResponse)?.allHeaderFields as? [String: String]) ?? [:]
        lock.unlock()
        completionHandler(.allow)
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        lock.lock()
        pieces.append(data)
        lock.unlock()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        lock.lock()
        let read = ReadParts(pieces: pieces, headers: headers, error: error as? URLError)
        let continuation = ending
        ending = nil
        lock.unlock()
        continuation?.resume(returning: read)
    }
}

/// What a data delegate reads from `server` for a GET of `address`.
func readParts(_ address: String, from server: StubServer) async -> ReadParts {
    let reader = PartReader()
    let session = URLSession(configuration: server.configuration(), delegate: reader, delegateQueue: nil)
    defer {
        session.finishTasksAndInvalidate()
    }
    return await reader.read(session.dataTask(with: testURL(address)))
}
