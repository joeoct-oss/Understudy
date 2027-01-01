# Keep builds and tests fast

See what a double costs a build and what a test clock costs a test, and what to change when either one is slow.

## Overview

Calls to a spy are quick, and so is everything you script on it. The time goes to two other places: the build, which writes and compiles each double, and the ``TestClock``, which gives your code real time to settle each time it moves.

The times here are debug builds of 1.9.0 with Swift 6.4.3 on a Linux machine with 4 cores. Yours will differ, so read them as sizes to compare.

### Keep doubles in the module that needs them

In a module with 100 protocols of 10 requirements each, `@GenerateSpies` on every protocol took the build of that module from about 3.4 to 14 seconds. That is about a tenth of a second for each double. With `swift build`, an edit to one file took as long as an edit to all of them.

| 100 doubles, built with `swift build` | One file edited | Every file edited |
| --- | --- | --- |
| All in one module | 13.7 s | 14 s |
| In 10 modules of 10 | 4.3 s | 11.8 s |

- **Put a double next to its protocol, in the module of that protocol,** when your code is split into modules. An edit then builds the doubles of that module again, and not those of the modules beside it.
- **Double what your tests replace.** A protocol no test stands in for needs no `@GenerateSpies`.

`@Sample` costs far less: 100 structs of 10 properties and 100 enums of 5 cases added about 2 seconds to their module's build, a hundredth of a second for each type.

### Choose the plugin for what your app ships, not for speed

The spy plugin and the macro write the same kind of spy, and the plugin is never the faster one. For 100 protocols, GitHub's Linux machines built every spy and its tests in 24 seconds with the plugin and 19 with the macro, and its Macs in 12 with either. After an edit to one test the plugin takes longer on both, by two to three seconds, since it reads the test target again to see which names are taken. Choose between them by where the protocol lives: <doc:GenerateSpiesForProtocolsInOtherModules> keeps Understudy out of a module your app ships.

### Move the clock in one step

A ``TestClock`` moves time without waiting for it, but each move takes some real time, because Swift has no way to tell the clock that your code has finished with a wake. An advance that wakes one sleep takes about 20 milliseconds: 10 before the wake, and up to 10 after it.

So let one advance pass over all the sleeps a test isn't looking at. Here a poller sleeps ten times, and the test moves the clock once:

```swift
@Test("Polls once a second", .timeLimit(.minutes(1)))
func pollsOnceASecond() async throws {
    let clock = TestClock()
    let station = WeatherStationSpy()
    let poller = Poller(station: station, clock: clock)

    async let polling: Void = poller.poll(times: 10)
    await clock.advance(by: .seconds(10))
    try await polling

    #expect(station.readingSpy.callCount == 10)
}
```

Over 60 sleeps, one advance of a minute took 0.7 seconds and 60 advances of a second took 1.4. Move in steps where the test checks something between them.

The cost follows the sleeps that wake, not the ones that wait: with 1,000 other tasks asleep on the clock, an advance took no longer. A test that only needs to see a call in flight can do without a clock, and hold the call instead: see <doc:TestCodeThatWaits>.

### What you can leave alone

- **Calls to a spy.** A call that doesn't wait takes under a microsecond when the spy gives it a scripted value. An awaited call, one passed on to a working fake, or one with ten answers by argument to look through takes up to about three.
- **Fixtures.** Decoding a 10 KB file from a bundle of 500 JSON files takes 2 to 4 milliseconds, and less than half a millisecond when it is the only one.
- **Requests to a stub server.** One takes under a millisecond with a small body. Conditions on a JSON body read it once for each request, however many there are: three on a body of 100 KB took 8 to 16 milliseconds.

## See Also

- <doc:GenerateSpiesForProtocolsInOtherModules>
- <doc:TestCodeThatWaits>
- <doc:TestRetriesAndTimeouts>
- ``TestClock``
