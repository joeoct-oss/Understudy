### Added

- Understudy now promises two more platforms, and CI builds them on every pull request that changes the package. Every library builds for Android (API level 28 or later, with Swift 6.3's SDK or later), and `Understudy` and `UnderstudySamples` build for Wasm (with Swift 6.2's SDK or later). `UnderstudyHTTP` isn't available on Wasm, whose Foundation has no `URLSession`. [Set up Understudy](https://understudy.yousefmohamed.com/documentation/understudy/setupunderstudy/) lists them.
