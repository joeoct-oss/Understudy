//
//  ServerBenchmarks.swift
//  UnderstudyBenchmarks
//
//  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
//  Copyright © 2026 Yousef Mohamed. MIT License.
//

import BareSession
import BenchmarkTable
import Foundation
import Testing
import Understudy
import UnderstudyHTTP

#if canImport(FoundationNetworking)
    import FoundationNetworking
#endif

/// What a server and its session cost a test that makes its own, as most do: making both, one
/// request, and letting both go. The first of a process, the 1,000th and the 10,000th, because each
/// server takes a slot, and with it a protocol class, for the rest of the run.
///
/// The first of a process can be timed once, so each run of this suite takes one sample of one row,
/// the one `BENCHMARK_SERVER` names: how many servers came before, or `floor` for a session with
/// the bare protocol class. `scripts/benchmark.sh` runs it once for each sample. Run with no such
/// name, it samples the first server.
@Suite("One server a test")
struct ServerBenchmarks {
    /// The row to sample.
    private static let sampled = ProcessInfo.processInfo.environment["BENCHMARK_SERVER"] ?? "0"

    /// Takes one sample of a server's or a bare session's whole life.
    @Test("A server, its session and one request")
    func wholeLife() async throws {
        let address = try #require(URL(string: "https://api.example.com/me"))
        guard let earlier = Int(Self.sampled) else {
            let name = "A session's life with one request, the first of a process, floor"
            try await Measure.sample("Stub server", name, unit: "ms") {
                let session = BareProtocol.session()
                _ = try await session.data(from: address)
                session.finishTasksAndInvalidate()
            }
            return
        }
        for _ in 0..<earlier {
            // Makes the class of each server's slot, as a test's session does.
            _ = StubServer().configuration()
        }
        let place = earlier == 0 ? "the first" : "after \(earlier) others"
        try await Measure.sample("Stub server", "A server's life with one request, \(place) of a process", unit: "ms") {
            let server = StubServer()
            server.route(.get, "/me").willReturn(.status(204))
            let session = server.session()
            _ = try await session.data(from: address)
            session.finishTasksAndInvalidate()
        }
    }
}
