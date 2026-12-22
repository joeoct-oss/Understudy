#!/usr/bin/env bash
#
#  test-plugin-sample.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Builds and tests the spy plugin's sample app, PluginSample/, with Xcode, on a Mac:
# - its tests pass. They use the spies GenerateSpiesPlugin writes for protocols in the app, a
#   framework and a local package, so they build only when the plugin finds all three.
# - the built app and its framework hold no Understudy code, so only the test target depends on it.
# The sample gets the package's own pins, Package.resolved. The Apple platform checks run it
# (.github/workflows/apple.yml), on the Xcode that DEVELOPER_DIR names.
#
# Usage: scripts/test-plugin-sample.sh

set -euo pipefail
cd "$(dirname "$0")/.."

project=PluginSample/PluginSample.xcodeproj
pins_folder=$project/project.xcworkspace/xcshareddata/swiftpm
build_folder=$(mktemp -d)
trap 'rm -rf "${build_folder:?}"' EXIT

fail() {
    echo "error: $1" >&2
    exit 1
}

# Whether the binary $1 defines or uses a symbol of the Understudy module, whose mangled names
# hold "10Understudy", its length and name.
has_understudy() {
    local symbols
    symbols=$(nm "$1") || fail "could not read the symbols of $1."
    grep -q "10Understudy" <<< "$symbols"
}

mkdir -p "$pins_folder"
cp Package.resolved "$pins_folder/"
xcodebuild -version
# The sample reads Understudy as a local package, whose plugin needs no trust; its macros do.
xcodebuild test \
    -project "$project" \
    -scheme SampleApp \
    -destination "platform=macOS,arch=$(uname -m)" \
    -derivedDataPath "$build_folder" \
    -skipMacroValidation \
    -onlyUsePackageVersionsFromResolvedFile

app=$build_folder/Build/Products/Debug/SampleApp.app/Contents
# The test bundle does use Understudy, which proves the search below can see it.
has_understudy "$app/PlugIns/SampleAppTests.xctest/Contents/MacOS/SampleAppTests" ||
    fail "the test bundle shows no Understudy symbol, so the check on the app would prove nothing."
# Xcode can put a debug build's code in a library beside the app's executable.
for binary in "$app"/MacOS/* "$app/Frameworks/Account.framework/Account"; do
    if has_understudy "$binary"; then
        fail "$binary holds Understudy code, but only the test target may."
    fi
done
echo "The spy plugin's sample app passed."
