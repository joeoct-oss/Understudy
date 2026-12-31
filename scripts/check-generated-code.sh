#!/usr/bin/env bash
#
#  check-generated-code.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Fails when the amount of code the macros write differs from the budget in
# Benchmarks/generated-code-budget.txt, which has one line for each file that uses a macro: those of
# Benchmarks/Corpus/, one small source for each shape the macros write code for, and the sources
# under Tests/. A corpus file never changes with a test, so a new count beside one names the shape
# that grew or shrank. The check fails too when a macro the package declares has no corpus file.
# Two pull requests that add tests then change different lines, and neither makes the other's
# count wrong once it merges, as one total for the package did. The counts come from
# `scripts/compare-expansions.sh --check` and never vary from run to run, so CI enforces them. A pull
# request that changes them, by changing what the macros write or by adding tests that use them,
# updates the budget with --update in the same pull request, so the change shows in its diff and
# the pull request says why.
#
# Fails too when a comment line in the expanded code ends past column 100, and names the line of the
# macro sources that writes it: SwiftLint reads those comments as strings, so its own rule for
# comments can't see them. The record holds what every macro the package declares writes.
#
# Usage: scripts/check-generated-code.sh [--update]

set -euo pipefail
cd "$(dirname "$0")/.."

budget=Benchmarks/generated-code-budget.txt
scripts/declared-macros.py --missing-from Benchmarks/Corpus Sources
checked=$(scripts/compare-expansions.sh --check)
counts=$(grep -v '^long comment: ' <<< "$checked")
long_comments=$(sed -n 's/^long comment: *//p' <<< "$checked" | LC_ALL=C sort -u)

# Prints the place in the macro sources that writes the comment `$1`: the lines that hold the most of
# its words in a row, since the rest can be a name from the user's code or wrapped from another line.
source_of() {
    local words count first found
    read -r -a words <<< "$1"
    for ((count = ${#words[@]} - 1; count >= 4; count--)); do
        for ((first = 1; first + count <= ${#words[@]}; first++)); do
            if found=$(grep -rnF --include='*.swift' -e "${words[*]:first:count}" \
                Sources/UnderstudyMacros Sources/UnderstudySamplesMacros Sources/UnderstudySpyWriting); then
                cut -d : -f 1,2 <<< "$found" | paste -sd ' ' -
                return
            fi
        done
    done
    echo "a place in the macro sources this script can't find"
}

# Adds up the counts of every source, read as the budget's lines, for one line about the package.
total() {
    awk -F ': ' '
        {
            count = split($NF, parts, ", ")
            for (i = 1; i <= count; i++) {
                number = parts[i]
                sub(/.* /, "", number)
                name = parts[i]
                sub(/ [^ ]*$/, "", name)
                if (!(name in sum)) names[++kinds] = name
                sum[name] += number
            }
        }
        END { for (i = 1; i <= kinds; i++) printf "%s%s %d", (i > 1 ? ", " : ""), names[i], sum[names[i]] }
    '
}

# Both checks run before the script fails, so one run shows everything there is to fix. A long
# comment fails --update too, once the budget is written.
failed=false
if [[ -n "$long_comments" ]]; then
    while IFS= read -r comment; do
        echo "error: a generated comment ends past column 100: $comment" >&2
        echo "    written by $(source_of "$comment")" >&2
    done <<< "$long_comments"
    echo "Wrap it in the macro's source; GeneratedComment wraps one that holds a name." >&2
    failed=true
fi

case "${1:-}" in
    --update)
        printf '%s\n' "$counts" > "$budget"
        echo "Updated $budget: $(total <<< "$counts")."
        if [[ "$failed" == true ]]; then
            exit 1
        fi
        exit 0
        ;;
    "") ;;
    *)
        echo "usage: $0 [--update]" >&2
        exit 2
        ;;
esac

if ! diff -u --label budget "$budget" --label now <(printf '%s\n' "$counts"); then
    echo "error: the code the macros write differs from $budget." >&2
    echo "If the change is intended, run scripts/check-generated-code.sh --update and say why in" >&2
    echo "the pull request." >&2
    failed=true
fi
if [[ "$failed" == true ]]; then
    exit 1
fi
echo "The code the macros write matches $budget: $(total <<< "$counts")."
