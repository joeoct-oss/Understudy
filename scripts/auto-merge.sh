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
# pull requests merge on their own.
#
# It turns GitHub auto-merge on or off for one pull request. Main merges through the merge
# queue, which squashes and tests each entry on top of the latest main, so auto-merge here means
# the pull request joins the queue once its checks and reviews pass.
# - On for a pull request from a branch of this repo, opened by a member or collaborator, that is
#   ready for review and has no "hold" label. Outsiders' pull requests are left exactly as they
#   are, auto-merge included: the workflow doesn't run this for a fork, and an author with any
#   other association is left for Yousef.
# - A Dependabot pull request gets it only for a patch or minor update, as fetch-metadata reads
#   it. A major update, or one it couldn't read, waits for Yousef.
# - A pull request whose description's "Merge method" section asks for a merge commit waits for
#   Yousef too: the queue only squashes.
# - Off when none of that holds and it was on, so a draft, a "hold" label or a new major update
#   stops a merge that was set up earlier.
# - After a Reviewer approvals run that a review started, the Auto-merge after approvals workflow
#   runs this again with AFTER_APPROVALS=true, only when both review bots approved the commit that
#   run was for and it is still the head. The merge queue drops a pull request that joined it
#   before both approvals, which turns auto-merge off, so this turns it back on. That run leaves
#   alone a closed pull request, one into a branch other than the default, and one that qualifies
#   with auto-merge already on. Any other it decides as above for the pull request as it is now,
#   turning auto-merge off for one that doesn't qualify: the two workflows share a concurrency
#   group, which keeps only the newest waiting run, so this run may take the place of an
#   Auto-merge run that a push, a "hold" label or a draft started. It turns auto-merge on only
#   at the commit both bots approved (EVENT_HEAD_SHA): a newer head waits for its own approvals
#   run, which turns it on then.
#   With no fetch-metadata there, a Dependabot update's kind is read from its first commit, which
#   must be Dependabot's and verified, the way fetch-metadata reads it.
#
# Every write uses GH_TOKEN, Yousef's own token: a merge made with the workflow's own token
# would start no workflows, so main's push checks would never run.
#
# Usage: scripts/auto-merge.sh   reads PULL_REQUEST_NUMBER, for Dependabot UPDATE_TYPE (empty
#                                when it couldn't be read), and EVENT_HEAD_SHA (the head the
#                                event was for) for Dependabot and for AFTER_APPROVALS=true; the
#                                rest it reads from the pull request as it is now.
#                                AFTER_APPROVALS=true makes it the run after a Reviewer approvals
#                                run passed for the head, and then EVENT_HEAD_SHA is the commit
#                                both bots approved.
# Environment: GITHUB_REPOSITORY (owner/name), GH_TOKEN, GITHUB_STEP_SUMMARY (optional)

set -euo pipefail

repo="${GITHUB_REPOSITORY:?GITHUB_REPOSITORY must be owner/name}"
: "${GH_TOKEN:?GH_TOKEN must be set}"
summary_file="${GITHUB_STEP_SUMMARY:-/dev/stdout}"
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

# Turns auto-merge off if it is on, and takes the pull request out of the merge queue. Leaving
# the queue is tried even when turning auto-merge off fails, and the run still fails then.
turn_off_and_leave_queue() {
    local number="$1" url="$2" node_id="$3" auto_merge_on="$4" disable_failed=0
    if [[ "$auto_merge_on" == "true" ]]; then
        if gh pr merge --disable-auto "$url"; then
            note "#$number: auto-merge off ($reason)."
        else
            disable_failed=1
            note_error "#$number: turning auto-merge off failed ($reason)."
        fi
    else
        note "#$number: auto-merge stays off ($reason)."
    fi
    leave_merge_queue "$node_id" "$number"
    return "$disable_failed"
}

set_auto_merge() {
    local number="${PULL_REQUEST_NUMBER:?PULL_REQUEST_NUMBER must be set}"
    local url="https://github.com/$repo/pull/$number"
    # The pull request as it is now, not as the event saw it: a run can wait behind an earlier
    # one for the same pull request, and a "hold" label or a draft added meanwhile must win.
    local state auto_merge_on head_sha node_id after_approvals="${AFTER_APPROVALS:-false}"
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
    if [[ "$after_approvals" == "true" ]]; then
        if [[ "$(jq -r '.state' <<< "$state")" != "open" ]]; then
            note "#$number: left alone after the approvals, it is no longer open."
            return 0
        fi
        if [[ "$(jq -r '.base.ref == .base.repo.default_branch' <<< "$state")" != "true" ]]; then
            note "#$number: left alone after the approvals, it doesn't go into the default branch."
            return 0
        fi
        if [[ "$AUTHOR" == "dependabot[bot]" && -z "${UPDATE_TYPE:-}" ]]; then
            UPDATE_TYPE=$(read_dependabot_update_type "$number")
        fi
        if wants_auto_merge && [[ "$auto_merge_on" == "true" ]]; then
            note "#$number: auto-merge was already on when both bots approved."
            return 0
        fi
    fi
    if wants_auto_merge; then
        if [[ "$head_sha" != "${EVENT_HEAD_SHA:-}" &&
            ("$AUTHOR" == "dependabot[bot]" || "$after_approvals" == "true") ]]; then
            # A Dependabot UPDATE_TYPE was read for the event's head, and after the approvals
            # EVENT_HEAD_SHA is the commit both bots approved. A newer head gets its own runs,
            # and its own approvals run turns auto-merge on, so this run turns nothing on.
            note "#$number: left as it is, its head moved since this run started."
            return 0
        fi
        # The merge queue squashes; --squash only says so to gh.
        if gh pr merge --auto --squash --match-head-commit "$head_sha" "$url"; then
            note "#$number: auto-merge on ($reason)."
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
    else
        turn_off_and_leave_queue "$number" "$url" "$node_id" "$auto_merge_on"
    fi
}

set_auto_merge
