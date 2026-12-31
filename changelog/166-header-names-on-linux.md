### Changed

- [What differs by platform](https://understudy.yousefmohamed.com/documentation/understudyhttp/whatdiffersbyplatform/) and `RecordedRequest.headers` now say that on Linux, `URLRequest` changes the case of a header's name, so `X-API-Key` is recorded as `X-Api-Key`. `header(_:)` finds it in any case, on every platform.
