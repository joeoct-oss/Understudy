#!/usr/bin/env bash
#
#  auto-merge.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/auto-merge.sh, so change it only in
# engineering-standards.
#
# Lets pull requests into main merge on their own once every required check and review passes
# (Yousef, 2026-11-28). The Auto-merge workflow runs it; this file is the one home for which
# pull requests merge on their own.
#
# It turns GitHub auto-merge on or off for one pull request. Main merges through the merge
# queue, which squashes and tests each entry on top of the latest main, so auto-merge here means
# the pull request joins the queue once its checks and reviews pass.
# - On for a pull request from a branch of this repo, opened by a member or collaborator, that is
#   ready for review, has no "hold" label, and whose head commit the review bots approved
#   (Yousef, 2026-12-04). Which bots a pull request needs, and when Gitar alone is enough for a
#   Dependabot one (Yousef, 2026-12-18), is scripts/check-reviewer-approvals.py's rule, stated
#   once in its header. Outsiders' pull requests are left exactly as they are, auto-merge
#   included: the workflow doesn't run this for a fork, and an author with any other association
#   is left for Yousef. A closed pull request, and one into a branch other than the default, are
#   left alone too.
# - The approvals come first because the merge queue's required Reviewer approvals check fails
#   an entry without them: a pull request that joined earlier was dropped, which turned
#   auto-merge off, and a second workflow had to turn it back on. scripts/check-reviewer-approvals.py
#   decides, for the head commit this run read, so the verdict and the commit auto-merge is set
#   at are the same.
# - A Dependabot pull request gets it only for a patch or minor update, read from its first
#   commit, which must be Dependabot's and verified, the way fetch-metadata reads it. A major
#   update, or one that couldn't be read, waits for Yousef.
# - A pull request whose description's "Merge method" section asks for a merge commit waits for
#   Yousef too: the queue only squashes.
# - Off when none of that holds and it was on, so a draft, a "hold" label, a new major update or
#   a push that leaves the head without its approvals stops a merge that was set up earlier. A
#   draft, a "hold" label, a major update and a merge commit also take the pull request out of
#   the queue. A missing approval doesn't: a push takes it out by itself, and the Reviewer
#   approvals workflow's "Leave the merge queue" job does after a withdrawn approval.
# - Every run decides from the pull request as it is when the run reads it, whatever started the
#   run: a push, a label, a draft, an edit or a review. The workflow's concurrency group keeps
#   only its newest waiting run, so a run may take another's place, and any of them reaches the
#   same decision.
#
# Every write uses GH_TOKEN, Yousef's own token: a merge made with the workflow's own token
# would start no workflows, so main's push checks would never run.
#
# Usage: scripts/auto-merge.sh   reads PULL_REQUEST_NUMBER; the rest it reads from the pull
#                                request as it is now. It runs scripts/check-reviewer-approvals.py
#                                from the same folder, with Python 3.12.
# Environment: GITHUB_REPOSITORY (owner/name), GH_TOKEN, GITHUB_STEP_SUMMARY (optional)

set -euo pipefail

repo="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be owner/name}"
: "${GH_TOKEN:?GH_TOKEN must be set}"
summary_file="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
script_folder="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# GraphQL, whose $id is a GraphQL variable that gh fills from -f id=..., not a shell one.
# shellcheck disable=SC2016
queue_entry_query='query($id: ID!) { node(id: $id) { ... on PullRequest { mergeQueueEntry { id } } } }'
# shellcheck disable=SC2016
dequeue_mutation='mutation($id: ID!) { dequeuePullRequest(input: {id: $id}) { clientMutationId } }'

note() {
    echo "$1"
    echo "- $1" >> "$summary_file"
}

# Like note, for an error: the message goes to stderr.
note_error() {
    echo "$1" >&2
    echo "- $1" >> "$summary_file"
}

# The highest semver change in the update-type lines of Dependabot's first commit, such as
# version-update:semver-minor, or nothing when the commit isn't Dependabot's own and verified, or
# names no update type. fetch-metadata reads it the same way, from the same commit.
read_dependabot_update_type() {
    local number="$1" first_commit first_author first_verified
    first_commit=$(gh api "repos/$repo/pulls/$number/commits?per_page=1" --jq '.[0]')
    first_author="$(jq -r '.author.login // ""' <<< "$first_commit")"
    first_verified="$(jq -r '.commit.verification.verified' <<< "$first_commit")"
    if [[ "$first_author" != "dependabot[bot]" || "$first_verified" != "true" ]]; then
        return 0
    fi
    jq -r '.commit.message' <<< "$first_commit" |
        { grep -oE 'update-type: version-update:semver-(major|minor|patch)' || true; } |
        sed 's/^update-type: //' |
        awk '
            { rank = ($0 ~ /major$/) ? 3 : ($0 ~ /minor$/) ? 2 : 1 }
            rank > highest { highest = rank; kind = $0 }
            END { if (kind != "") print kind }
        '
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

# Whether the review bots approved this head commit, as scripts/check-reviewer-approvals.py
# reads it now: 0 when they did, 3 when one didn't or the head moved since this run read it, so
# a newer head is never taken for an approved one, and any other status when the script couldn't
# decide. Its report goes to this run's log and summary.
review_bots_approved() {
    local number="$1" head_sha="$2"
    PULL_REQUEST_NUMBER="$number" REQUIRED_HEAD_SHA="$head_sha" \
        python3 -I "$script_folder/check-reviewer-approvals.py"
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
                return 0
                ;;
            "")
                reason="Dependabot update whose kind couldn't be read, left for Yousef"
                return 1
                ;;
            *)
                reason="Dependabot ${UPDATE_TYPE#version-update:semver-} update, left for Yousef"
                return 1
                ;;
        esac
    fi
    if [[ "$AUTHOR" != "dependabot[bot]" ]] && asks_for_merge_commit; then
        reason="its description asks for a merge commit, which the merge queue doesn't make; left for Yousef"
        return 1
    fi
    reason="ready for review"
    return 0
}

# Whether the description's "Merge method" section asks for a merge commit: its first line of
# text, leaving out the template's HTML comments but keeping any text beside one, starts with
# "Merge commit".
asks_for_merge_commit() {
    local first_line
    # Descriptions edited on github.com come back with CRLF line endings: drop the CRs first.
    first_line=$(tr -d '\r' <<< "${BODY:-}" | awk '
        {
            # Walk the line from one comment delimiter to the next, keeping what is outside.
            # This runs on every line, before headings are looked at, so a heading inside a
            # comment neither starts nor ends the section.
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
            if (text ~ /^## /) { in_section = (text ~ /^## Merge method[[:space:]]*$/); next }
            if (!in_section) { next }
            sub(/^[[:space:]]+/, "", text)
            if (text != "") { print text; exit }
        }
    ')
    [[ "$(tr '[:upper:]' '[:lower:]' <<< "$first_line")" == "merge commit"* ]]
}

# Takes the pull request out of the merge queue if it is waiting there: turning auto-merge off
# doesn't, once it has joined.
leave_merge_queue() {
    local node_id="$1" number="$2" queued
    queued=$(gh api graphql -f id="$node_id" \
        -f query="$queue_entry_query" \
        --jq '.data.node.mergeQueueEntry.id // ""')
    if [[ -n "$queued" ]]; then
        gh api graphql -f id="$node_id" \
            -f query="$dequeue_mutation" \
            --silent
        note "#$number: taken out of the merge queue ($reason)."
    fi
}

# Reads the pull request again once auto-merge is on or it has joined the queue. A "hold" label
# or a draft added while this run was deciding must still stop the merge, and the run that the
# change started waits behind this one, so this run undoes its own step.
undo_if_held() {
    local number="$1" url="$2" node_id="$3" state auto_merge_on hold_reason
    # Read into a variable first, so a failed call fails the run.
    state=$(gh api "repos/$repo/pulls/$number")
    auto_merge_on=$(jq -r '.auto_merge != null' <<< "$state")
    hold_reason=$(jq -r 'if .draft then "it became a draft"
        elif any(.labels[]; .name == "hold") then "it got the hold label"
        else "" end' <<< "$state")
    if [[ -n "$hold_reason" ]]; then
        reason="$hold_reason while this run was setting auto-merge"
        turn_off_and_leave_queue "$number" "$url" "$node_id" "$auto_merge_on"
    fi
}

# Turns auto-merge off if it is on. Fails when GitHub refuses and auto-merge is still on. Turning
# a pull request into a draft turns auto-merge off by itself, so the Review gate can do that between
# this run's read and its call, and GitHub then refuses ("Can't disable auto-merge"): the pull
# request is read again, and auto-merge already off counts as done (#217, 2026-12-05).
turn_off() {
    local number="$1" url="$2" auto_merge_on="$3" still_on
    if [[ "$auto_merge_on" != "true" ]]; then
        note "#$number: auto-merge stays off ($reason)."
        return 0
    fi
    if gh pr merge --disable-auto "$url"; then
        note "#$number: auto-merge off ($reason)."
        return 0
    fi
    if still_on=$(gh api "repos/$repo/pulls/$number" --jq '.auto_merge != null') &&
        [[ "$still_on" == "false" ]]; then
        note "#$number: auto-merge already off ($reason)."
        return 0
    fi
    note_error "#$number: turning auto-merge off failed ($reason)."
    return 1
}

# Turns auto-merge off if it is on, and takes the pull request out of the merge queue. Leaving
# the queue is tried even when turning auto-merge off fails, and the run still fails then.
turn_off_and_leave_queue() {
    local number="$1" url="$2" node_id="$3" auto_merge_on="$4" disable_failed=0
    turn_off "$number" "$url" "$auto_merge_on" || disable_failed=1
    leave_merge_queue "$node_id" "$number"
    return "$disable_failed"
}

set_auto_merge() {
    local number="${PULL_REQUEST_NUMBER:?PULL_REQUEST_NUMBER must be set}"
    local url="https://github.com/$repo/pull/$number"
    # The pull request as it is now, not as the event saw it: a run can wait behind an earlier
    # one for the same pull request, and a "hold" label or a draft added meanwhile must win.
    local state auto_merge_on head_sha node_id
    state=$(gh api "repos/$repo/pulls/$number")
    AUTHOR=$(jq -r '.user.login' <<< "$state")
    AUTHOR_ASSOCIATION=$(jq -r '.author_association' <<< "$state")
    DRAFT=$(jq -r '.draft' <<< "$state")
    HOLD=$(jq -r 'any(.labels[]; .name == "hold")' <<< "$state")
    BODY=$(jq -r '.body // ""' <<< "$state")
    auto_merge_on=$(jq -r '.auto_merge != null' <<< "$state")
    head_sha=$(jq -r '.head.sha' <<< "$state")
    node_id=$(jq -r '.node_id' <<< "$state")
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
    if [[ "$AUTHOR" == "dependabot[bot]" ]]; then
        UPDATE_TYPE=$(read_dependabot_update_type "$number")
    fi
    if ! wants_auto_merge; then
        turn_off_and_leave_queue "$number" "$url" "$node_id" "$auto_merge_on"
        return
    fi
    local approvals=0
    review_bots_approved "$number" "$head_sha" || approvals=$?
    if [[ "$approvals" == 3 ]]; then
        # Not taken out of the queue here: a push does that by itself, and after a withdrawn
        # approval the Reviewer approvals workflow's "Leave the merge queue" job does.
        reason="the review bots haven't approved its head commit ${head_sha:0:7}"
        turn_off "$number" "$url" "$auto_merge_on"
        return
    fi
    if [[ "$approvals" != 0 ]]; then
        # Anything but a verdict: the reviews couldn't be read, so this run knows nothing.
        # Auto-merge stays as it is, and the run fails so it can be run again.
        note_error "#$number: left as it is, the approvals could not be read."
        return 1
    fi
    if [[ "$auto_merge_on" == "true" ]]; then
        note "#$number: auto-merge stays on ($reason, and the review bots approved ${head_sha:0:7})."
        return 0
    fi
    # The merge queue squashes; --squash only says so to gh.
    if gh pr merge --auto --squash --match-head-commit "$head_sha" "$url"; then
        note "#$number: auto-merge on ($reason, and the review bots approved ${head_sha:0:7})."
        undo_if_held "$number" "$url" "$node_id"
    elif [[ "$(gh api "repos/$repo/pulls/$number" \
        --jq '.mergeable_state == "clean" and .draft == false
              and (any(.labels[]; .name == "hold") | not)')" == "true" ]]; then
        # GitHub won't set auto-merge on a pull request that can already merge, as after a
        # "hold" label comes off once the checks have passed. Adding it to the queue now is
        # the same, and only at the commit this run judged, if it is still not a draft or on
        # hold.
        gh pr merge --squash --match-head-commit "$head_sha" "$url"
        note "#$number: added to the merge queue, since it could already merge ($reason)."
        undo_if_held "$number" "$url" "$node_id"
    else
        return 1
    fi
}

set_auto_merge
