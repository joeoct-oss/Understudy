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
#   RestaurantTutorial (the code of the site's tutorial on the plugin): their tests pass, with
#   warnings as errors, and in SameAndLocalPackages neither the remote package (swift-syntax) nor
#   Understudy is read, and a test target that tests no module gets no file. EarlierPluginSpy's
#   other plugin writes a spy the plugin must not write again.
# - Swift5ModeTests: a test target in Swift 5 language mode builds its spies, and its tests pass.
# - MainActorTests and ApproachableConcurrencyTests, on Swift 6.2 and later only: the first with
#   default isolation and with the features of Xcode's Approachable Concurrency setting.
# - MissingUnderstudy and NotSwiftTarget, a target in C: the build fails with the plugin's own
#   message.
# - ExecutableTarget: its tests pass, and the plugin warns, once, about the executable target that
#   holds a marked protocol.
# - Regeneration: the spies follow edits to the tested module with no clean build, and a build
#   with no change, or with an edit to a test only, writes no spy file again. An edit to one
#   module writes only that module's spies.
# - RemoteUnderstudy: its tests pass with Understudy taken from a git address, as a project takes
#   it, so SwiftPM hands the plugin a repository package and not a local one. The address is a
#   clone of this checkout, so this one tests the last commit, not a change not yet committed.
# Unit tests can't reach the plugin's code that calls SwiftPM or Xcode, so what each of its branches
# does is proved here, or by the sample app (scripts/test-plugin-sample.sh). A change to one of them
# keeps its row true, and a new branch gets a row:
#
#   In Plugins/GenerateSpiesPlugin             What fails when the branch breaks
#   GenerateSpiesPlugin.swift
#     a target that isn't Swift is refused     NotSwiftTarget
#     a target without Understudy is refused   MissingUnderstudy
#     an executable target's marker warns      ExecutableTarget
#     no module to test, no command            SameAndLocalPackages (PlainTests)
#     another plugin's files count as tests    EarlierPluginSpy
#   TestedModules.swift
#     a local product's modules are read       SameAndLocalPackages (Profiles)
#     a remote product's aren't                SameAndLocalPackages (SwiftSyntax)
#     Understudy's own aren't                  SameAndLocalPackages
#     a module reached twice is read once      SameAndLocalPackages (ProfilesKit)
#     an executable target isn't read          ExecutableTarget
#   UnderstudyDependency.swift
#     Understudy counts through a target       SharedTestSupport
#     on Swift 6.0, through any product of it  every fixture, on 6.0
#   SpiesBuildPlan.swift
#     test-names, before the spies             EarlierPluginSpy
#     write, for each module                   every fixture
#     write only for what changed              Regeneration
#     check, over every module's list          every fixture that passes (what it reports is the
#                                              unit tests' job)
#     --when, for a platform's module          the sample app, on an iPhone simulator
#   GenerateSpiesPlugin+Xcode.swift
#     the project's modules are found          the sample app
#     a file only copied isn't read            the sample app (StorageTemplate.swift)
#
# Two more only guard: a target can't depend on itself, and a warning about a module the list file
# must name is shown as the unit tests in Tests/UnderstudyXcodeDiscoveryTests/ expect it.
#
# What every 1.x version keeps about the plugin is in WhatVersionOnePromises.md, in Understudy's DocC
# catalog. Each part has a check that fails when it breaks, and only a major version may change what
# that check expects:
#
#   What 1.x keeps                             What fails when it breaks
#   the product's name, GenerateSpiesPlugin    every fixture: each manifest names it
#   the marker, // understudy:spy              every fixture that passes: its tests use the spies
#   a marked protocol's spy, by name           every fixture that passes
#   the spy has the API @GenerateSpies gives   SpyScannerTests, "A marked protocol gets the spy
#                                              @GenerateSpies writes for it"
#   a module read today is still read
#     the package's own target                 SameAndLocalPackages (Domain)
#     a local package's product                SameAndLocalPackages (Profiles)
#     for a test-support target                SharedTestSupport
#     in an Xcode project                      SampleProjectTests, ProjectTargetTests,
#                                              LocalPackageTests and the sample app
#   understudy-spies.txt, in ListFileTests
#     its name, and a line's module and folder "A module it names is read from the folder it gives,
#                                              spaces in the path included"
#     where it is looked for                   "It is found in the folder the test files share or
#                                              any above it in the project, the nearest first"
#     which one counts, of two                 "Of two list files above the tests, the nearest one
#                                              counts, alone"
#
# Each fixture gets the package's own pins, or with --lowest-swift-syntax the lowest swift-syntax
# Package.swift allows, as the lowest-versions job tests the package. Linux CI runs it
# whole (.github/workflows/ci.yml), and the newest and the oldest Xcode's jobs three
# of the fixtures (.github/workflows/apple.yml).
# The fixtures share one build folder, so swift-syntax, most of the work, is built once and not
# once for each. Everything else in the folder is removed before the next fixture, so none finds a
# module or a spy another one built.
#
# Name fixtures to run only those.
#
# Usage: scripts/test-plugin-fixtures.sh [--lowest-swift-syntax] [fixture ...]

set -euo pipefail
cd "$(dirname "$0")/.."

lowest=false
if [[ ${1:-} == --lowest-swift-syntax ]]; then
    lowest=true
    shift
fi
# A name typed with the shell's completion ends in a slash.
chosen=("${@%/}")
checked=()
for name in ${chosen[@]+"${chosen[@]}"}; do
    if [[ ! -d PluginFixtures/$name ]]; then
        echo "error: no fixture '$name'. usage: $0 [--lowest-swift-syntax] [fixture ...]" >&2
        exit 2
    fi
done

fixtures=PluginFixtures
swift_version=$(swift --version 2>&1 | sed -n 's/.*Swift version \([0-9][0-9]*\.[0-9][0-9]*\).*/\1/p' | head -n 1)
pinned=$(sed -n '/"identity" : "swift-syntax"/,/}/s/.*"version" : "\([^"]*\)".*/\1/p' Package.resolved)
floor=$(sed -n 's|.*/swift-syntax", "\([0-9][0-9.]*\)"\.\.<.*|\1|p' Package.swift)
log=$(mktemp)
marker=$(mktemp)
# Regeneration edits a copy of its fixture, so a checkout's own changes are never touched. The copy
# sits beside the fixtures so that its path to Understudy, ../.., still holds.
regeneration_copy=""
# RemoteUnderstudy's copy and the clone it takes Understudy from.
remote_folder=$(mktemp -d)
shared_build=$PWD/.build/plugin-fixtures
swift_syntax_files=$(mktemp)
trap 'rm -f "$log" "$marker" "$swift_syntax_files"; rm -rf "$remote_folder"; [[ -z $regeneration_copy ]] || rm -rf "$regeneration_copy"' EXIT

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

# Readies the fixture $1: clears what the last one built, and gives $1 its pins.
prepare() {
    clear_last_fixture
    pin "$1"
}

# Takes out of the shared build folder what the last fixture built.
clear_last_fixture() {
    local added path
    added=$(built_files | LC_ALL=C comm -13 "$swift_syntax_files" -) || fail "could not read the build folder."
    # A folder is listed before what it holds, so most of the paths are gone when their turn comes.
    while IFS= read -r path; do
        [[ -z $path ]] || rm -rf "$path"
    done <<< "$added"
    # Swift 6.0 follows the last fixture's build plan when it finds one, and tests that fixture again.
    rm -f "$shared_build"/*.yaml "$shared_build"/*/*/description.json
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

# Whether the fixture $1 is one to run: every one is when the call named none.
is_chosen() {
    local name
    ((${#chosen[@]})) || return 0
    for name in "${chosen[@]}"; do
        [[ $name != "$1" ]] || return 0
    done
    return 1
}

# Runs `$2...`, the check of the fixture $1, when that one is to run.
run() {
    is_chosen "$1" || return 0
    "${@:2}"
    checked+=("$1")
}

passes() {
    echo "==> $1"
    prepare "$fixtures/$1"
    tests_pass "$1" "$fixtures/$1"
}

# Runs the tests of the fixture $1, whose package is in the folder $2.
tests_pass() {
    local check
    swift_in test "$2" || fail "$1's tests failed."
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

not_swift_target() {
    echo "==> NotSwiftTarget"
    prepare "$fixtures/NotSwiftTarget"
    if swift_in build "$fixtures/NotSwiftTarget"; then
        fail "NotSwiftTarget built, but a target in C can't hold spies."
    fi
    grep -q "GenerateSpiesPlugin: 'Bridge' isn't a Swift target" "$log" ||
        fail "NotSwiftTarget failed without the plugin's message."
}

executable_target() {
    local warnings executable_outputs
    passes ExecutableTarget
    warnings=$(grep -c "GenerateSpiesPlugin: '.*' is an executable target" "$log") ||
        fail "ExecutableTarget's marked protocol gave no warning."
    if ((warnings != 1)) || ! grep -q "GenerateSpiesPlugin: 'Exporter' is an executable target" "$log"; then
        fail "ExecutableTarget should warn once, about Exporter."
    fi
    executable_outputs=$(find "$shared_build/plugins/outputs" -path "*/GenerateSpiesPlugin/Exporter*") ||
        fail "could not look through ExecutableTarget's plugin outputs."
    [[ -z $executable_outputs ]] || fail "the plugin read an executable target, Exporter."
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
    local other_spies=Catalog+UnderstudySpies.generated.swift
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
    if written "$other_spies"; then
        fail "an edit to Domain wrote the spies of Catalog again."
    fi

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

same_and_local_packages() {
    local outputs profile_spies
    passes SameAndLocalPackages
    outputs=$(find "$shared_build/plugins/outputs" -type f -path "*/GenerateSpiesPlugin/*") ||
        fail "could not look through SameAndLocalPackages' plugin outputs."
    if grep -q "/SwiftSyntax+" <<< "$outputs"; then
        fail "the plugin read a remote package's module, SwiftSyntax."
    fi
    if grep -q "/Understudy+" <<< "$outputs"; then
        fail "the plugin read Understudy itself."
    fi
    profile_spies=$(plugin_file "Profiles+UnderstudySpies.generated.swift")
    if ! grep -q "^import ProfileNames" <<< "$profile_spies"; then
        fail "the spies of Profiles should import ProfileNames, without the attribute its own file gives it."
    fi
    if grep -q "/PlainTests/" <<< "$outputs"; then
        fail "the plugin wrote files for PlainTests, which tests no module."
    fi
}

# Runs the fixture $1, which needs $2, new in Swift 6.2.
passes_from_swift_6_2() {
    if [[ $(printf '%s\n' 6.2 "$swift_version" | sort -V | head -n 1) == "6.2" ]]; then
        passes "$1"
    else
        echo "==> $1 skipped: Swift $swift_version has no $2."
    fi
}

# The fixture has no manifest of its own: the clone's address and the pins differ on every machine
# and commit, so its copy gets one here.
remote_understudy() {
    local understudy=$remote_folder/Understudy folder=$remote_folder/RemoteUnderstudy
    local release=99.0.0 swift_syntax=$pinned
    local -a pin_flags=()
    echo "==> RemoteUnderstudy"
    # The folder's name gives the package its identity. A clone by file:// also works from CI's
    # shallow, detached checkout.
    git clone --quiet --bare "file://$PWD" "$understudy" > "$log" 2>&1 || fail "could not clone this checkout."
    git -C "$understudy" update-ref "refs/tags/$release" "$(git rev-parse HEAD)" > "$log" 2>&1 ||
        fail "could not tag the commit under test."
    cp -RL "$fixtures/RemoteUnderstudy" "$folder"
    cat > "$folder/Package.swift" << MANIFEST
// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "RemoteUnderstudy",
    platforms: [.iOS(.v16), .macOS(.v13), .tvOS(.v16), .watchOS(.v9), .visionOS(.v1)],
    dependencies: [.package(url: "file://$understudy", exact: "$release")],
    targets: [
        .target(name: "Domain"),
        .testTarget(
            name: "DomainTests",
            dependencies: ["Domain", .product(name: "Understudy", package: "Understudy")],
            plugins: [.plugin(name: "GenerateSpiesPlugin", package: "Understudy")]
        ),
    ]
)
MANIFEST
    clear_last_fixture
    # The package's own pins name no Understudy, so this resolves its own, then takes the
    # swift-syntax the other fixtures use.
    if $lowest; then
        swift_syntax=$floor
    fi
    swift package resolve --package-path "$folder" --scratch-path "$shared_build" > "$log" 2>&1 ||
        fail "RemoteUnderstudy didn't resolve."
    swift package resolve --package-path "$folder" --scratch-path "$shared_build" \
        swift-syntax --version "$swift_syntax" > "$log" 2>&1 ||
        fail "RemoteUnderstudy didn't resolve swift-syntax $swift_syntax."
    tests_pass RemoteUnderstudy "$folder"
}

build_swift_syntax
run SameAndLocalPackages same_and_local_packages
run PlatformOnlyProtocol passes PlatformOnlyProtocol
run SharedTestSupport passes SharedTestSupport
run EarlierPluginSpy passes EarlierPluginSpy
run RestaurantTutorial passes RestaurantTutorial
run Swift5ModeTests passes Swift5ModeTests
run MainActorTests passes_from_swift_6_2 MainActorTests "default isolation"
run ApproachableConcurrencyTests passes_from_swift_6_2 ApproachableConcurrencyTests "Approachable Concurrency"
run MissingUnderstudy missing_understudy
run NotSwiftTarget not_swift_target
run ExecutableTarget executable_target
run Regeneration regeneration
run RemoteUnderstudy remote_understudy
for folder in "$fixtures"/*/; do
    name=$(basename "$folder")
    [[ $folder != "$regeneration_copy/" ]] || continue
    if is_chosen "$name" && [[ " ${checked[*]-} " != *" $name "* ]]; then
        fail "nothing checks the fixture $name."
    fi
done
echo "Every spy plugin fixture asked for passed on Swift $swift_version."
