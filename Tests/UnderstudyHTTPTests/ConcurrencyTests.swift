//
//  ConcurrencyTests.swift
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

/// Servers run side by side with no global state, and a test controls when an answer comes:
/// held, delayed on a test clock, or cancelled.
@Suite("Servers in parallel, held and delayed answers")
struct ConcurrencyTests {
    // How many servers answer at once in the parallel test.
    private static let parallelServers = 200

    // How many servers are made and dropped one after another.
    private static let serversInARow = 300

    // How many newer servers run after the one a request was made for is gone.
    private static let newerServers = 200

    // How many rounds of requests share one session in the busy session test, and how many
    // requests each round sends at once. Enough that, before #146 was fixed, a run on Linux often
    // crashed.
    private static let busySessionRounds = 20
    private static let requestsPerRound = 200

    // Swift Testing makes a new suite instance for each test, so no test shares this with another.
    let server: StubServer

    init() {
        server = StubServer()
    }

    @Test("Servers in parallel each get only their own requests")
    func twoServersInParallelDoNotSeeEachOther() async throws {
        let answered = try await withThrowingTaskGroup(of: Bool.self) { group in
            for serverNumber in 0..<Self.parallelServers {
                group.addTask {
                    let serverForThisTask = StubServer()
                    let route = serverForThisTask.route(.get, "/whoami")
                    route.willReturn(.data(Data("\(serverNumber)".utf8)))
                    let reply = try await fetch("https://api.example.com/whoami", through: serverForThisTask.session())
                    return String(bytes: reply.body, encoding: .utf8) == "\(serverNumber)" && route.callCount == 1
                }
            }
            let noResults: [Bool] = []
            return try await group.reduce(into: noResults) { results, result in results.append(result) }
        }

        #expect(answered.count == Self.parallelServers)
        #expect(answered.allSatisfy { isOwnAnswer in isOwnAnswer })
    }

    @Test("Servers made and dropped one after another each answer only their own requests")
    func serversMadeOneAfterAnotherAnswerOnlyTheirOwn() async throws {
        // `var` because each server adds whether it answered its own request.
        var ownAnswers: [Bool] = []
        for serverNumber in 0..<Self.serversInARow {
            let serverForThisRun = StubServer()
            serverForThisRun.route(.get, "/whoami").willReturn(.data(Data("\(serverNumber)".utf8)))
            let reply = try await fetch("https://api.example.com/whoami", through: serverForThisRun.session())
            ownAnswers.append(String(bytes: reply.body, encoding: .utf8) == "\(serverNumber)")
        }

        #expect(ownAnswers.count == Self.serversInARow)
        #expect(ownAnswers.allSatisfy { isOwnAnswer in isOwnAnswer })
    }

    @Test("A request for a server that is gone fails as a host that can't be reached, even once newer servers run")
    func requestForAGoneServerFails() async {
        let session = StubServer().session()
        // `var` because each newer server adds the error the gone server's session got.
        var errorCodes: [URLError.Code?] = []
        for _ in 0..<Self.newerServers {
            let newerServer = StubServer()
            newerServer.route(.get, "/me").willReturn(.status(200))
            errorCodes.append(await fetchError("https://api.example.com/me", through: session)?.code)
        }

        let cannotConnect: [URLError.Code?] = Array(repeating: .cannotConnectToHost, count: Self.newerServers)
        #expect(errorCodes == cannotConnect)
    }

    @Test("A held request waits until the test resumes it, and other routes still answer")
    func heldRequestWaitsUntilResumed() async throws {
        let session = server.session()
        let profileRoute = server.route(.get, "/me")
        let held = profileRoute.holdNextCall()
        server.route(.get, "/status").willReturn(.status(204))
        let finished = Spy<Int, Void>()

        let profile = Task {
            let reply = try await fetch("https://api.example.com/me", through: session)
            finished(reply.status)
        }
        let heldRequest = await held.arrived(within: requestWindow)
        let status = try await fetch("https://api.example.com/status", through: session).status
        let finishedWhileHeld = finished.wasCalled
        held.resume(returning: .status(200))
        try await profile.value

        #expect(heldRequest?.url.path == "/me")
        #expect(status == 204)
        #expect(!finishedWhileHeld)
        let finishedStatuses = [200]
        #expect(finished.calls == finishedStatuses)
    }

    @Test("Cancelling the session's task fails a held request as cancelled")
    func cancellingTheTaskCancelsTheStub() async throws {
        let profileRoute = server.route(.get, "/me")
        let held = profileRoute.holdNextCall()
        let session = server.session()

        let profile = Task {
            await fetchError("https://api.example.com/me", through: session)
        }
        _ = await held.arrived(within: requestWindow)
        profile.cancel()
        let error = await profile.value
        held.resume(returning: .status(200))

        #expect(error?.code == .cancelled)
    }

    @Test("A cancelled held request leaves nothing to report")
    func cancelledHeldRequestLeavesNothingToReport() async {
        let held = server.route(.get, "/me").holdNextCall()
        let session = server.session()

        let profile = Task {
            await fetchError("https://api.example.com/me", through: session)
        }
        _ = await held.arrived(within: requestWindow)
        profile.cancel()
        let error = await profile.value
        let problems = server.verify()
        held.resume(returning: .status(200))

        #expect(error?.code == .cancelled)
        #expect(problems.isEmpty)
    }

    @Test("A task resumed twice is answered once, by the call it first made")
    func taskResumedTwiceIsAnsweredOnce() async {
        let profileRoute = server.route(.get, "/me")
        profileRoute.willReturn(.status(201))
        let held = profileRoute.holdNextCall()
        let session = server.session()

        await confirmation("The task finishes once", expectedCount: 1) { finishedOnce in
            let status = await withCheckedContinuation { continuation in
                let task = session.dataTask(with: testURL("https://api.example.com/me")) { _, response, _ in
                    finishedOnce()
                    continuation.resume(returning: (response as? HTTPURLResponse)?.statusCode ?? 0)
                }
                task.resume()
                Task {
                    _ = await held.arrived(within: requestWindow)
                    task.resume()
                    held.resume(returning: .status(200))
                }
            }
            #expect(status == 200)
        }
        #expect(profileRoute.callCount == 1)
    }

    #if canImport(FoundationNetworking)
        @Test("On Linux, a task suspended while its request is held starts over once it is resumed")
        func suspendedTaskStartsOver() async {
            let profileRoute = server.route(.get, "/me")
            profileRoute.willReturn(.status(201))
            let held = profileRoute.holdNextCall()
            let heldAgain = profileRoute.holdNextCall()
            let finished = Spy<Int, Void>()
            let task = server.session().dataTask(with: testURL("https://api.example.com/me")) { _, response, _ in
                finished((response as? HTTPURLResponse)?.statusCode ?? 0)
            }

            task.resume()
            _ = await held.arrived(within: requestWindow)
            task.suspend()
            task.resume()
            let secondRequest = await heldAgain.arrived(within: requestWindow)
            heldAgain.resumeWithScriptedAnswer()
            let status = await finished.nextCall(within: requestWindow)
            held.resume(returning: .status(200))

            #expect(secondRequest?.url.path == "/me")
            #expect(status == 201)
        }
    #endif

    @Test("Requests on one busy session, a third of them cancelled at once, each end answered or cancelled")
    func busySessionWithCancelledRequests() async {
        server.route(.get, "/me").willReturn(.status(204))
        let session = server.session()
        // `var` because each round adds whether every request in it ended answered or cancelled.
        var roundsEndedCleanly: [Bool] = []
        for _ in 0..<Self.busySessionRounds {
            let endedCleanly = await withTaskGroup(of: Bool.self) { group in
                for requestNumber in 0..<Self.requestsPerRound {
                    group.addTask {
                        let request = Task {
                            await endsAnsweredOrCancelled("https://api.example.com/me", through: session)
                        }
                        if requestNumber.isMultiple(of: 3) {
                            request.cancel()
                        }
                        return await request.value
                    }
                }
                return await group.allSatisfy { ended in ended }
            }
            roundsEndedCleanly.append(endedCleanly)
        }

        #expect(roundsEndedCleanly.count == Self.busySessionRounds)
        #expect(roundsEndedCleanly.allSatisfy { endedCleanly in endedCleanly })
    }

    @Test("A delayed answer comes only once the test clock reaches it, and cancelling fails it as cancelled")
    func delayRunsOnTheTestClock() async throws {
        let clock = TestClock()
        let clockedServer = StubServer(clock: clock)
        let route = clockedServer.route(.get, "/slow")
        route.willReturn(.status(204).delayed(by: .seconds(30)))
        let session = clockedServer.session()
        let finished = Spy<Int, Void>()

        let slow = Task {
            finished(try await fetch("https://api.example.com/slow", through: session).status)
        }
        _ = await route.nextCall(within: requestWindow)
        await clock.advance(by: .seconds(29))
        let finishedEarly = finished.wasCalled
        await clock.advance(by: .seconds(1))
        try await slow.value

        let cancelled = Task {
            await fetchError("https://api.example.com/slow", through: session)
        }
        _ = await route.nextCall(within: requestWindow)
        await clock.advance()
        cancelled.cancel()

        #expect(!finishedEarly)
        let finishedStatuses = [204]
        #expect(finished.calls == finishedStatuses)
        #expect(await cancelled.value?.code == .cancelled)
    }

    @Test("A delayed answer keeps its delay, and an answer has none until it is given one")
    func delayedAnswerKeepsItsDelay() {
        #expect(StubResponse.status(204).delayed(by: .seconds(30)).delay == .seconds(30))
        #expect(StubResponse.status(204).delay == nil)
    }
}

/// Whether a request to `address` through `session` ends answered with 204 or fails as cancelled,
/// and with nothing else, such as another error.
private func endsAnsweredOrCancelled(_ address: String, through session: URLSession) async -> Bool {
    do {
        let reply = try await fetch(address, through: session)
        return reply.status == 204
    } catch {
        return (error as? URLError)?.code == .cancelled
    }
}
