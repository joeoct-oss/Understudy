//
//  PartResponses.swift
//  Understudy
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import Foundation

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// Answers whose body comes in parts, for code that reads a body as it arrives, and a connection
/// that drops after them.
///
/// Each part reaches the session in a call of its own, so a data delegate's
/// `urlSession(_:dataTask:didReceive:)` and, on Apple platforms, `bytes(for:)` read them in
/// order, while `data(for:)` and a completion handler get them joined, on every platform. The
/// loading system can still hand the reader two parts sent together in one piece.
///
/// Every answer here has `X-Content-Type-Options: nosniff` unless `headers` names that header in
/// any letter case. Without it, Apple's loading system holds a `text/plain` body, or one with no
/// `Content-Type`, until it has 512 bytes or the body ends, to guess its type, so the reader sees
/// no part before the last.
extension StubResponse {
    /// A response whose body is `parts`, sent one after another, in order.
    ///
    /// ```swift
    /// downloadRoute.willReturn(.parts([firstChunk, secondChunk]))
    /// ```
    ///
    /// - Parameters:
    ///   - parts: The body's parts; an empty list sends no body.
    ///   - status: The HTTP status code.
    ///   - headers: The response's headers.
    public static func parts(_ parts: [Data], status: Int = 200, headers: [String: String] = [:]) -> Self {
        let streamHeaders = headers.addingMissing(noSniffHeader)
        return Self(status: status, headers: streamHeaders, parts: parts, failure: nil, stream: nil, delay: nil)
    }

    /// A response whose body the test sends through `bodyStream`, part by part, while the code
    /// under test reads it.
    ///
    /// ```swift
    /// let priceStream = StubBodyStream()
    /// pricesRoute.willReturn(.stream(priceStream))
    /// try await priceStream.send(line: #"{"price": 10}"#)
    /// priceStream.finish()
    /// ```
    ///
    /// - Parameters:
    ///   - bodyStream: The stream the test sends the body through; it answers one request.
    ///   - status: The HTTP status code.
    ///   - headers: The response's headers.
    public static func stream(
        _ bodyStream: StubBodyStream,
        status: Int = 200,
        headers: [String: String] = [:]
    ) -> Self {
        let noParts: [Data] = []
        let streamHeaders = headers.addingMissing(noSniffHeader)
        return Self(
            status: status,
            headers: streamHeaders,
            parts: noParts,
            failure: nil,
            stream: bodyStream,
            delay: nil
        )
    }

    /// A response whose body is `lines` of text, each ending in `\n` and sent as a part of its
    /// own, with `Content-Type: text/plain; charset=utf-8` unless `headers` names another.
    ///
    /// ```swift
    /// pricesRoute.willReturn(.lines([#"{"price": 10}"#, #"{"price": 12}"#]))
    /// ```
    ///
    /// - Parameters:
    ///   - lines: The lines, without their line breaks.
    ///   - status: The HTTP status code.
    ///   - headers: The response's headers.
    public static func lines(_ lines: [String], status: Int = 200, headers: [String: String] = [:]) -> Self {
        let lineParts = lines.map { line in Data("\(line)\n".utf8) }
        let textHeader = ["Content-Type": "text/plain; charset=utf-8"]
        let textHeaders = headers.addingMissing(textHeader)
        return parts(lineParts, status: status, headers: textHeaders)
    }

    /// A response whose body is server-sent events, one `data:` event a part, each ended by a
    /// blank line, with `Content-Type: text/event-stream` unless `headers` names another.
    ///
    /// ```swift
    /// eventsRoute.willReturn(.serverSentEvents(["first", "second"]))
    /// // data: first
    /// //
    /// // data: second
    /// //
    /// ```
    ///
    /// An event with line breaks, `\n`, `\r\n` or `\r` as the event stream format counts them,
    /// becomes one `data:` line for each of its lines, which a reader joins back with `\n`.
    ///
    /// - Parameters:
    ///   - events: Each event's data.
    ///   - status: The HTTP status code.
    ///   - headers: The response's headers.
    public static func serverSentEvents(
        _ events: [String],
        status: Int = 200,
        headers: [String: String] = [:]
    ) -> Self {
        let eventParts = events.map { event in
            let eventLines = event.split(omittingEmptySubsequences: false, whereSeparator: isEventLineBreak)
            let dataLines = eventLines.map { eventLine in
                "data: \(eventLine)\n"
            }
            return Data("\(dataLines.joined())\n".utf8)
        }
        let eventStreamHeader = ["Content-Type": "text/event-stream"]
        let eventHeaders = headers.addingMissing(eventStreamHeader)
        return parts(eventParts, status: status, headers: eventHeaders)
    }

    /// The same response, whose connection fails with `error` once every part is sent, as a
    /// dropped connection does. With a ``StubBodyStream``, that is when the test calls
    /// ``StubBodyStream/finish()``.
    ///
    /// ```swift
    /// pricesRoute.willReturn(.lines(["10", "12"]).failing(with: URLError(.networkConnectionLost)))
    /// ```
    ///
    /// On Linux, a delegate gets the parts, then `error`. On Apple platforms, the loading system
    /// can drop parts that come right before the failure, so a delegate or `bytes(for:)` may get
    /// only `error`. `data(for:)` and a completion handler get only `error` on both.
    public func failing(with error: URLError) -> Self {
        Self(
            status: status,
            headers: headers,
            parts: parts,
            failure: error,
            stream: stream,
            delay: delay,
            pace: pace,
            followsRedirect: followsRedirect
        )
    }
}

/// The header that keeps Apple's loading system from holding a body to guess its type.
extension StubResponse {
    /// The same response, whose server waits `interval` on its clock before each part of the
    /// body, after it has sent the status and headers, as a slow server does.
    ///
    /// ```swift
    /// let clock = TestClock()
    /// let server = StubServer(clock: clock)
    /// pricesRoute.willReturn(.lines(["10", "12"]).paced(every: .seconds(5)))
    /// // The reader has the headers; the first line comes once the test advances the clock
    /// // by 5 seconds, the second after 5 more.
    /// ```
    ///
    /// A gap that reaches the request's timeout, counted on the server's clock from the part
    /// before it, or from the headers, fails the request with `URLError(.timedOut)` once the
    /// clock reaches the timeout, after the parts already sent, as a real session does when a
    /// server goes quiet. `data(for:)` and a completion handler get only the error then. A body
    /// sent through a ``StubBodyStream`` is paced by the test, so its pace is not used.
    public func paced(every interval: Duration) -> Self {
        Self(
            status: status,
            headers: headers,
            parts: parts,
            failure: failure,
            stream: stream,
            delay: delay,
            pace: interval,
            followsRedirect: followsRedirect
        )
    }
}

private let noSniffHeader = ["X-Content-Type-Options": "nosniff"]

/// Whether `character` ends a line in an event stream: a line feed, a carriage return and line
/// feed, or a carriage return alone. Swift reads `\r\n` as one character.
private func isEventLineBreak(_ character: Character) -> Bool {
    character == "\n" || character == "\r\n" || character == "\r"
}
