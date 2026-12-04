#!/usr/bin/env bash
#
#  bootstrap.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' swift/ folder, and each Swift
# repository holds an unchanged copy at scripts/bootstrap.sh, so change it only in
# engineering-standards.
#
# Installs the developer tools at the versions pinned in .mise.toml. On a Mac, it runs
# `mise install`, which installs every tool .mise.toml pins for macOS and asks once whether to
# trust this checkout's .mise.toml; the answer is yours, and `mise trust --untrust .mise.toml`
# takes it back. On Linux (CI's runners and cloud
# sessions, where mise's servers may be out of reach), it installs the pinned SwiftLint release
# from GitHub into .tools/, with its sha256 checked, through scripts/lint-tools.sh. Either way,
# shfmt is the pinned release in .tools/, checked the same way.
# swift-format needs no install: it ships with the Swift toolchain as `swift format`.
#
# Usage: scripts/bootstrap.sh

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
# shellcheck source=lint-tools.sh source-path=SCRIPTDIR
source scripts/lint-tools.sh

if [[ "$(uname -s)" == "Darwin" ]]; then
    if ! command -v mise > /dev/null 2>&1; then
        echo "error: mise is not installed. Run 'brew install mise', then scripts/bootstrap.sh again." >&2
        exit 1
    fi
    echo "==> mise install"
    mise install
fi

find_swiftlint
find_shfmt
echo "==> SwiftLint $SWIFTLINT_VERSION is $SWIFTLINT, shfmt $SHFMT_VERSION is $SHFMT"
