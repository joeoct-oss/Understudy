### Changed

- A call to a spy takes about 75% less time in a debug build when the spy answers it with the same value as every call, or by running a closure, and no answer by argument and no waiting test is in the way. A queued answer takes about 40% less, and a get and a set of a `PropertySpy` about 25% less.
