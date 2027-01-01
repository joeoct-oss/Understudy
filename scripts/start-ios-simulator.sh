#!/usr/bin/env bash
#
#  start-ios-simulator.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2027 Yousef Mohamed. MIT License.
#

# Starts the first available iPhone simulator of the newest iOS the Mac has, waits until it has
# booted, and prints its id. What else it says goes to standard error. Tests that start while the
# simulator is still booting share the machine with it, and the whole run once stood still for up
# to 47 seconds. The iOS simulator jobs of the Apple platform checks run it
# (.github/workflows/apple.yml), on the Xcode that DEVELOPER_DIR names.
#
# Usage: scripts/start-ios-simulator.sh

set -euo pipefail

# A runtime's version comes from the runtimes' own list: its id can name a phone instead, such as
# `iOS-iPhone19-…`, which sorts after a plain one of the same version.
device=$(xcrun simctl list --json | python3 -I -c '
import json
import sys

simulators = json.load(sys.stdin)
ios = [runtime for runtime in simulators["runtimes"] if ".iOS-" in runtime["identifier"] and runtime["isAvailable"]]
for runtime in ios:
    print(runtime["version"], runtime["identifier"], file=sys.stderr)


def newest_and_plain(runtime):
    is_plain = runtime["identifier"].rsplit(".iOS-", 1)[1].replace("-", "").isdigit()
    return [int(part) for part in runtime["version"].split(".")], is_plain


ios.sort(key=newest_and_plain, reverse=True)
devices = [device for runtime in ios for device in simulators["devices"].get(runtime["identifier"], [])]
phones = [device for device in devices if device["isAvailable"] and device["name"].startswith("iPhone")]
print(phones[0]["udid"] if phones else "")
')
if [[ -z "$device" ]]; then
    echo "::error::The runner has no available iPhone simulator." >&2
    exit 1
fi
xcrun simctl list devices | grep "$device" >&2
xcrun simctl bootstatus "$device" -b >&2
echo "$device"
