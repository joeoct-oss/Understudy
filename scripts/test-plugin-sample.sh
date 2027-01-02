#!/usr/bin/env bash
#
#  test-plugin-sample.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Builds and tests the spy plugin's sample app, PluginSample/, with Xcode, on a Mac:
# - its tests pass. They use the spies GenerateSpiesPlugin writes for protocols in the app, two
#   frameworks and a local package, so they build only when the plugin finds all four. One framework
#   is linked for macOS only, so the iPhone app's tests build only when its spies stay out of them.
# - the built app and its framework hold no Understudy code, so only the test target depends on it.
# It runs the app one of two ways:
# - macos, the default: a Mac app, with Understudy as the local package in this checkout.
# - ios: an iPhone app on the simulator whose id follows, with the same local package.
# The sample gets the package's own pins, Package.resolved. The Apple platform checks run it
# (.github/workflows/apple.yml), on the Xcode that DEVELOPER_DIR names.
#
# Usage: scripts/test-plugin-sample.sh [macos | ios <simulator id>]

set -euo pipefail
cd "$(dirname "$0")/.."

usage="usage: $0 [macos | ios <simulator id>]"
work_folder=$(mktemp -d)
trap 'rm -rf "${work_folder:?}"' EXIT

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

way=${1:-macos}
destination="platform=macOS,arch=$(uname -m)"
products=Debug
case "$way" in
    macos) ;;
    ios)
        destination="id=${2:?$usage}"
        products=Debug-iphonesimulator
        ;;
    *)
        echo "$usage" >&2
        exit 2
        ;;
esac

project=PluginSample/PluginSample.xcodeproj
pins_folder=$project/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins_folder"
cp Package.resolved "$pins_folder/"
xcodebuild -version
# The sample reads Understudy as a local package, whose plugin needs no trust; its macros do.
xcodebuild test \
    -project "$project" \
    -scheme SampleApp \
    -destination "$destination" \
    -derivedDataPath "$work_folder/build" \
    -skipMacroValidation \
    -onlyUsePackageVersionsFromResolvedFile

# A Mac app keeps its parts in Contents, and its executables in a folder of their own.
app=$work_folder/build/Build/Products/$products/SampleApp.app
tests=$app/PlugIns/SampleAppTests.xctest
binaries=("$app/SampleApp" "$app"/*.dylib)
if [[ $way != ios ]]; then
    app=$app/Contents
    tests=$app/PlugIns/SampleAppTests.xctest/Contents/MacOS
    binaries=("$app"/MacOS/*)
fi
# The test bundle does use Understudy, which proves the search below can see it.
has_understudy "$tests/SampleAppTests" ||
    fail "the test bundle shows no Understudy symbol, so the check on the app would prove nothing."
# Xcode can put a debug build's code in a library beside the app's executable.
for binary in "${binaries[@]}" "$app/Frameworks/Account.framework/Account"; do
    if has_understudy "$binary"; then
        fail "$binary holds Understudy code, but only the test target may."
    fi
done
echo "The spy plugin's sample app passed ($way)."
