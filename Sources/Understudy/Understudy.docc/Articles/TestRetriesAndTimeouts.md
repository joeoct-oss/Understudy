# Test retries and timeouts

Test code that times out and tries again by moving a test clock that the app and a stub server share, so no test waits for a timeout in real time.

## Overview

A request that never answers is hard to test: the session times it out after 30 or 60 real seconds, and a test that scripts `URLError(.timedOut)` instead skips the waiting the retry logic is about. `UnderstudyHTTP`'s `StubServer` times each request out on its own clock, as a real session does. Give the server and the code under test the same ``TestClock``, and the test moves time for both: a delayed answer, a timeout, and the app's own backoff.

### Give the client a clock

The client takes its session, its clock and its timeout; an extension makes the real clock the default. It tries again twice after a timeout, waiting 2 seconds, then 4. It reads the clock as each try starts and sleeps until the timeout and the wait have passed since then, not for 2 seconds from whenever the error reaches it: the session hands the timeout on after the clock reached it, sometimes after the test has already moved the clock past the wait, and a sleep counted from then would never end:

```swift
final class ProfileClient<ClientClock: Clock<Duration>>: Sendable {
    private let session: URLSession
    private let profileURL: URL
    private let clock: ClientClock
    private let timeout: TimeInterval
    private let attempts = 3

    init(session: URLSession, profileURL: URL, clock: ClientClock, timeout: TimeInterval = 30) {
        self.session = session
        self.profileURL = profileURL
        self.clock = clock
        self.timeout = timeout
    }

    func currentUser() async throws -> User {
        for attempt in 1..<attempts {
            let attemptStart = clock.now
            do {
                return try await fetchUser()
            } catch let error as URLError where error.code == .timedOut {
                // Counted from the try's start, so the wait ends at the same instant however
                // late the timeout reaches this task.
                let retryAt = attemptStart.advanced(by: .seconds(timeout) + .seconds(2 * attempt))
                try await clock.sleep(until: retryAt, tolerance: nil)
            }
        }
        return try await fetchUser()
    }

    private func fetchUser() async throws -> User {
        // `var` because the timeout is set after it is made.
        var request = URLRequest(url: profileURL)
        request.timeoutInterval = timeout
        let (body, _) = try await session.data(for: request)
        return try JSONDecoder().decode(User.self, from: body)
    }
}

extension ProfileClient where ClientClock == ContinuousClock {
    convenience init(session: URLSession, profileURL: URL, timeout: TimeInterval = 30) {
        self.init(session: session, profileURL: profileURL, clock: ContinuousClock(), timeout: timeout)
    }
}
```

### Time out, then answer

The first answer is delayed past the 30-second timeout, so it times out; the second answers at once. The test waits for the first request to reach the route, moves the clock to the timeout, then past the client's backoff:

```swift
@Test("Retries after a timeout, once the backoff passes", .timeLimit(.minutes(1)))
func retriesAfterATimeout() async throws {
    let clock = TestClock()
    let server = StubServer(clock: clock)
    let profileRoute = server.route(.get, "/me")
    let slowProfile = try StubResponse.json(User(name: "Ana")).delayed(by: .seconds(45))
    let profile = try StubResponse.json(User(name: "Ana"))
    profileRoute.willGiveNext(.success(slowProfile), then: .success(profile))
    let profileClient = ProfileClient(
        session: server.session(),
        profileURL: try #require(URL(string: "https://api.example.com/me")),
        clock: clock,
        timeout: 30
    )

    async let user = profileClient.currentUser()
    try #require(await profileRoute.nextCall() != nil)
    await clock.advance(by: .seconds(30))
    await clock.advance(by: .seconds(2))

    #expect(try await user.name == "Ana")
    #expect(profileRoute.callCount == 2)
}
```

A request that timed out is still in the route's calls, so `callCount` counts both tries. A call the test holds with `holdNextCall()` and doesn't resume by the timeout times out the same way, and resuming it later changes nothing.

### Give up after the last try

When every answer is late, the client gives up after its third try with the timeout. The test moves the clock through each timeout and each backoff:

```swift
@Test("Gives up with the timeout after the last try", .timeLimit(.minutes(1)))
func givesUpAfterTheLastTry() async throws {
    let clock = TestClock()
    let server = StubServer(clock: clock)
    let profileRoute = server.route(.get, "/me")
    profileRoute.willReturn(try StubResponse.json(User(name: "Ana")).delayed(by: .seconds(45)))
    let profileClient = ProfileClient(
        session: server.session(),
        profileURL: try #require(URL(string: "https://api.example.com/me")),
        clock: clock,
        timeout: 30
    )

    async let user = profileClient.currentUser()
    try #require(await profileRoute.nextCall() != nil)
    await clock.advance(by: .seconds(30))
    await clock.advance(by: .seconds(2))
    try #require(await profileRoute.nextCall() != nil)
    await clock.advance(by: .seconds(30))
    await clock.advance(by: .seconds(4))
    try #require(await profileRoute.nextCall() != nil)
    await clock.advance(by: .seconds(30))

    // `var` because the catch sets it when the last try fails.
    var failure: URLError?
    do {
        _ = try await user
    } catch {
        failure = error as? URLError
    }
    #expect(failure?.code == .timedOut)
    #expect(profileRoute.callCount == 3)
}
```

### Which timeout the server uses

- The request's own `timeoutInterval`, or, when that is the 60 seconds `URLRequest` starts with, the session configuration's `timeoutIntervalForRequest`, which is 60 seconds too unless the code sets it. A request that sets exactly 60 seconds itself is read as one that sets none.
- The timeout counts from when the request reaches the server. A delay counts from when the route gives its answer: at once for a scripted answer, or when the test resumes a held call. A delay that runs past the timeout times out; one that ends at the very instant of the timeout may answer or time out, so keep a clear gap between them in a test.
- A body sent in parts with `paced(every:)` times out the same way when a wait between parts reaches the timeout, after the parts already sent.

Wait for each request to reach its route, with `nextCall(within:)` or a held call's `arrived(within:)`, before you move the clock, so the timeout counts from where the test expects.

The limits:

- **The session's own timeout still runs on Apple platforms**, on real time. A test that sets a timeout of a second or two can see it fire before the test moves the clock. Keep real timeouts at their usual size in tests; the server's clock, not real time, decides. On Linux, the session never times out a request the server answers, so only the server's timeout runs.
- **Resource timeouts** (`timeoutIntervalForResource`, the whole transfer) are not timed by the server.

## See Also

- <doc:TestCodeThatWaits>
- ``TestClock``
