#!/usr/bin/env bash
#
#  codeql-swift-scope.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/codeql-swift-scope.sh, so change it only in
# engineering-standards.
#
# Decides whether codeql-swift.yml scans the Swift, and how, and writes the answer to
# $GITHUB_OUTPUT: scan (true or false), mode (full scans on macOS; reuse uploads main's newest
# Swift result again, on Linux), in reuse mode reuse-analysis ("<analysis id> <commit>"), and the
# runner and xcode a scan uses.
# codeql-swift.yml's header says why each case is scanned or not.
# - A pull request is scanned only once "Fast checks" passed on its head (Yousef, 2026-12-05): a
#   head that fails them can't merge, so a 12 to 25 minute macOS scan of it is wasted. This waits
#   for them, on Linux, up to FAST_CHECKS_WAIT seconds, and when they fail writes scan=false and
#   fast-checks=failed, so the CodeQL Swift gate fails with that reason. Fast checks that never
#   report in that time don't hold the scan back. Re-running Fast checks alone doesn't re-run this
#   scan: push a fix, or re-run this workflow too.
# - A pull request whose head passed is always given a Swift result. It reuses main's newest one
#   only when it touches no Swift the scan reads and the Swift is the same at that result's commit
#   and at its base, compared both ways, since main may have moved past the base since that result.
# - When main's newest result isn't from the same Swift but a run of this workflow on main is still
#   scanning Swift that is the same as the base's, the pull request waits for that run, up to
#   MAIN_SCAN_WAIT seconds, and reuses its result rather than starting a second macOS scan of the
#   same Swift (Yousef, 2026-12-05).
# - A push to main is scanned when it touches the Swift.
# - The nightly run on main is skipped when main's newest Swift result is from main's current
#   commit. Every other run scans.
# - The Swift the scan reads is every path the repository's .github/codeql-swift.toml matches with
#   swift_paths, an extended regular expression, except those its ignored_paths matches, such as
#   the DocC catalogs, in which SwiftPM compiles nothing, so a change to them alone reuses main's
#   result (engineering-standards#78). ignored_paths may be left out. A pull request is judged by
#   the file at its base, read through the API, so a change to the file never decides its own
#   scan. Settings that can't be read, or a pattern grep can't read, mean the Swift is scanned.
# - The same file names the scan's runner and xcode. They are read from the run's own commit, so a
#   pull request that changes them is scanned, with its own. Only a GitHub-hosted macOS runner with
#   no larger size and an Xcode in /Applications are taken; without them nothing can be scanned, so
#   the run fails.
# - A file counts by its path or, for a renamed file, its old path. A list of changed files that
#   can't be read, or that GitHub cuts at 300 files, counts as touching the Swift, and so does a
#   newest Swift result that can't be read: when in doubt, the Swift is scanned.
#
# Usage: GH_TOKEN=<token> GH_REPO=<owner/repo> EVENT=<event name> REF=<ref of the run> \
#        GITHUB_SHA=<commit> GITHUB_OUTPUT=<file> [PR_BASE=<sha> PR_HEAD=<sha>] \
#        [PUSH_BEFORE=<sha>] [FAST_CHECKS_WAIT=<seconds, 1200>] [MAIN_SCAN_WAIT=<seconds, 2400>] \
#        [POLL_SECONDS=<seconds, 30>] scripts/codeql-swift-scope.sh
# It reads .github/codeql-swift.toml from the repository's root, or a pull request's base, with
# Python 3.11 or later.

set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
settings_path=".github/codeql-swift.toml"
swift_paths=""
ignored_paths=""
# The runner and the Xcode of this run's commit and of a pull request's base, as read_machine prints.
machine=""
base_machine=""
# What jq prints instead of the changed files when GitHub cut the list.
too_many="(too many changed files to list)"

# Prints the settings file $1's swift_paths on one line and its ignored_paths, or an empty line,
# on the next, and fails when the file can't be read or has no swift_paths.
read_swift_paths() {
    python3 -I - "$1" << 'PYTHON'
import sys
import tomllib

path = sys.argv[1]
try:
    with open(path, "rb") as handle:
        settings = tomllib.load(handle)
except (OSError, tomllib.TOMLDecodeError) as error:
    sys.exit(f"{path} can't be read: {error}")
swift = settings.get("swift_paths")
ignored = settings.get("ignored_paths", "")
if not isinstance(swift, str) or not swift.strip() or not isinstance(ignored, str):
    sys.exit(f"{path} needs swift_paths, and ignored_paths if any, as regular expressions")
if "\n" in swift or "\n" in ignored:
    sys.exit(f"{path}: swift_paths and ignored_paths are each one line")
print(swift)
print(ignored)
PYTHON
}

# Prints the settings file $1's runner and xcode on one line, and fails when it names no runner and
# Xcode a scan may use.
read_machine() {
    python3 -I - "$1" << 'PYTHON'
import re
import sys
import tomllib

path = sys.argv[1]
try:
    with open(path, "rb") as handle:
        settings = tomllib.load(handle)
except (OSError, tomllib.TOMLDecodeError) as error:
    sys.exit(f"{path} can't be read: {error}")
runner, xcode = str(settings.get("runner")), str(settings.get("xcode"))
if not re.fullmatch(r"macos-\d+", runner):
    sys.exit(f"{path} needs runner, a macOS runner of GitHub's such as macos-26")
if not re.fullmatch(r"/Applications/Xcode[\w.-]*\.app", xcode):
    sys.exit(f"{path} needs xcode, such as /Applications/Xcode_26.6.app")
print(runner, xcode)
PYTHON
}

# Sets swift_paths and ignored_paths from the settings file $1, named $2 in messages. Fails,
# with a warning, when the file can't be read or grep can't read a pattern, so the caller scans.
load_scope() {
    local file="$1" name="$2" settings pattern status
    if ! settings=$(read_swift_paths "$file"); then
        echo "::warning::$name couldn't be read, so the Swift is scanned."
        return 1
    fi
    {
        IFS= read -r swift_paths
        IFS= read -r ignored_paths || true
    } <<< "$settings"
    for pattern in "$swift_paths" "$ignored_paths"; do
        [[ -n "$pattern" ]] || continue
        status=0
        grep --extended-regexp -- "$pattern" < /dev/null > /dev/null || status=$?
        if ((status > 1)); then
            echo "::warning::$name: grep can't read $pattern as an extended regular expression, so the Swift is scanned."
            return 1
        fi
    done
}

# Loads the scope from the settings file at the pull request's base, not its own, which may
# change it, and sets base_machine, empty when the base names none. Fails when the base has no such
# file, as before it was added, so the caller scans.
load_base_scope() {
    local base_file
    base_file=$(mktemp)
    if ! gh api -H "Accept: application/vnd.github.raw+json" \
        "repos/$GH_REPO/contents/$settings_path?ref=$PR_BASE" > "$base_file"; then
        rm -f -- "$base_file"
        echo "::warning::The base ${PR_BASE:0:7} has no $settings_path that can be read, so the Swift is scanned."
        return 1
    fi
    local loaded=0
    load_scope "$base_file" "$settings_path at ${PR_BASE:0:7}" || loaded=$?
    base_machine=$(read_machine "$base_file" 2> /dev/null) || base_machine=""
    rm -f -- "$base_file"
    return "$loaded"
}

output() {
    echo "$1" >> "$GITHUB_OUTPUT"
}

# Prints the files the commits from $1 to $2 change, with a renamed file's old path too, or
# $too_many when GitHub cut the list. Fails when they can't be listed.
changed_files() {
    gh api "repos/$GH_REPO/compare/$1...$2" \
        --jq "if (.files | length) >= 300 then \"$too_many\" else .files[] | .filename, (.previous_filename // empty) end"
}

# Whether the pull request changes the runner or the Xcode its scan uses. Main may have moved on
# from its base, so a difference counts only when the pull request touches the file.
changes_machine() {
    local files
    [[ "$machine" != "$base_machine" ]] || return 1
    if ! files=$(changed_files "$PR_BASE" "$PR_HEAD"); then
        echo "The changed files couldn't be listed, so the Swift is scanned."
        return 0
    fi
    grep --fixed-strings --line-regexp -- "$settings_path" <<< "$files" || return 1
    echo "It changes the runner or the Xcode, so the Swift is scanned with its own."
}

# Whether the commits from $1 to $2 touch the Swift the scan reads: the paths swift_paths matches
# and ignored_paths doesn't. The matching paths are printed, so the log shows why.
touches_swift() {
    local files
    if ! files=$(changed_files "$1" "$2"); then
        echo "The changed files couldn't be listed, so the Swift is scanned."
        return 0
    fi
    if [[ "$files" == "$too_many" ]]; then
        echo "$too_many, so the Swift is scanned."
        return 0
    fi
    if [[ -z "$ignored_paths" ]]; then
        grep --extended-regexp -- "$swift_paths" <<< "$files"
        return
    fi
    grep --extended-regexp -- "$swift_paths" <<< "$files" |
        grep --extended-regexp --invert-match -- "$ignored_paths"
}

# GitHub Actions' app, so a check run another app names the same can't stand in for "Fast checks".
actions_app_id=15368
poll_seconds="${POLL_SECONDS:-30}"

# Waits for "Fast checks" on the pull request's head. Fails only when they finished without
# passing; a read that fails is tried again on the next poll.
fast_checks_passed() {
    local deadline=$((SECONDS + ${FAST_CHECKS_WAIT:-1200})) conclusion
    while ((SECONDS < deadline)); do
        conclusion=$(gh api -X GET "repos/$GH_REPO/commits/$PR_HEAD/check-runs" \
            -f check_name="Fast checks" -f filter=latest -F app_id="$actions_app_id" \
            --jq '[.check_runs[] | .conclusion // "pending"] | first // "missing"') || conclusion="unread"
        case "$conclusion" in
            success | neutral | skipped) return 0 ;;
            pending | missing | unread) sleep "$poll_seconds" ;;
            *)
                echo "Fast checks ended $conclusion on ${PR_HEAD:0:7}, so the Swift isn't scanned."
                return 1
                ;;
        esac
    done
    echo "Fast checks didn't finish on ${PR_HEAD:0:7} in time, so the Swift is scanned anyway."
}

# Whether main's newest Swift result stands for the pull request: the Swift is the same at its
# commit and at the base. Sets result to "<analysis id> <commit>".
main_result_holds() {
    if ! result=$("$script_dir/main-swift-result.sh") || [[ -z "$result" ]]; then
        echo "Main's newest Swift result couldn't be read."
        return 1
    fi
    local commit=${result#* }
    if touches_swift "$commit" "$PR_BASE" || touches_swift "$PR_BASE" "$commit"; then
        echo "The Swift differs between main's newest Swift result, from ${commit:0:7}, and this pull request's base."
        return 1
    fi
}

# Waits for a run of this workflow on main that is still going for Swift the same as the base's.
# Fails when there is none, or when it doesn't finish in time.
waited_for_main_scan() {
    local runs run_id sha status deadline
    runs=$(gh api "repos/$GH_REPO/actions/workflows/codeql-swift.yml/runs?branch=main&per_page=20" \
        --jq '.workflow_runs[] | select(.status != "completed")
            | select(.event == "push" or .event == "schedule" or .event == "workflow_dispatch")
            | "\(.id) \(.head_sha)"') || return 1
    while read -r run_id sha; do
        [[ -n "$run_id" ]] || continue
        if touches_swift "$sha" "$PR_BASE" > /dev/null || touches_swift "$PR_BASE" "$sha" > /dev/null; then
            continue
        fi
        echo "Main's scan of ${sha:0:7} (run $run_id) holds the same Swift as this pull request's base, so this waits for it."
        deadline=$((SECONDS + ${MAIN_SCAN_WAIT:-2400}))
        while ((SECONDS < deadline)); do
            status=$(gh api "repos/$GH_REPO/actions/runs/$run_id" --jq '.status') || status="unread"
            [[ "$status" == "completed" ]] && return 0
            sleep "$poll_seconds"
        done
        echo "Main's scan didn't finish in time."
        return 1
    done <<< "$runs"
    return 1
}

if ! machine=$(read_machine "$script_dir/../$settings_path"); then
    echo "::error::$settings_path names no runner and Xcode a scan can use, so the Swift can't be scanned."
    exit 1
fi
output "runner=${machine%% *}"
output "xcode=${machine#* }"
output "mode=full"

if [[ "$EVENT" == "pull_request" ]]; then
    if ! fast_checks_passed; then
        output "scan=false"
        output "fast-checks=failed"
        exit 0
    fi
    output "scan=true"
    if ! load_base_scope || touches_swift "$PR_BASE" "$PR_HEAD" || changes_machine; then
        exit 0
    fi
    if ! main_result_holds; then
        if ! waited_for_main_scan || ! main_result_holds; then
            echo "So the Swift is scanned."
            exit 0
        fi
    fi
    echo "This pull request touches no Swift the scan reads, so it reuses main's Swift result from ${result#* }."
    output "mode=reuse"
    output "reuse-analysis=$result"
    exit 0
fi

if [[ "$EVENT" == "push" ]]; then
    if ! load_scope "$script_dir/../$settings_path" "$settings_path" ||
        touches_swift "$PUSH_BEFORE" "$GITHUB_SHA"; then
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
