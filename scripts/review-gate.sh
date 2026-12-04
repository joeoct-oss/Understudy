#!/usr/bin/env bash
#
#  review-gate.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Starts the review bots only on a head whose checks passed (Yousef, 2026-12-04). The Review gate
# workflow runs it; this file is the one home for when a pull request is a draft and when it is
# ready for review.
#
# CodeRabbit and Gitar can't wait for CI, but both skip drafts and start reviewing when a draft is
# marked ready. So a pull request stays a draft until its head is green, and the bots never spend
# a review on a head that isn't formatted, linted and building.
# - Green: every check in REQUIRED_CHECKS passed on the head commit, in its latest run by GitHub
#   Actions: the fast checks (format and lint among them) and the quick build of the package and
#   its tests. The SonarQube analysis, the tests and the rest run beside the review and still
#   hold the merge.
# - A draft with the review-when-green label is marked ready once its head is green. The label is
#   how the author asks for review, so a draft that is unfinished on purpose is never marked
#   ready, and Auto-merge never merges one. Once marked, the head is read again: a push that
#   landed meanwhile turns it back into a draft at once.
# - A pull request that is ready when a push lands on it, or that opens ready, as Dependabot's do,
#   is turned into a draft and given the label, unless its head is already green, so it comes back
#   on its own once the push passes. Only a push or an opening does this: a person who marks a
#   pull request ready by hand keeps it ready until the next push.
# - Left exactly as it is: a pull request from a fork or by an outsider, as scripts/auto-merge.sh
#   leaves them, and one that is closed or doesn't go into the default branch.
# - Every run decides from the pull request as it is when the run reads it, whatever started the
#   run. A push or an opening runs in a concurrency group of its own, so a run a check or the
#   label started never takes the place of the run that holds a pushed head as a draft.
#
# Every write uses GH_TOKEN, Yousef's own token: a pull request marked ready with the workflow's own
# token would start no workflows, so Reviewer approvals and Auto-merge wouldn't run for it.
#
# Usage: scripts/review-gate.sh   reads PULL_REQUEST_NUMBER, and PUSHED, "true" when a push or an
#                                 opening started the run; the rest it reads from the pull request
#                                 as it is now.
# Environment: GITHUB_REPOSITORY (owner/name), GH_TOKEN, GITHUB_STEP_SUMMARY (optional)

set -euo pipefail

repo="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be owner/name}"
: "${GH_TOKEN:?GH_TOKEN must be set}"
summary_file="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
label="review-when-green"
# The check runs a head must pass before review, by the names GitHub lists them under.
REQUIRED_CHECKS=(
    "Fast checks"
    "Build (Swift 6.4)"
)
# GitHub Actions' app, so a check run another app names the same can't stand in for one.
actions_app_id=15368

note() {
    echo "$1"
    echo "- $1" >> "$summary_file"
}

# Whether this script manages the pull request at all: Dependabot's, or one by a member or
# collaborator, as scripts/auto-merge.sh decides.
is_managed() {
    [[ "$AUTHOR" == "dependabot[bot]" ]] && return 0
    case "$AUTHOR_ASSOCIATION" in
        OWNER | MEMBER | COLLABORATOR) return 0 ;;
        *) return 1 ;;
    esac
}

# Whether every required check's latest run on the commit passed. Sets missing to the first one
# that didn't, for the note. A failed read ends the run at once, as a failure, before any label or
# draft change, so it can be run again: it is called inside if, where set -e doesn't apply.
is_green() {
    local sha="$1" check conclusion
    for check in "${REQUIRED_CHECKS[@]}"; do
        if ! conclusion=$(gh api -X GET "repos/$repo/commits/$sha/check-runs" \
            -f check_name="$check" -f filter=latest -F app_id="$actions_app_id" \
            --jq '[.check_runs[] | .conclusion // "pending"] | first // "missing"'); then
            echo "Couldn't read the $check check run on ${sha:0:7}." >&2
            exit 1
        fi
        if [[ "$conclusion" != "success" ]]; then
            missing="$check is $conclusion"
            return 1
        fi
    done
}

mark_ready() {
    local number="$1" url="$2" head_sha="$3" now_sha
    gh pr ready "$url"
    note "#$number: marked ready for review, since its head ${head_sha:0:7} passed its checks."
    # A push that landed while this run decided must not reach the bots before its checks pass.
    now_sha=$(gh api "repos/$repo/pulls/$number" --jq '.head.sha')
    if [[ "$now_sha" != "$head_sha" ]]; then
        gh pr ready --undo "$url"
        note "#$number: back to a draft, since ${now_sha:0:7} was pushed while it was being marked ready."
    fi
}

hold_as_draft() {
    local number="$1" url="$2" head_sha="$3" has_label="$4"
    if [[ "$has_label" != "true" ]]; then
        gh api -X POST "repos/$repo/issues/$number/labels" -f "labels[]=$label" --silent
    fi
    gh pr ready --undo "$url"
    note "#$number: a draft until its head ${head_sha:0:7} passes its checks ($missing)."
    # The checks may have passed meanwhile, and the run they started may have found it still ready.
    if is_green "$head_sha"; then
        mark_ready "$number" "$url" "$head_sha"
    fi
}

gate() {
    local number="${PULL_REQUEST_NUMBER:?PULL_REQUEST_NUMBER must be set}"
    if [[ ! "$number" =~ ^[1-9][0-9]*$ ]]; then
        echo "PULL_REQUEST_NUMBER isn't a pull request number: $number" >&2
        return 1
    fi
    local pushed="${PUSHED:-false}"
    local url="https://github.com/$repo/pull/$number"
    local state draft has_label head_sha
    missing=""
    state=$(gh api "repos/$repo/pulls/$number")
    AUTHOR=$(jq -r '.user.login' <<< "$state")
    AUTHOR_ASSOCIATION=$(jq -r '.author_association' <<< "$state")
    draft=$(jq -r '.draft' <<< "$state")
    has_label=$(jq -r --arg label "$label" 'any(.labels[]; .name == $label)' <<< "$state")
    head_sha=$(jq -r '.head.sha' <<< "$state")
    if [[ "$(jq -r '.head.repo.full_name // ""' <<< "$state")" != "$repo" ]]; then
        note "#$number: left alone, its branch is not in this repo."
        return 0
    fi
    if ! is_managed; then
        note "#$number: left alone, its author isn't a member or collaborator of this repo."
        return 0
    fi
    if [[ "$(jq -r '.state' <<< "$state")" != "open" ]]; then
        note "#$number: left alone, it is no longer open."
        return 0
    fi
    if [[ "$(jq -r '.base.ref == .base.repo.default_branch' <<< "$state")" != "true" ]]; then
        note "#$number: left alone, it doesn't go into the default branch."
        return 0
    fi
    if [[ "$draft" == "true" ]]; then
        if [[ "$has_label" != "true" ]]; then
            note "#$number: stays a draft, it has no $label label."
        elif is_green "$head_sha"; then
            mark_ready "$number" "$url" "$head_sha"
        else
            note "#$number: stays a draft until its head ${head_sha:0:7} passes its checks ($missing)."
        fi
        return 0
    fi
    if [[ "$pushed" != "true" ]]; then
        note "#$number: stays ready for review, as it was marked."
    elif is_green "$head_sha"; then
        note "#$number: stays ready for review, its head ${head_sha:0:7} already passed its checks."
    else
        hold_as_draft "$number" "$url" "$head_sha" "$has_label"
    fi
}

gate
