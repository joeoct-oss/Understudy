#!/usr/bin/env bash
#
#  set-pr-type-label.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/set-pr-type-label.sh, so change it only in
# engineering-standards.
#
# Gives a pull request the type label its title's purpose names, such as `fix` for
# "[Fix] [Clock] Stop the clock hop", and takes off any other type label, so a retitled pull request
# moves to its new type (Yousef, 2026-11-30). Every other label, `breaking` and `hold` included,
# is left as it is. The title is read from the pull request as it is now, not from the event that
# started the run, so whichever run ends last leaves the label of the current title.
# - A title with no known purpose, as in a repository whose titles are plain sentences, takes its
#   type from the branch instead: `fix/31-sheet-dismiss-crash` gives `fix` (Yousef, 2026-12-18).
#   A branch type that is no type label, such as `spike` or `dependabot`, changes no label. Where
#   titles must carry a purpose, the Pull request rules check fails one without it.
# The rules script, check-pr-rules.py, holds the purposes and their labels. It is read from
# scripts/, where each repository keeps its copy, unless RULES_SCRIPT names another path, as
# engineering-standards does for the home in its workflows/ folder. The Pull request type label
# workflow runs this script from the repository's root.
#
# Usage: GH_TOKEN=<token> REPOSITORY=<owner>/<repo> PULL_REQUEST_NUMBER=<number> \
#        [RULES_SCRIPT=<path>] scripts/set-pr-type-label.sh

set -euo pipefail

repository="${REPOSITORY:?REPOSITORY is the owner/repo of the pull request}"
pull_request="${PULL_REQUEST_NUMBER:?PULL_REQUEST_NUMBER is the pull request to label}"
rules_script="${RULES_SCRIPT:-scripts/check-pr-rules.py}"

if [[ ! -f "$rules_script" ]]; then
    echo "::error::$rules_script, the rules script, isn't there. RULES_SCRIPT names its path." >&2
    exit 1
fi

PR_TITLE=$(gh api "repos/$repository/pulls/$pull_request" --jq '.title')
export PR_TITLE
type_labels=$(python3 -I "$rules_script" --type-labels)
wanted=$(python3 -I "$rules_script" --type-label)
if [[ -n "$wanted" ]]; then
    echo "The title's purpose names $wanted."
else
    # The branch is read only when the title names no type, so a title's type never waits on it.
    branch=$(gh api "repos/$repository/pulls/$pull_request" --jq '.head.ref')
    branch_type="${branch%%/*}"
    if [[ "$branch" == */* ]] && grep -qxF -- "$branch_type" <<< "$type_labels"; then
        wanted="$branch_type"
        echo "The title names no known purpose, so the type comes from the branch: $wanted."
    else
        echo "Neither the title nor the branch names a type label, so the labels stay as they are."
        exit 0
    fi
fi
current=$(gh api --paginate "repos/$repository/issues/$pull_request/labels" --jq '.[].name')

# The new label goes on first, so a run stopped part way never leaves the pull request with no
# type label.
if grep -qxF -- "$wanted" <<< "$current"; then
    echo "It already has $wanted."
else
    gh api -X POST "repos/$repository/issues/$pull_request/labels" -f "labels[]=$wanted" > /dev/null
    echo "Added $wanted."
fi

while IFS= read -r label; do
    if [[ -n "$label" && "$label" != "$wanted" ]] && grep -qxF -- "$label" <<< "$type_labels"; then
        gh api -X DELETE "repos/$repository/issues/$pull_request/labels/$label" > /dev/null
        echo "Took off $label, which no longer fits the pull request."
    fi
done <<< "$current"
