#!/usr/bin/env bash
#
#  review-gate.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/review-gate.sh, so change it only in
# engineering-standards.
#
# Starts the review bots only on a head whose checks passed (Yousef, 2026-12-04). The Review gate
# workflow runs it; this file is the one home for when a pull request is a draft and when it is
# ready for review.
#
# CodeRabbit and Gitar can't wait for CI. CodeRabbit skips drafts and starts reviewing when a draft
# is marked ready. So a pull request stays a draft until its head is green, and the bots never
# spend a review on a head that isn't formatted, linted and building.
# - Gitar skips only a draft that was never ready: once a pull request has been ready, Gitar
#   reviews every later push, draft or not (seen on six pull requests, 2026-12-04). So every pull
#   request this script manages carries the gitar-skip label, which stops Gitar's automatic
#   reviews, CI analysis and rule checks, and each time this script marks one ready it asks Gitar
#   for one review of that head with a "gitar review" comment, which Gitar takes despite the
#   label. Removing the label would start nothing, so it stays on. Gitar reviews only on that
#   request. A later run that finds a ready, green pull request with the review-when-green label
#   and no Gitar review of its head asks again, in case a request failed; one marked ready by hand
#   without that label gets no Gitar review until someone comments "gitar review".
# - Green: every check the repository's .github/review-gate.toml lists under required_checks passed
#   on the head commit, in its latest run by GitHub Actions: its fast checks (format and lint
#   among them) and a quick build of its code and tests. The SonarQube analysis, the tests and the
#   rest run beside the review and still hold the merge. When that file can't be read, no head is
#   green: a pushed head is still held as a draft, none is marked ready, and the run fails.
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
#                                 as it is now, and the checks from .github/review-gate.toml, with
#                                 Python 3.11 or later.
# Environment: GITHUB_REPOSITORY (owner/name), GH_TOKEN, GITHUB_STEP_SUMMARY (optional)

set -euo pipefail

repo="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be owner/name}"
: "${GH_TOKEN:?GH_TOKEN must be set}"
summary_file="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
label="review-when-green"
gitar_skip_label="gitar-skip"
gitar_login="gitar-bot[bot]"
settings_file="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/.github/review-gate.toml"

# Prints each check run the settings file's required_checks lists, one a line, and fails when the
# file can't be read or lists none.
read_required_checks() {
    python3 -I - "$settings_file" << 'PYTHON'
import sys
import tomllib

path = sys.argv[1]
try:
    with open(path, "rb") as handle:
        checks = tomllib.load(handle).get("required_checks")
except (OSError, tomllib.TOMLDecodeError) as error:
    sys.exit(f"{path} can't be read: {error}")
if not isinstance(checks, list) or not checks:
    sys.exit(f"{path} lists no required_checks")
if not all(isinstance(check, str) and check.strip() and "\n" not in check for check in checks):
    sys.exit(f"{path}: each of required_checks is a check run's name on one line")
print("\n".join(checks))
PYTHON
}

# The check runs a head must pass before review, by the names GitHub lists them under. Settings
# that can't be read leave no head green, so a pushed head is still held as a draft and none is
# marked ready, and the run then fails, naming the file.
REQUIRED_CHECKS=()
settings_error=""
if required_checks_text="$(read_required_checks)"; then
    mapfile -t REQUIRED_CHECKS <<< "$required_checks_text"
else
    settings_error="$settings_file can't be read"
fi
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
    if [[ -n "$settings_error" ]]; then
        missing="$settings_error"
        return 1
    fi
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

# Asks Gitar for one review of the head, unless Gitar already reviewed that commit. A review Gitar
# is still writing doesn't show yet, so a second request can reach it; Gitar then reviews the head
# once more, which costs less than a pull request left without its review.
request_gitar_review() {
    local number="$1" head_sha="$2" reviews
    # Every page, since a long-lived pull request can hold more than 100 reviews, oldest first.
    reviews=$(gh api --paginate "repos/$repo/pulls/$number/reviews?per_page=100" \
        --jq ".[] | select(.user.login == \"$gitar_login\" and .commit_id == \"$head_sha\") | .id")
    if [[ -n "$reviews" ]]; then
        note "#$number: Gitar already reviewed ${head_sha:0:7}."
        return 0
    fi
    gh api -X POST "repos/$repo/issues/$number/comments" -f body="gitar review" --silent
    note "#$number: asked Gitar to review ${head_sha:0:7}."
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
        return 0
    fi
    request_gitar_review "$number" "$head_sha"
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
    local state draft has_label has_skip_label head_sha
    missing=""
    state=$(gh api "repos/$repo/pulls/$number")
    AUTHOR=$(jq -r '.user.login' <<< "$state")
    AUTHOR_ASSOCIATION=$(jq -r '.author_association' <<< "$state")
    draft=$(jq -r '.draft' <<< "$state")
    has_label=$(jq -r --arg label "$label" 'any(.labels[]; .name == $label)' <<< "$state")
    has_skip_label=$(jq -r --arg skip "$gitar_skip_label" 'any(.labels[]; .name == $skip)' \
        <<< "$state")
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
    if [[ "$has_skip_label" != "true" ]]; then
        gh api -X POST "repos/$repo/issues/$number/labels" -f "labels[]=$gitar_skip_label" --silent
        note "#$number: labelled $gitar_skip_label, so Gitar reviews only when asked."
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
        # A request that failed after the gate marked it ready is made again here. The label tells
        # a pull request the gate readied from one a person marked ready by hand without asking.
        if [[ "$has_label" == "true" ]] && is_green "$head_sha"; then
            request_gitar_review "$number" "$head_sha"
        fi
    elif is_green "$head_sha"; then
        note "#$number: stays ready for review, its head ${head_sha:0:7} already passed its checks."
        request_gitar_review "$number" "$head_sha"
    else
        hold_as_draft "$number" "$url" "$head_sha" "$has_label"
    fi
}

gate
if [[ -n "$settings_error" ]]; then
    echo "::error::$settings_error, so no pull request is marked ready." >&2
    exit 1
fi
