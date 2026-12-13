#!/usr/bin/env bash
#
#  format.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' swift/ folder, and each Swift
# repository holds an unchanged copy at scripts/format.sh, so change it only in
# engineering-standards.
#
# Fixes what the lint tools can fix, before a commit, by the organization's shared Swift style
# rules: `swift format` rewrites the layout (.swift-format), then scripts/fix-swift-style.py, an
# unchanged copy of the organization's shared fixer that takes SwiftLint from $SWIFTLINT, makes
# the fixes neither tool can make, at the places SwiftLint's rules report, so strings are never
# touched: `{}` back to `{ }`, end-of-line comments moved above their code, and the blank lines
# between members. The fixer's own header says which comments it leaves for a person to move.
# Then `swiftlint lint --fix` applies SwiftLint's own fixes. Last, shfmt rewrites every tracked
# shell script to the layout in .editorconfig, with no layout flag so that it reads that file. Run
# scripts/lint.sh afterwards for what is left to fix by hand. The tools are the versions pinned
# in .mise.toml; scripts/bootstrap.sh installs them.
#
# Usage: scripts/format.sh

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
# shellcheck source=lint-tools.sh source-path=SCRIPTDIR
source scripts/lint-tools.sh

find_swiftlint
check_swift_format
find_shfmt

echo "==> swift format format"
swift format format --in-place --recursive --parallel "${LINT_PATHS[@]}"

echo "==> Fixes neither tool makes"
SWIFTLINT="$SWIFTLINT" python3 -I scripts/fix-swift-style.py

echo "==> swiftlint lint --fix"
"$SWIFTLINT" lint --fix --quiet

echo "==> shfmt --write"
scripts=()
while IFS= read -r script; do
    scripts+=("$script")
done < <(shell_files)
if [[ "${#scripts[@]}" -gt 0 ]]; then
    "$SHFMT" --write -- "${scripts[@]}"
fi
