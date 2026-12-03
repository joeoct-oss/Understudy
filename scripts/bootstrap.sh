#!/usr/bin/env bash
#
#  bootstrap.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# Installs the developer tools at the versions pinned in .mise.toml. With mise on the PATH (the
# Mac), it runs `mise install`, which asks once whether to trust this checkout's .mise.toml; the
# answer is yours, and `mise trust --untrust .mise.toml` takes it back. Without mise on Linux
# (CI's runners and cloud sessions, where mise's servers may be out of reach), it installs the
# pinned SwiftLint release from GitHub into .tools/, with its sha256 checked, through
# scripts/lint-tools.sh. Either way, shfmt is the pinned release in .tools/, checked the same way.
# swift-format needs no install: it ships with the Swift toolchain as `swift format`.
#
# Usage: scripts/bootstrap.sh

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
# shellcheck source=scripts/lint-tools.sh
source scripts/lint-tools.sh

if command -v mise > /dev/null 2>&1; then
    echo "==> mise install"
    mise install
elif [[ "$(uname -s)" != "Linux" ]]; then
    echo "error: mise is not installed. Run 'brew install mise', then scripts/bootstrap.sh again." >&2
    exit 1
fi

find_swiftlint
find_shfmt
echo "==> SwiftLint $SWIFTLINT_VERSION is $SWIFTLINT, shfmt $SHFMT_VERSION is $SHFMT"
