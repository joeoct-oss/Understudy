#!/usr/bin/env bash
#
#  auto-merge.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Lets pull requests into main merge on their own once every required check and review passes
# (Yousef, 2026-11-28). The Auto-merge workflow runs it; this file is the one home for which
# pull requests merge on their own and how they stay up to date.
#
# "set" turns GitHub auto-merge on or off for one pull request:
# - On for a pull request from a branch of this repo, opened by a member or collaborator, that is
#   ready for review and has no "hold" label. Outsiders' pull requests are left exactly as they
#   are, auto-merge included: the workflow doesn't run this for a fork, and an author with any
#   other association is left for Yousef.
# - A Dependabot pull request gets it only for a patch or minor update, as fetch-metadata reads
#   it. A major update, or one it couldn't read, waits for Yousef.
# - Off when none of that holds and it was on, so a draft, a "hold" label or a new major update
#   stops a merge that was set up earlier.
# - It merges the way the description's "Merge method" section asks: a merge commit when its
#   first line of text starts with "Merge commit", a squash otherwise (Dependabot's pull requests
#   have no such section). No commit message is passed, so GitHub builds its own default.
# Then it runs "update".
#
# "update" brings every open pull request into main that is set to auto-merge, is one "set"
# manages (a branch of this repo, by Dependabot, a member or a collaborator), is not a draft
# or on hold (in case turning auto-merge off for it failed), and is behind main, up to date
# with it (the "Protect main" ruleset merges only up-to-date branches). GitHub
# makes the merge commit, so it is Verified, and its checks run again on the latest main. One that
# can't be updated, most often for a merge conflict, gets a warning and the rest still go.
#
# Every write uses GH_TOKEN, Yousef's own token: a merge or a push made with the workflow's own
# token would start no workflows, so main's push checks and the updated branch's checks would
# never run.
#
# Usage: scripts/auto-merge.sh set     reads PULL_REQUEST_NUMBER and, for Dependabot,
#                                      UPDATE_TYPE (empty when it couldn't be read) and
#                                      EVENT_HEAD_SHA (the head it was read for); the rest it
#                                      reads from the pull request as it is now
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

# Whether this script manages the pull request at all: Dependabot's, or one by a member or
# collaborator. Anyone else's is left exactly as it is, auto-merge included.
is_managed() {
    [[ "$AUTHOR" == "dependabot[bot]" ]] && return 0
    case "$AUTHOR_ASSOCIATION" in
        OWNER | MEMBER | COLLABORATOR) return 0 ;;
        *) return 1 ;;
    esac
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
    reason="ready for review"
    return 0
}

# Prints the gh flag for the merge method the description names: the first line of text under
# "## Merge method", leaving out the template's HTML comments but keeping any text beside one.
merge_method_flag() {
    local first_line
    # Descriptions edited on github.com come back with CRLF line endings: drop the CRs first.
    first_line=$(tr -d '\r' <<< "${BODY:-}" | awk '
        /^## / { in_section = ($0 ~ /^## Merge method[[:space:]]*$/); next }
        !in_section { next }
        {
            # Walk the line from one comment delimiter to the next, keeping what is outside.
            text = ""
            rest = $0
            while (rest != "") {
                if (in_comment) {
                    position = index(rest, "-->")
                    if (!position) { break }
                    rest = substr(rest, position + 3)
                    in_comment = 0
                } else {
                    position = index(rest, "<!--")
                    if (!position) { text = text rest; break }
                    text = text substr(rest, 1, position - 1)
                    rest = substr(rest, position + 4)
                    in_comment = 1
                }
            }
            sub(/^[[:space:]]+/, "", text)
            if (text != "") { print text; exit }
        }
    ')
    if [[ "$(tr '[:upper:]' '[:lower:]' <<< "$first_line")" == "merge commit"* ]]; then
        echo "--merge"
    else
        echo "--squash"
    fi
}

set_auto_merge() {
    local number="${PULL_REQUEST_NUMBER:?PULL_REQUEST_NUMBER must be set}"
    local url="https://github.com/$repo/pull/$number"
    # The pull request as it is now, not as the event saw it: a run can wait behind an earlier
    # one for the same pull request, and a "hold" label or a draft added meanwhile must win.
    local state auto_merge_on auto_merge_method head_sha
    state=$(gh api "repos/$repo/pulls/$number")
    AUTHOR=$(jq -r '.user.login' <<< "$state")
    AUTHOR_ASSOCIATION=$(jq -r '.author_association' <<< "$state")
    DRAFT=$(jq -r '.draft' <<< "$state")
    HOLD=$(jq -r 'any(.labels[]; .name == "hold")' <<< "$state")
    BODY=$(jq -r '.body // ""' <<< "$state")
    auto_merge_on=$(jq -r '.auto_merge != null' <<< "$state")
    auto_merge_method=$(jq -r '.auto_merge.merge_method // ""' <<< "$state")
    head_sha=$(jq -r '.head.sha' <<< "$state")
    if [[ "$(jq -r '.head.repo.full_name // ""' <<< "$state")" != "$repo" ]]; then
        note "#$number: left alone, its branch is not in this repo."
        return 0
    fi
    if ! is_managed; then
        note "#$number: left alone, its author isn't a member or collaborator of this repo."
        return 0
    fi
    if wants_auto_merge; then
        if [[ "$AUTHOR" == "dependabot[bot]" && "$head_sha" != "${EVENT_HEAD_SHA:-}" ]]; then
            # UPDATE_TYPE was read for the event's head. A newer head has its own run queued
            # behind this one, which reads the update again, so this run turns nothing on.
            note "#$number: left as it is, its head moved since this run started."
            return 0
        fi
        local method_flag
        method_flag=$(merge_method_flag)
        if [[ "$auto_merge_on" == "true" && "--$auto_merge_method" != "$method_flag" ]]; then
            # The description now names another method: replace the request, not keep the old one.
            gh pr merge --disable-auto "$url"
        fi
        if gh pr merge --auto "$method_flag" --match-head-commit "$head_sha" "$url"; then
            note "#$number: auto-merge on, $method_flag ($reason)."
        elif [[ "$(gh api "repos/$repo/pulls/$number" \
            --jq '.mergeable_state == "clean" and .draft == false
                  and (any(.labels[]; .name == "hold") | not)')" == "true" ]]; then
            # GitHub won't set auto-merge on a pull request that can already merge, as after a
            # "hold" label comes off once the checks have passed. Merging it now is the same,
            # and only at the commit this run judged, if it is still not a draft or on hold.
            gh pr merge "$method_flag" --match-head-commit "$head_sha" "$url"
            note "#$number: merged with $method_flag, since it could already merge ($reason)."
        else
            return 1
        fi
    elif [[ "$auto_merge_on" == "true" ]]; then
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
        --jq '.[]
            | select(.auto_merge != null and .head.repo.full_name == "'"$repo"'")
            | select(.user.login == "dependabot[bot]"
                or (.author_association | IN("OWNER", "MEMBER", "COLLABORATOR")))
            | select(.draft == false and (any(.labels[]; .name == "hold") | not))
            | "\(.number) \(.head.sha)"')
    while read -r number head_sha; do
        [[ -n "$number" ]] || continue
        if ! behind_by=$(gh api "repos/$repo/compare/$base_sha...$head_sha" --jq '.behind_by'); then
            echo "::warning::#$number couldn't be compared with $base_branch."
            note "#$number: couldn't be compared with $base_branch, see the log."
            continue
        fi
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
