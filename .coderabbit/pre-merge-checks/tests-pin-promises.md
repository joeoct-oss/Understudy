---
id: tests-pin-promises
name: "Tests pin promises"
mode: error
report: coderabbit
paths:
  - "**/*.swift"
---

# Tests pin promises

Fail if an added or changed Swift Testing test has no display name that states the promise it pins (@Test("...")); XCUITest UI tests are named by their methods. Also fail if any added or changed test imports with @testable, reads private or internal state, checks internal call order or counts the user can't observe, or sleeps to wait for an event (Task.sleep, sleep, usleep, Thread.sleep). A spy that checks an effect the user relies on is fine. Also fail if the PR changes code under Sources/, adds or changes no test, and the description doesn't say why no test is needed.
