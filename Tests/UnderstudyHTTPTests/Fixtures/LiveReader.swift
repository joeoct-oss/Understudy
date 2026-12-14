//
//  LiveReader.swift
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

/// What a data delegate reads, one step at a time: a piece of the body, or the end of the task.
enum ReadStep: Equatable {
    /// A piece of the body.
    case piece(Data)
    /// The end of the task, with the code of the error it ended with, or `nil` when the body ended
    /// normally. Only the code, as the session adds details of its own to the error.
    case end(URLError.Code?)
}

/// Reads a body through a data delegate and hands each step to the test as it comes, so a test can
/// check what the reader has between two parts it sends. A test reads it from one task only.
final class LiveReader {
    /// The task that reads the body.
    let task: URLSessionDataTask

    /// The session the read runs in.
    private let session: URLSession

    /// The steps the delegate read, in order. `var` because reading moves it on.
    private var steps: AsyncStream<ReadStep>.Iterator

    /// Starts a GET of `address` from `server`.
    init(_ address: String, from server: StubServer) {
        let (stepStream, stepSink) = AsyncStream.makeStream(of: ReadStep.self)
        let delegate = StepDelegate(stepSink: stepSink)
        session = URLSession(configuration: server.configuration(), delegate: delegate, delegateQueue: nil)
        task = session.dataTask(with: testURL(address))
        steps = stepStream.makeAsyncIterator()
        task.resume()
    }

    deinit {
        // Cancels a read a test left open, so it doesn't outlive the test.
        session.invalidateAndCancel()
    }

    /// The next step the delegate read, waiting for it; `nil` after the end.
    func nextStep() async -> ReadStep? {
        await steps.next()
    }
}

/// The data delegate a ``LiveReader`` reads through: it passes each step on as it comes.
///
/// Conformances:
/// - `Sendable`, as the session calls it on its own queue: it holds only the stream's
///   continuation, which is `Sendable`.
private final class StepDelegate: NSObject, URLSessionDataDelegate, Sendable {
    /// Where each step goes.
    private let stepSink: AsyncStream<ReadStep>.Continuation

    /// Creates a delegate that passes each step to `stepSink`.
    init(stepSink: AsyncStream<ReadStep>.Continuation) {
        self.stepSink = stepSink
    }

    func urlSession(_ session: URLSession, dataTask: URLSessionDataTask, didReceive data: Data) {
        stepSink.yield(.piece(data))
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: (any Error)?) {
        stepSink.yield(.end((error as? URLError)?.code))
        stepSink.finish()
    }
}
