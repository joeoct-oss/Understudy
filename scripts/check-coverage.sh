#!/usr/bin/env bash
#
#  check-coverage.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Runs the tests with code coverage and fails on any line of the package's sources that no test ran.
# The spies are measured in the runtime's tests, each set of macros in its own macro tests, which
# run them in process, the spy writer the spy macros hand their work to in the spy macros' tests and
# its own, which also run the spy tool's commands, and the network stubs and the spy plugin's reading
# of Xcode projects in their own tests.
# `UnderstudySamples` holds only macro declarations, so it has no lines to measure. The entry points
# only the system starts, the compiler plugins' `Plugin.swift` and the spy tool's `Main.swift`, and
# the files of old names, `*+Renamed.swift`, are left out, as `ignored` below says. Extra arguments go to `swift test`.
# With COVERAGE_LCOV set to a path, it also writes the measured lines there as one LCOV file, each
# set of sources from its own tests, for a coverage report such as Codecov's.
#
# Usage: [COVERAGE_LCOV=path] scripts/check-coverage.sh [swift test arguments]

set -euo pipefail
cd "$(dirname "$0")/.."

# A restored build cache can hold coverage profiles from an earlier run, which would count lines
# that this run's tests never reach, so they are removed first.
codecov=$(swift test --show-codecov-path)
codecov=$(dirname "$codecov")
if [[ "$codecov" != */codecov ]]; then
    echo "error: unexpected coverage folder '$codecov'" >&2
    exit 1
fi
rm -rf "$codecov"
# Swift Testing runs tests in parallel, and the coverage counters aren't atomic by default, so two
# threads that run the same code at once can lose a count. A line's count can be worked out as one
# counter minus another, so a lost count can show a line that ran as never run. Atomic counters
# keep every count.
swift test --enable-code-coverage -Xswiftc -Xllvm -Xswiftc -instrprof-atomic-counter-update-all "$@"

build=$(swift build --show-bin-path)
profile="$(dirname "$(swift test --show-codecov-path)")/default.profdata"
status=0
if [[ -n "${COVERAGE_LCOV:-}" ]]; then
    : > "$COVERAGE_LCOV"
fi

# Files no test can reach: the build folder, the tests themselves, and the entry points only the
# system starts, the compiler plugins' `Plugin.swift` and the spy tool's `Main.swift`. And the names
# an earlier major version had, in `*+Renamed.swift`: no code that calls one compiles.
ignored='(\.build|Tests|Plugin\.swift|understudy-spies/Main\.swift|\+Renamed\.swift)'

# The llvm-cov arguments for the test bundles `$1`, one a line: the first, then each other as
# `-object`, so a line run by any of them counts. Swift 6.2 builds one bundle for every target, so
# the list can name the same file twice; it is named once.
objects_for() {
    local bundle first=1
    while IFS= read -r bundle; do
        if ((first)); then
            echo "$bundle"
            first=0
        else
            echo "-object"
            echo "$bundle"
        fi
    done < <(sort -u <<< "$1")
}

# Prints the LCOV records of the files under `$2`, as measured by the test bundles `$1`.
lcov_for() {
    local bundles="$1" sources="$2" objects=()
    while IFS= read -r object; do
        objects+=("$object")
    done < <(objects_for "$bundles")
    llvm-cov export "${objects[@]}" -instr-profile="$profile" -format=lcov \
        -ignore-filename-regex="$ignored" |
        awk -v sources="$sources" '
            /^SF:/ { keep = index(substr($0, 4), sources) > 0 }
            keep { print }
        '
}

# Prints "file:line" for each line of `$2` that none of the test bundles `$1` ran.
uncovered() {
    local bundles="$1" sources="$2" objects=()
    while IFS= read -r object; do
        objects+=("$object")
    done < <(objects_for "$bundles")
    llvm-cov export "${objects[@]}" -instr-profile="$profile" -format=lcov \
        -ignore-filename-regex="$ignored" |
        awk -F'[:,]' -v sources="$sources" '
            /^SF:/ { file = substr($0, 4) }
            /^DA:/ && $3 == 0 && index(file, sources) { print file ":" $2 }
        '
}

# The test binary that holds the target `$1`. Newer toolchains build one per test target, a shared
# library on Linux or a .xctest bundle on Apple platforms; Swift 6.2 builds one for the whole
# package, `UnderstudyPackageTests.xctest`, a plain file on Linux.
bundle_for() {
    local name="$1" candidate
    for candidate in "$build/$name.so" "$build/$name.xctest/Contents/MacOS/$name" \
        "$build/UnderstudyPackageTests.xctest/Contents/MacOS/UnderstudyPackageTests" \
        "$build/UnderstudyPackageTests.xctest"; do
        if [[ -f "$candidate" ]]; then
            echo "$candidate"
            return
        fi
    done
    echo "error: no test binary for $name in $build" >&2
    return 1
}

# Each set of sources with the tests that measure it, joined with `+` when more than one does: the
# spy writer runs in the spy macros' tests, and its scanner in its own tests with the spy tool's
# commands.
for pair in "UnderstudyTests Sources/Understudy/" "UnderstudyMacrosTests Sources/UnderstudyMacros/" \
    "UnderstudyMacrosTests+UnderstudySpyWritingTests Sources/UnderstudySpyWriting/" \
    "UnderstudySpyWritingTests Sources/UnderstudySpiesTool/" \
    "UnderstudyXcodeDiscoveryTests Sources/UnderstudyXcodeDiscovery/" \
    "UnderstudySamplesMacrosTests Sources/UnderstudySamplesMacros/" "UnderstudyHTTPTests Sources/UnderstudyHTTP/"; do
    read -r name sources <<< "$pair"
    bundles=""
    for target in ${name//+/ }; do
        bundles+="$(bundle_for "$target")"$'\n'
    done
    missed=$(uncovered "${bundles%$'\n'}" "$PWD/$sources")
    if [[ -n "${COVERAGE_LCOV:-}" ]]; then
        lcov_for "${bundles%$'\n'}" "$PWD/$sources" >> "$COVERAGE_LCOV"
    fi
    if [[ -n "$missed" ]]; then
        echo "error: lines in $sources that no test runs:" >&2
        echo "$missed" >&2
        status=1
    else
        echo "Every line of $sources runs in $name."
    fi
done
exit "$status"
