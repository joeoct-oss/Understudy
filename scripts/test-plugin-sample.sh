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
# It runs the app one of three ways:
# - macos, the default: a Mac app, with Understudy as the local package in this checkout.
# - ios: an iPhone app on the simulator whose id follows, with the same local package.
# - remote: a Mac app in a copy of the project that takes Understudy from GitHub, at the commit
#   checked out here, so the plugin is the one of a remote package. The commit must be on GitHub.
# The sample gets the package's own pins, Package.resolved. The Apple platform checks run it
# (.github/workflows/apple.yml), on the Xcode that DEVELOPER_DIR names.
#
# Usage: scripts/test-plugin-sample.sh [macos | ios <simulator id> | remote]

set -euo pipefail
cd "$(dirname "$0")/.."

usage="usage: $0 [macos | ios <simulator id> | remote]"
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

# Makes the project in the folder $1 take Understudy from GitHub at the checked-out commit, and
# pins that commit beside the package's own pins.
use_remote_understudy() {
    python3 -I - "$1" "$(git rev-parse HEAD)" "https://github.com/${GITHUB_REPOSITORY:-joeoct-oss/Understudy}" << 'PYTHON'
import json
import pathlib
import re
import sys

folder, commit, address = sys.argv[1:]
project = pathlib.Path(folder, "PluginSample.xcodeproj")
file = project / "project.pbxproj"
text = file.read_text(encoding="utf-8")
local = re.search(r'(\w{24}) /\* XCLocalSwiftPackageReference "\.\." \*/ = \{.*?\};\n', text, re.DOTALL)
if local is None:
    sys.exit("error: the project no longer takes Understudy from the folder above it.")
remote = (
    f"{local[1]} = {{isa = XCRemoteSwiftPackageReference; repositoryURL = \"{address}\"; "
    f"requirement = {{kind = revision; revision = {commit}; }}; }};\n"
)
text = text.replace(local[0], remote)
# Xcode finds a remote package's product by the package it names.
for product in ("Understudy", '"plugin:GenerateSpiesPlugin"'):
    text, count = re.subn(f"(productName = {product};)", f"package = {local[1]}; \\1", text)
    if count == 0:
        sys.exit(f"error: the project no longer uses {product}.")
file.write_text(text, encoding="utf-8")
pins_file = project / "project.xcworkspace/xcshareddata/swiftpm/Package.resolved"
pins = json.loads(pins_file.read_text(encoding="utf-8"))
pin = {"identity": "understudy", "kind": "remoteSourceControl", "location": address, "state": {"revision": commit}}
pins["pins"].append(pin)
pins_file.write_text(json.dumps(pins), encoding="utf-8")
PYTHON
}

way=${1:-macos}
sample=PluginSample
destination="platform=macOS,arch=$(uname -m)"
products=Debug
# The sample reads Understudy as a local package, whose plugin needs no trust; its macros do.
trust=(-skipMacroValidation)
case "$way" in
    macos) ;;
    ios)
        destination="id=${2:?$usage}"
        products=Debug-iphonesimulator
        ;;
    remote)
        sample=$work_folder/PluginSample
        cp -R PluginSample "$sample"
        # A remote package's plugin needs trust too. No one can press the button on a CI machine.
        trust+=(-skipPackagePluginValidation)
        ;;
    *)
        echo "$usage" >&2
        exit 2
        ;;
esac

project=$sample/PluginSample.xcodeproj
pins_folder=$project/project.xcworkspace/xcshareddata/swiftpm
mkdir -p "$pins_folder"
cp Package.resolved "$pins_folder/"
if [[ $way == remote ]]; then
    use_remote_understudy "$sample"
fi
xcodebuild -version
xcodebuild test \
    -project "$project" \
    -scheme SampleApp \
    -destination "$destination" \
    -derivedDataPath "$work_folder/build" \
    "${trust[@]}" \
    -onlyUsePackageVersionsFromResolvedFile

# A Mac app keeps its parts in Contents, and its executables in a folder of their own.
app=$work_folder/build/Build/Products/$products/SampleApp.app
tests=$app/PlugIns/SampleAppTests.xctest
# Xcode can put a debug build's code in libraries beside the app's executable, or in none.
shopt -s nullglob
binaries=("$app/SampleApp" "$app"/*.dylib)
shopt -u nullglob
if [[ $way != ios ]]; then
    app=$app/Contents
    tests=$app/PlugIns/SampleAppTests.xctest/Contents/MacOS
    binaries=("$app"/MacOS/*)
fi
# The test bundle does use Understudy, which proves the search below can see it.
has_understudy "$tests/SampleAppTests" ||
    fail "the test bundle shows no Understudy symbol, so the check on the app would prove nothing."
for binary in "${binaries[@]}" "$app/Frameworks/Account.framework/Account"; do
    if has_understudy "$binary"; then
        fail "$binary holds Understudy code, but only the test target may."
    fi
done
echo "The spy plugin's sample app passed ($way)."
