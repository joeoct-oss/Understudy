#!/usr/bin/env bash
#
#  test-plugin-fixtures.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Builds and tests the spy plugin's fixture packages under PluginFixtures/, each a small package
# that depends on Understudy by path and runs GenerateSpiesPlugin:
# - SameAndLocalPackages, PlatformOnlyProtocol, SharedTestSupport, EarlierPluginSpy and
#   RestaurantTutorial (the code of the site's tutorial on the plugin): their tests pass, with warnings as errors, and SameAndLocalPackages' remote package (swift-syntax) isn't
#   read. EarlierPluginSpy's other plugin writes a spy the plugin must not write again.
# - MainActorTests, on Swift 6.2 and later only, the first with default isolation.
# - MissingUnderstudy: the build fails with the plugin's own message.
# - Regeneration: the spies follow edits to the tested module with no clean build, and a build
#   with no change, or with an edit to a test only, writes no spy file again.
# Each fixture gets the package's own pins, or with --lowest-swift-syntax the lowest swift-syntax
# Package.swift allows, as the lowest-versions job tests the package. Linux CI runs it
# (.github/workflows/ci.yml).
# The fixtures share one build folder, so swift-syntax, most of the work, is built once and not
# once for each. Everything else in the folder is removed before the next fixture, so none finds a
# module or a spy another one built.
#
# Usage: scripts/test-plugin-fixtures.sh [--lowest-swift-syntax]

set -euo pipefail
cd "$(dirname "$0")/.."

lowest=false
case "${1:-}" in
    --lowest-swift-syntax) lowest=true ;;
    "") ;;
    *)
        echo "usage: $0 [--lowest-swift-syntax]" >&2
        exit 2
        ;;
esac

fixtures=PluginFixtures
swift_version=$(swift --version 2>&1 | sed -n 's/.*Swift version \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p' | head -n 1)
floor=$(sed -n 's|.*/swift-syntax", "\([0-9][0-9.]*\)"\.\.<.*|\1|p' Package.swift)
log=$(mktemp)
marker=$(mktemp)
# Regeneration edits a copy of its fixture, so a checkout's own changes are never touched. The copy
# sits beside the fixtures so that its path to Understudy, ../.., still holds.
regeneration_copy=""
shared_build=$PWD/.build/plugin-fixtures
swift_syntax_files=$(mktemp)
trap 'rm -f "$log" "$marker" "$swift_syntax_files"; [[ -z $regeneration_copy ]] || rm -rf "$regeneration_copy"' EXIT

# Lists what is in the shared build folder, sorted.
built_files() {
    find "$shared_build" | LC_ALL=C sort
}

# Builds swift-syntax in an empty shared build folder, through the spy writer, the package's target
# that needs nothing else, and notes which files that made.
build_swift_syntax() {
    echo "==> swift-syntax, for every fixture"
    rm -rf "$shared_build"
    pin "$fixtures/SameAndLocalPackages"
    swift_in build "$fixtures/SameAndLocalPackages" --target UnderstudySpyWriting ||
        fail "the spy writer didn't build."
    built_files > "$swift_syntax_files"
}

# Readies the fixture $1: takes out of the shared build folder what the last one built, and gives
# $1 its pins.
prepare() {
    local added path
    added=$(built_files | LC_ALL=C comm -13 "$swift_syntax_files" -) || fail "could not read the build folder."
    # A folder is listed before what it holds, so most of the paths are gone when their turn comes.
    while IFS= read -r path; do
        [[ -z $path ]] || rm -rf "$path"
    done <<< "$added"
    # Swift 6.0 follows the last fixture's build plan when it finds one, and tests that fixture again.
    rm -f "$shared_build"/*.yaml "$shared_build"/*/*/description.json
    pin "$1"
}

# Gives the fixture $1 its pins.
pin() {
    if $lowest; then
        swift package resolve --package-path "$1" --scratch-path "$shared_build" > "$log" 2>&1 ||
            fail "$1 didn't resolve."
        swift package resolve --package-path "$1" --scratch-path "$shared_build" \
            swift-syntax --version "$floor" > "$log" 2>&1 ||
            fail "$1 didn't resolve swift-syntax $floor."
    else
        cp Package.resolved "$1/"
    fi
}

# The pins flag for the fixture's builds: the package's own pins, or none for the lowest.
# Expanded as ${pin_flags[@]+...} below, since bash 3.2 (macOS) calls an empty array unbound.
pin_flags=()
if ! $lowest; then
    pin_flags=(--force-resolved-versions)
fi

# Prints the last command's output and $1, and stops.
fail() {
    cat "$log" >&2
    echo "error: $1" >&2
    exit 1
}

# Runs `swift $1` in the fixture $2, its output kept in the log.
swift_in() {
    swift "$1" --package-path "$2" --scratch-path "$shared_build" ${pin_flags[@]+"${pin_flags[@]}"} -Xswiftc -warnings-as-errors "${@:3}" > "$log" 2>&1
}

passes() {
    local check
    echo "==> $1"
    prepare "$fixtures/$1"
    swift_in test "$fixtures/$1" || fail "$1's tests failed."
    # `prepare` left no spy file, so this one, in a folder named after the fixture, shows that the
    # tests were this fixture's.
    check=$(find "$shared_build/plugins/outputs/$(tr '[:upper:]' '[:lower:]' <<< "$1")" \
        -name "UnderstudySpies+Check.generated.swift") || fail "could not look for $1's spies."
    [[ -n $check ]] || fail "$1 itself wasn't built."
}

# Whether the plugin's file $1 of the fixture being built was written since the marker.
written() {
    local found
    found=$(find "$shared_build/plugins" -name "$1" -newer "$marker") ||
        fail "could not look for $1 in the build folder."
    [[ -n $found ]]
}

# The text of the plugin's file $1 of the fixture being built. Read it into a variable, as
# `text=$(plugin_file ...)`, so a failed read stops the script instead of reading as no text.
plugin_file() {
    local text
    text=$(find "$shared_build/plugins" -name "$1" -exec cat {} +) || fail "could not read $1 in the build folder."
    printf '%s\n' "$text"
}

missing_understudy() {
    echo "==> MissingUnderstudy"
    prepare "$fixtures/MissingUnderstudy"
    if swift_in build "$fixtures/MissingUnderstudy" --build-tests; then
        fail "MissingUnderstudy built, but its test target doesn't depend on Understudy."
    fi
    grep -q "GenerateSpiesPlugin: 'DomainTests' runs the spy plugin but doesn't depend on Understudy" "$log" ||
        fail "MissingUnderstudy failed without the plugin's message."
}

# Builds Regeneration after touching the marker, so `written` tells what this build wrote. The
# previous build has ended before the touch, and file times are finer than a second on the file
# systems the script runs on (ext4 and APFS), so no wait is needed between them.
rebuild() {
    touch "$marker"
    swift_in build "$regeneration_copy" --build-tests || fail "Regeneration didn't build: $1"
}

regeneration() {
    echo "==> Regeneration"
    regeneration_copy=$(mktemp -d "$fixtures/Regeneration-copy.XXXXXX")
    # -L copies what a link points to, so no edit below can reach a file outside the copy.
    cp -RL "$fixtures/Regeneration/Package.swift" "$fixtures/Regeneration/Sources" \
        "$fixtures/Regeneration/Tests" "$regeneration_copy/"
    local folder=$regeneration_copy
    local spies=Domain+UnderstudySpies.generated.swift
    local spies_text
    local names=DomainTests+UnderstudyTypeNames.generated.swift
    local check=UnderstudySpies+Check.generated.swift
    local added=$folder/Sources/Domain/Outbox.swift
    prepare "$folder"
    rebuild "the first build"
    # SwiftPM 6.2 runs the write commands once more on the build after a fresh one; from then on
    # a build with no change runs none.
    rebuild "the build after the first"

    rebuild "with no change"
    if written "$spies" || written "$names" || written "$check"; then
        fail "a build with no change wrote a spy file again."
    fi

    printf '\n// An edit to a test that declares no new type.\n' >> "$folder/Tests/DomainTests/InboxTests.swift"
    rebuild "after an edit to a test"
    if written "$spies" || written "$names"; then
        fail "an edit to a test that declares no new type wrote the spies or the type names again."
    fi

    # A backslash before a real line break adds a line in GNU and BSD sed alike (`\n` is GNU only).
    sed -i.original 's/func unreadCount() -> Int/&\
    func markAllRead()/' \
        "$folder/Sources/Domain/Inbox.swift"
    rm "$folder/Sources/Domain/Inbox.swift.original"
    rebuild "after adding a requirement"
    spies_text=$(plugin_file "$spies")
    grep -q "markAllReadSpy" <<< "$spies_text" || fail "the new requirement got no spy."

    # The copy holds only the fixture's tracked files, so anything already at this path, a link
    # included, is not the script's to overwrite.
    [[ ! -e $added && ! -L $added ]] || fail "$added already exists in the copy."
    printf '// understudy:spy\npublic protocol Outbox: Sendable {\n    func send(_ text: String)\n}\n' > "$added"
    rebuild "after adding a file"
    spies_text=$(plugin_file "$spies")
    grep -q "class OutboxSpy" <<< "$spies_text" || fail "the added file's protocol got no spy."

    rm "$added"
    rebuild "after removing a file"
    spies_text=$(plugin_file "$spies")
    if grep -q "OutboxSpy" <<< "$spies_text"; then
        fail "the removed file's spy is still written."
    fi

    local broken=$folder/Sources/Domain/Line$'\n'Break.swift
    printf 'public struct LineBreak {}\n' > "$broken"
    if swift_in build "$folder" --build-tests; then
        fail "Regeneration built with a line break in a source file's path."
    fi
    grep -q "GenerateSpiesPlugin: the path .* has a line break" "$log" ||
        fail "a line break in a source file's path failed without the plugin's message."
    rm "$broken"
    swift_in test "$folder" || fail "Regeneration's tests failed after the edits."
}

build_swift_syntax
passes SameAndLocalPackages
remote_outputs=$(find "$shared_build/plugins/outputs" -path "*/GenerateSpiesPlugin/SwiftSyntax*") ||
    fail "could not look through SameAndLocalPackages' plugin outputs."
if [[ -n $remote_outputs ]]; then
    fail "the plugin read a remote package's module, SwiftSyntax."
fi
passes PlatformOnlyProtocol
passes SharedTestSupport
passes EarlierPluginSpy
passes RestaurantTutorial
if [[ $(printf '%s\n' 6.2 "$swift_version" | sort -V | head -n 1) == "6.2" ]]; then
    passes MainActorTests
else
    echo "==> MainActorTests skipped: Swift $swift_version has no default isolation."
fi
missing_understudy
regeneration
echo "Every spy plugin fixture passed on Swift $swift_version."
