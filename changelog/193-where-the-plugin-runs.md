### Changed

- The README and [Set up Understudy](https://understudy.yousefmohamed.com/documentation/understudy/setupunderstudy/) now say where `GenerateSpiesPlugin` runs: on the machine that builds the tests, macOS or Linux, with the lowest versions CI runs it on: Swift 6.0 in a package, and in an Xcode project Xcode 16.0 for a macOS app's tests and Xcode 26.6 for an iOS app's. CI now runs it with the oldest Xcode's SwiftPM too.
