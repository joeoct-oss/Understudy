#!/usr/bin/env bash
#
#  test-xctest-reports.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2027 Yousef Mohamed. MIT License.
#

# Checks that a problem Understudy finds fails the test, once, whether the test is written with
# XCTest or with Swift Testing. It runs the tests in XCTestReports/, which fail on purpose, and
# compares what they report with the comments in them:
# - each `// reports: <words>` stands for one report: of the test it is in, with those words, naming
#   that file and the line of code below it. A line of code can have two.
# - `// reports on Linux: <words>` stands for one that a Mac doesn't give.
# - a report no comment stands for, a comment with no report or with two, and a test that didn't run
#   are errors. So a test with no such comment must pass.
# What a report looks like depends on the Swift version (reportProblem in Verification.swift), so
# CI runs this on every Swift version on Linux (.github/workflows/ci.yml) and on every Xcode on macOS
# (.github/workflows/apple.yml, mac-check.yml). Bash and awk only, since the Swift images have no
# Python. The tests get the package's own pins, Package.resolved.
#
# Usage: scripts/test-xctest-reports.sh

set -euo pipefail
cd "$(dirname "$0")/.."

package=XCTestReports
log=$(mktemp)
trap 'rm -f "$log"' EXIT

cp Package.resolved "$package/"
if swift test --package-path "$package" --force-resolved-versions -Xswiftc -warnings-as-errors > "$log" 2>&1; then
    cat "$log"
    echo "error: the tests in $package passed, but most of them have a problem to report." >&2
    exit 1
fi

# Reads the test files first, then the log. A suite is named as its file is.
# - XCTest writes `<file>:<line>: error: SpyReports.testName : <words>` on Linux, and
#   `-[ReportsTests.SpyReports testName]` for the test on a Mac.
# - Swift Testing writes `recorded an issue at <file>:<line>:<column>`, and the words on the next line.
#   It can't name the test when the problem comes from a detached task, so its file and line do.
if ! LC_ALL=C awk '
    function problem(text) {
        print "error: " text
        failed = 1
    }
    # Counts the report with these words of this test, or of any Swift Testing one when it is empty.
    function count(test, words,    index_of_report) {
        for (index_of_report = 1; index_of_report <= expected; index_of_report++) {
            if ((test == tests[index_of_report] || (test == "" && tests[index_of_report] ~ /^SwiftTestingReports\./)) && index(words, places[index_of_report]) \
                && index(words, messages[index_of_report])) {
                counts[index_of_report]++
                return
            }
        }
        problem("nothing in the tests stands for this report: " words)
    }

    FILENAME != log_file {
        if (FNR == 1) {
            file = FILENAME
            sub(/.*\//, "", file)
            suite = file
            sub(/\.swift$/, "", suite)
            in_test = 0
        }
        if ($0 ~ /^    func test[A-Z]/ || in_test) {
            name = $0
            sub(/^ *func /, "", name)
            sub(/\(.*/, "", name)
            test = suite "." name
            declared[++test_count] = test
        }
        in_test = $0 ~ /^    @Test/
        if ($0 ~ /^ *\/\/ reports on Linux: / && system_name != "Linux") {
            next
        }
        if (sub(/^ *\/\/ reports( on Linux)?: /, "")) {
            expected++
            tests[expected] = test
            messages[expected] = $0
        } else {
            while (placed < expected) {
                places[++placed] = file ":" FNR ":"
            }
        }
        next
    }

    # The words of the Swift Testing report on the line above.
    issue != "" {
        count("", issue " " $0)
        issue = ""
        next
    }
    /recorded a warning/ {
        problem("a problem must fail the test, not warn: " $0)
        next
    }
    /recorded an issue/ {
        issue = $0
        next
    }
    /: error: / {
        test = $0
        sub(/^.*: error: (-\[[A-Za-z]*\.)?/, "", test)
        sub(/\]? : .*/, "", test)
        sub(/ /, ".", test)
        count(test, $0)
        next
    }
    /^Test Case .* started/ {
        test = $0
        sub(/^Test Case .(-\[[A-Za-z]*\.)?/, "", test)
        sub(/\]?. started.*/, "", test)
        sub(/ /, ".", test)
        ran[test] = 1
    }
    / Test [A-Za-z]*\(\) started/ {
        test = $0
        sub(/^.* Test /, "", test)
        sub(/\(\) started.*/, "", test)
        ran["SwiftTestingReports." test] = 1
    }

    END {
        for (number = 1; number <= test_count; number++) {
            if (!(declared[number] in ran)) {
                problem(declared[number] " did not run.")
            }
        }
        for (number = 1; number <= expected; number++) {
            if (counts[number] != 1) {
                problem(tests[number] " reported \"" messages[number] "\" at " places[number] " " \
                    counts[number] + 0 " times, not once.")
            }
        }
        if (!failed) {
            print "Each of the " expected " problems in " test_count " tests was reported once."
        }
        exit failed
    }
' log_file="$log" system_name="$(uname)" "$package"/Tests/ReportsTests/*.swift "$log"; then
    echo "The log of the tests:"
    cat "$log"
    exit 1
fi
