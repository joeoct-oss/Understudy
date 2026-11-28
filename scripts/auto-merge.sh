#!/usr/bin/env bash
#
#  auto-merge.sh
#  Understudy
#
#  Created by Yousef Mohamed youseef.elserwey@gmail.com.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Lets pull requests into main merge on their own once every required check and review passes
# (Yousef, 2026-11-28). The Auto-merge workflow runs it; this file is the one home for which
# pull requests merge on their own and how they stay up to date.
#
# "set" turns GitHub auto-merge on or off for one pull request:
# - On for a pull request from a branch of this repo, opened by a member or collaborator, that is
#   ready for review and has no "hold" label. Outsiders never get it: the workflow doesn't run
#   this for a fork, and an author with any other association is left for Yousef.
# - A Dependabot pull request gets it only for a patch or minor update, as fetch-metadata reads
#   it. A major update, or one it couldn't read, waits for Yousef.
# - Off when none of that holds and it was on, so a draft, a "hold" label or a new major update
#   stops a merge that was set up earlier.
# - It merges the way the description's "Merge method" section asks: a merge commit when its
#   first line of text starts with "Merge commit", a squash otherwise (Dependabot's pull requests
#   have no such section). No commit message is passed, so GitHub builds its own default.
# Then it runs "update".
#
# "update" brings every open pull request into main that is set to auto-merge, and is behind
# main, up to date with it (the "Protect main" ruleset merges only up-to-date branches). GitHub
# makes the merge commit, so it is Verified, and its checks run again on the latest main. One that
# can't be updated, most often for a merge conflict, gets a warning and the rest still go.
#
# Every write uses GH_TOKEN, Yousef's own token: a merge or a push made with the workflow's own
# token would start no workflows, so main's push checks and the updated branch's checks would
# never run.
#
# Usage: scripts/auto-merge.sh set     reads PULL_REQUEST_NUMBER, AUTHOR, DRAFT, HOLD,
#                                      AUTO_MERGE_ON and, for Dependabot, UPDATE_TYPE
#        scripts/auto-merge.sh update
# Environment: GITHUB_REPOSITORY (owner/name), GH_TOKEN, GITHUB_STEP_SUMMARY (optional)

set -euo pipefail

repo="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be owner/name}"
: "${GH_TOKEN:?GH_TOKEN must be set}"
base_branch="main"
summary_file="${GITHUB_STEP_SUMMARY:-/dev/stdout}"

note() {
    echo "$1"
    echo "- $1" >> "$summary_file"
}

wants_auto_merge() {
    if [[ "$DRAFT" == "true" ]]; then
        reason="it is a draft"
        return 1
    fi
    if [[ "$HOLD" == "true" ]]; then
        reason="it has the hold label"
        return 1
    fi
    if [[ "$AUTHOR" == "dependabot[bot]" ]]; then
        case "${UPDATE_TYPE:-}" in
            version-update:semver-patch | version-update:semver-minor)
                reason="Dependabot ${UPDATE_TYPE#version-update:semver-} update"
                return 0 ;;
            "")
                reason="Dependabot update whose kind couldn't be read, left for Yousef"
                return 1 ;;
            *)
                reason="Dependabot ${UPDATE_TYPE#version-update:semver-} update, left for Yousef"
                return 1 ;;
        esac
    fi
    case "$AUTHOR_ASSOCIATION" in
        OWNER | MEMBER | COLLABORATOR) ;;
        *)
            reason="its author isn't a member or collaborator of this repo"
            return 1 ;;
    esac
    reason="ready for review"
    return 0
}

# Prints the gh flag for the merge method the description names: the first line of text under
# "## Merge method", leaving out the template's HTML comments.
merge_method_flag() {
    local first_line
    first_line=$(awk '
        /^## / { in_section = ($0 ~ /^## Merge method[[:space:]]*$/); next }
        !in_section { next }
        /<!--/ { in_comment = 1 }
        in_comment { if (/-->/) { in_comment = 0 }; next }
        NF { print; exit }
    ' <<< "${BODY:-}")
    if [[ "$(tr '[:upper:]' '[:lower:]' <<< "$first_line")" == "merge commit"* ]]; then
        echo "--merge"
    else
        echo "--squash"
    fi
}

set_auto_merge() {
    local number="${PULL_REQUEST_NUMBER:?PULL_REQUEST_NUMBER must be set}"
    : "${AUTHOR:?AUTHOR must be set}" "${DRAFT:?DRAFT must be set}" "${HOLD:?HOLD must be set}"
    : "${AUTO_MERGE_ON:?AUTO_MERGE_ON must be set}"
    : "${AUTHOR_ASSOCIATION:?AUTHOR_ASSOCIATION must be set}"
    local url="https://github.com/$repo/pull/$number"
    if wants_auto_merge; then
        local method_flag
        method_flag=$(merge_method_flag)
        if gh pr merge --auto "$method_flag" "$url"; then
            note "#$number: auto-merge on, $method_flag ($reason)."
        elif [[ "$(gh api "repos/$repo/pulls/$number" --jq '.mergeable_state')" == "clean" ]]; then
            # GitHub won't set auto-merge on a pull request that can already merge, as after a
            # "hold" label comes off once the checks have passed. Merging it now is the same.
            gh pr merge "$method_flag" "$url"
            note "#$number: merged with $method_flag, since it could already merge ($reason)."
        else
            return 1
        fi
    elif [[ "$AUTO_MERGE_ON" == "true" ]]; then
        gh pr merge --disable-auto "$url"
        note "#$number: auto-merge off ($reason)."
    else
        note "#$number: auto-merge stays off ($reason)."
    fi
}

update_behind_branches() {
    local base_sha pull_requests number head_sha behind_by
    base_sha=$(gh api "repos/$repo/branches/$base_branch" --jq '.commit.sha')
    pull_requests=$(gh api --paginate \
        "repos/$repo/pulls?state=open&base=$base_branch&per_page=100" \
        --jq '.[] | select(.auto_merge != null) | "\(.number) \(.head.sha)"')
    while read -r number head_sha; do
        [[ -n "$number" ]] || continue
        behind_by=$(gh api "repos/$repo/compare/$base_sha...$head_sha" --jq '.behind_by')
        if (( behind_by > 0 )); then
            if gh api --method PUT "repos/$repo/pulls/$number/update-branch" \
                -f expected_head_sha="$head_sha" --silent; then
                note "#$number: brought up to date with $base_branch ($behind_by commits behind)."
            else
                # Most often a merge conflict, which someone has to resolve; Dependabot resolves
                # its own by rebasing. The other pull requests still get their turn.
                echo "::warning::#$number couldn't be brought up to date with $base_branch."
                note "#$number: couldn't be brought up to date with $base_branch, see the log."
            fi
        else
            note "#$number: already up to date with $base_branch."
        fi
    done <<< "$pull_requests"
}

case "${1:-}" in
    set)
        set_auto_merge
        update_behind_branches ;;
    update)
        update_behind_branches ;;
    *)
        echo "Usage: scripts/auto-merge.sh set|update" >&2
        exit 2 ;;
esac
