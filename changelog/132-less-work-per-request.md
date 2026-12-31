### Changed

- A request to a `StubServer` takes about a quarter less time on Linux, and 8 at once about 40% less. The server finds the session a request belongs to once instead of up to four times.
