#!/usr/bin/env bash
#
#  codeql-swift-scope.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Decides whether codeql-swift.yml scans the Swift, and how, and writes the answer to
# $GITHUB_OUTPUT: scan (true or false), mode (full scans on macOS; reuse uploads main's newest
# Swift result again, on Linux) and, in reuse mode, reuse-analysis ("<analysis id> <commit>").
# codeql-swift.yml's header says why each case is scanned or not.
# - A pull request is always given a Swift result. It reuses main's newest one only when it touches
#   no Swift the scan reads and the Swift is the same at that result's commit and at its base,
#   compared both ways, since main may have moved past the base since that result.
# - A push to main is scanned when it touches the Swift.
# - The nightly run on main is skipped when main's newest Swift result is from main's current
#   commit. Every other run scans.
# - A file counts by its path or, for a renamed file, its old path. A list of changed files that
#   can't be read, or that GitHub cuts at 300 files, counts as touching the Swift, and so does a
#   newest Swift result that can't be read: when in doubt, the Swift is scanned.
#
# Usage: GH_TOKEN=<token> GH_REPO=<owner/repo> EVENT=<event name> REF=<ref of the run> \
#        GITHUB_SHA=<commit> GITHUB_OUTPUT=<file> [PR_BASE=<sha> PR_HEAD=<sha>] \
#        [PUSH_BEFORE=<sha>] scripts/codeql-swift-scope.sh

set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)

output() {
    echo "$1" >> "$GITHUB_OUTPUT"
}

# Whether the commits from $1 to $2 touch the Swift the scan reads. The matching paths are
# printed, so the log shows why.
touches_swift() {
    local files
    if ! files=$(gh api "repos/$GH_REPO/compare/$1...$2" \
        --jq 'if (.files | length) >= 300 then "Sources/ (too many files to list)" else .files[] | .filename, (.previous_filename // empty) end'); then
        echo "The changed files couldn't be listed, so the Swift is scanned."
        return 0
    fi
    grep --extended-regexp '^(Sources/|Package\.swift$|Package\.resolved$)' <<< "$files"
}

output "mode=full"

if [[ "$EVENT" == "pull_request" ]]; then
    output "scan=true"
    if touches_swift "$PR_BASE" "$PR_HEAD"; then
        exit 0
    fi
    if ! result=$("$script_dir/main-swift-result.sh") || [[ -z "$result" ]]; then
        echo "Main's newest Swift result couldn't be read, so the Swift is scanned."
        exit 0
    fi
    commit=${result#* }
    if touches_swift "$commit" "$PR_BASE" || touches_swift "$PR_BASE" "$commit"; then
        echo "The Swift differs between main's newest Swift result, from $commit, and this pull request's base, so the Swift is scanned."
        exit 0
    fi
    echo "This pull request touches no Swift the scan reads, so it reuses main's Swift result from $commit."
    output "mode=reuse"
    output "reuse-analysis=$result"
    exit 0
fi

if [[ "$EVENT" == "push" ]]; then
    if touches_swift "$PUSH_BEFORE" "$GITHUB_SHA"; then
        output "scan=true"
    else
        echo "This push touches no Swift the scan reads, so main's last Swift result still holds."
        output "scan=false"
    fi
    exit 0
fi

if [[ "$REF" != "refs/heads/main" || "$EVENT" != "schedule" ]]; then
    echo "A $EVENT run on $REF always scans."
    output "scan=true"
    exit 0
fi

last=""
if result=$("$script_dir/main-swift-result.sh"); then
    last=${result#* }
fi
if [[ "$last" == "$GITHUB_SHA" ]]; then
    echo "Main is still at $GITHUB_SHA, which the last scan saw, so tonight's scan is skipped."
    output "scan=false"
else
    echo "Main's newest Swift result is from ${last:-no commit}, not $GITHUB_SHA, so it is scanned."
    output "scan=true"
fi
