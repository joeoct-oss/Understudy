#!/usr/bin/env bash
#
#  lint.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' swift/ folder, and each Swift
# repository holds an unchanged copy at scripts/lint.sh, so change it only in
# engineering-standards.
#
# Checks every Swift file against the organization's shared Swift style rules with the two tools
# that enforce them, as each rule's owner tag says: swift-format (.swift-format) for layout, and
# SwiftLint (.swiftlint.yml) for the rest, with comments there naming the rule each setting
# enforces. .swift-format is JSON and can't hold comments, so this header stands for it. Any
# finding of either tool fails, with one exception: swift-format always writes empty braces as
# `{}`, and the shared rules ask for `{ }` (Layout, "Empty braces have one space inside"), so its
# "remove 1 space" finding at the space inside `{ }` is dropped. SwiftLint's `empty_braces_spaced`
# rule catches `{}` instead.
# Where the repository keeps a SwiftLint baseline, .swiftlint-baseline.json, the findings it
# records are left out, as SwiftLint's --baseline does; a new finding still fails.
# The SwiftLint part also runs scripts/check-stored-defaults.py, which finds a stored instance
# property with a default value: SwiftLint's regular expressions can't tell a property from a
# local variable. It reads the files SwiftLint reads and has no baseline, so any finding fails.
# Every tracked shell script is checked by shfmt against the layout in .editorconfig; any change
# it would make fails, with the diff. shfmt gets no layout flag, so that it reads that file.
# Runs in the cloud while working, and in CI's fast checks. scripts/format.sh fixes what the
# tools can fix.
#
# CI runs the three parts apart: swift-format in the pinned Swift image, and SwiftLint and shfmt
# on the runner host, because the Linux SwiftLint needs libxml2.so.2, which that image doesn't
# ship, and finds the host toolchain's SourceKit there.
#
# Usage: scripts/lint.sh [--swift-format-only | --swiftlint-only | --shfmt-only]

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1
# shellcheck source=lint-tools.sh source-path=SCRIPTDIR
source scripts/lint-tools.sh

part=all
case "${1:-}" in
    --swift-format-only) part=swift-format ;;
    --swiftlint-only) part=swiftlint ;;
    --shfmt-only) part=shfmt ;;
    "") ;;
    *)
        echo "usage: scripts/lint.sh [--swift-format-only | --swiftlint-only | --shfmt-only]" >&2
        exit 2
        ;;
esac

failed=0

if [[ "$part" == all || "$part" == swift-format ]]; then
    check_swift_format
    echo "==> swift format lint"
    # Strict findings exit non-zero too, so only a failure that prints nothing is a failure here.
    format_status=0
    findings="$(swift format lint --strict --recursive --parallel "${LINT_PATHS[@]}" 2>&1)" ||
        format_status=$?
    if [[ "$format_status" -ne 0 && -z "$findings" ]]; then
        echo "error: swift format exited with status $format_status and printed nothing." >&2
        failed=1
    fi
    # Keeps every finding except "remove 1 space" at the space inside `{ }`. Bash only, since CI
    # runs this script in the Swift image, which has no Python or Perl.
    remaining=""
    while IFS= read -r finding; do
        if [[ "$finding" == *"[Spacing] remove 1 space"* ]]; then
            IFS=: read -r path line column _ <<< "$finding"
            if [[ -f "$path" && "$line" =~ ^[0-9]+$ && "$column" =~ ^[0-9]+$ && "$column" -ge 2 ]]; then
                text="$(sed -n "${line}p" "$path")"
                # swift-format counts columns in bytes, so slice bytes too.
                snippet="$(
                    LC_ALL=C
                    printf '%s' "${text:column-2:3}"
                )"
                if [[ "$snippet" == "{ }" ]]; then
                    continue
                fi
            fi
        fi
        remaining+="$finding"$'\n'
    done <<< "$findings"
    remaining="${remaining%$'\n'}"
    remaining="${remaining#$'\n'}"
    if [[ -n "$remaining" ]]; then
        echo "$remaining" >&2
        failed=1
    fi

fi

if [[ "$part" == all || "$part" == swiftlint ]]; then
    find_swiftlint
    echo "==> swiftlint lint"
    baseline=()
    if [[ -f .swiftlint-baseline.json ]]; then
        baseline=(--baseline .swiftlint-baseline.json)
    fi
    # Spelled so that an empty list expands to nothing under set -u in the Mac's bash 3.2.
    output="$("$SWIFTLINT" lint --strict --quiet ${baseline[@]+"${baseline[@]}"} 2>&1)" || failed=1
    if [[ -n "$output" ]]; then
        echo "$output" >&2
    fi
    # Without SourceKit, SwiftLint skips the custom rules with only a warning.
    if grep -q "requires SourceKit" <<< "$output"; then
        echo "error: SwiftLint can't reach SourceKit; put a Swift toolchain's swift on the PATH." >&2
        failed=1
    fi
    echo "==> stored property defaults"
    python3 -I scripts/check-stored-defaults.py || failed=1
fi

if [[ "$part" == all || "$part" == shfmt ]]; then
    find_shfmt
    echo "==> shfmt --diff"
    # No layout flag, so that shfmt reads .editorconfig. It exits non-zero on a diff or a parse error.
    scripts=()
    while IFS= read -r script; do
        scripts+=("$script")
    done < <(shell_files)
    if [[ "${#scripts[@]}" -gt 0 ]]; then
        "$SHFMT" --diff -- "${scripts[@]}" || failed=1
    fi
fi

if [[ "$failed" -ne 0 ]]; then
    echo "error: lint failed. scripts/format.sh fixes the layout findings it can; .swiftlint.yml names each rule." >&2
    exit 1
fi
echo "==> Lint passed"
