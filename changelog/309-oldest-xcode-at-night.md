### Changed

- For contributors: the merge queue no longer runs the tests on Xcode 16.0 or the builds at the lowest platform versions, because GitHub often has no Mac for them. They run every night, and in the queue for a merge that releases a version, which isn't published unless both passed (`.github/workflows/apple.yml` says why).
