#!/usr/bin/env bash
#
#  compare-expansions.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Shows how the code the macros write changed between a commit and the working tree: prints the
# difference between the two records, and nothing when the macros write the same code and give the
# same messages. Each record runs the macros of its own commit over the same files: every Swift file
# under Tests/ and Benchmarks/Corpus/ in the working tree. So it covers every double the tests
# build, every shape the corpus holds and every source the macro tests expand from a plain string
# literal. A source the macro tests build with interpolation,
# such as most refusals, isn't in it; their tests check those messages. With `--record`, prints the
# working tree's record instead of a difference; with `--count`, how much code the working tree's
# macros write for each of those files; with `--check`, that and every comment line past column 100,
# as scripts/check-generated-code.sh reads them; with `--time`, how long they take to expand the
# corpus, which only a new shape changes, so that two times compare. The counts cover what the spy
# plugin writes for Benchmarks/Corpus/Plugin/ too, the same code by another way. With `--count-corpus`, how much
# they write for the corpus alone, and with `--refused`, the corpus files the macros report an error
# in or crash on, which a comparison with an older commit leaves out. With `--expand`, writes each
# Swift file of a folder again with the written code pasted in place of its macros, for
# scripts/benchmark.sh to build. With `--instructions`, on Linux
# with valgrind, prints how many instructions the macros take to expand each corpus file, which two
# counts of one tool repeat almost exactly where two times can differ by 40%. It counts the work
# inside swift-syntax's own call for one attached macro, the one the compiler makes, so the tool's
# reading and joining are left out. Compare two counts only when one compiler and one swift-syntax
# built both tools. The tool is Tools/ExpansionRecord.
#
# Usage: scripts/compare-expansions.sh <git ref>
#        scripts/compare-expansions.sh --record | --count | --check | --time | --instructions |
#            --count-corpus | --refused
#        scripts/compare-expansions.sh --expand <folder>

set -euo pipefail
cd "$(dirname "$0")/.."

expanded_folder=""
if [[ $# -eq 2 && "$1" == --expand ]]; then
    expanded_folder="$2"
elif [[ $# -ne 1 || "$1" == --expand ]]; then
    echo "usage: $0 <git ref> | --record | --count | --check | --time | --instructions | --count-corpus | --refused | --expand <folder>" >&2
    exit 2
fi

root="$PWD"
scratch=$(mktemp -d)
trap 'rm -rf -- "${scratch:?}"' EXIT
folders=("$root/Benchmarks/Corpus")
case "$1" in
    --time | --instructions | --count-corpus | --refused) ;;
    *) folders+=("$root/Tests") ;;
esac
# The spy plugin's file of the corpus uses no macro, so there is no expansion of it to count.
left_out=()
if [[ "$1" == --instructions ]]; then
    left_out=(-not -path '*/Corpus/Plugin/*')
fi
# A read loop, not mapfile, which the Bash 3.2 that macOS ships doesn't have.
inputs=()
while IFS= read -r file; do
    inputs+=("$file")
done < <(find "${folders[@]}" -name '*.swift' "${left_out[@]+"${left_out[@]}"}" | LC_ALL=C sort)

# The tool is built in .build, which git ignores, so swift-syntax is built once and reused.
tool="$root/.build/expansion-record"

# Builds the tool with the macro sources in `$1`, a folder that holds Sources/ of some commit, and
# sets `binary` to its path.
build_tool() {
    local sources="$1"
    mkdir -p "$tool"
    rm -rf -- "${tool:?}/Sources"
    cp -R "$root/Tools/ExpansionRecord/." "$tool/"
    cp -R "$sources/Sources/UnderstudyMacros" "$sources/Sources/UnderstudySamplesMacros" "$tool/Sources/"
    # The spy macros hand their work to the spy writer's library. A commit from before that library
    # keeps the writer in UnderstudyMacros, so the library gets one empty file instead.
    if [[ -d "$sources/Sources/UnderstudySpyWriting" ]]; then
        cp -R "$sources/Sources/UnderstudySpyWriting" "$tool/Sources/"
    else
        mkdir -p "$tool/Sources/UnderstudySpyWriting"
        echo "// This commit keeps the spy writer in UnderstudyMacros." > "$tool/Sources/UnderstudySpyWriting/Empty.swift"
    fi
    # A commit from before the spy plugin refuses the corpus files it writes spies for.
    if [[ ! -f "$sources/Sources/UnderstudySpyWriting/Scanning/SpyScanner.swift" ]]; then
        cat > "$tool/Sources/ExpansionRecord/PluginSpies.swift" << 'EOF'
/// Stands in for the spy plugin, which this commit doesn't have, and refuses each file marked for it.
struct PluginSpies {
    let marked = 0
    let code = ""
    let isRefused = true

    init?(source: String) {
        guard source.utf8.firstRange(of: "\n// understudy:spy\n".utf8) != nil else {
            return nil
        }
    }
}
EOF
    fi
    "$root/scripts/declared-macros.py" "$sources/Sources" > "$tool/Sources/ExpansionRecord/DeclaredMacros.swift"
    # The plugins' entry points start a compiler plugin, which a tool can't link.
    find "$tool/Sources" -name Plugin.swift -delete
    # The tool pins swift-syntax in its own Package.resolved; the package's pin replaces it here,
    # so the record always uses the swift-syntax the package is built with.
    cp "$root/Package.resolved" "$tool/"
    swift build --package-path "$tool" --product ExpansionRecord --quiet >&2
    binary="$(swift build --package-path "$tool" --show-bin-path)/ExpansionRecord"
}

# Prints the record of the macro sources in `$1`, or with a second argument, `--count`, `--check` or
# `--time`, what that mode of the tool prints.
record() {
    local mode=("${@:2}")
    build_tool "$1"
    "$binary" ${mode[@]+"${mode[@]}"} -- "${inputs[@]}" |
        sed "s|$root/||"
}

# Prints the instructions the tool takes inside the function `$1` to expand the file `$2`, as
# "<file>: instructions <count>". Swift seeds its hashing anew in each process, which would move the
# count, so the seed is fixed.
count_instructions() {
    local function="$1" file="$2" log count
    if ! log=$(SWIFT_DETERMINISTIC_HASHING=1 valgrind --tool=callgrind --demangle=no --collect-atstart=no \
        "--toggle-collect=$function" --callgrind-out-file=/dev/null "$binary" -- "$file" 2>&1 > /dev/null); then
        printf '%s\n' "$log" >&2
        echo "error: valgrind couldn't run the expansion of $file" >&2
        return 1
    fi
    count=$(sed -n 's/^==[0-9]*== Collected : \([0-9]*\).*/\1/p' <<< "$log")
    if [[ -z "$count" || "$count" == 0 ]]; then
        echo "error: no macro was expanded in $file, so there was nothing to count" >&2
        return 1
    fi
    echo "${file#"$root"/}: instructions $count"
}

# Prints the instructions the working tree's macros take for each corpus file, four files at a time.
instructions() {
    if ! command -v valgrind > /dev/null; then
        echo "error: --instructions needs valgrind, which runs on Linux" >&2
        exit 2
    fi
    build_tool "$root"
    # The function's name as the linker knows it, which holds the types of its parameters and so
    # can differ between two versions of swift-syntax. The one with a `node:` label does the work;
    # a deprecated one with `declarationNode:` calls it.
    local symbols function
    symbols=$(nm "$binary" | awk '$2 == "T" { print $3 }')
    function=$(paste <(swift demangle --compact <<< "$symbols") <(printf '%s\n' "$symbols") |
        awk -F '\t' '$1 ~ /^SwiftSyntaxMacroExpansion\.expandAttachedMacroWithoutCollapsing</ && $1 ~ / node: / { print $2 }')
    if [[ -z "$function" || "$function" == *$'\n'* ]]; then
        echo "error: can't find swift-syntax's call that expands one attached macro" >&2
        exit 1
    fi
    export binary root
    export -f count_instructions
    # shellcheck disable=SC2016 # the inner Bash expands its own arguments
    printf '%s\0' "${inputs[@]}" |
        xargs -0 -P 4 -I '{}' bash -c 'count_instructions "$1" "$2"' count "$function" '{}' > "$scratch/instructions.txt"
    LC_ALL=C sort "$scratch/instructions.txt"
}

# Prints the corpus files the working tree's macros refuse. Each is expanded in a process of its own,
# since an old macro can crash on a shape newer than it.
refused() {
    build_tool "$root"
    local file
    for file in "${inputs[@]}"; do
        if ! "$binary" --refused -- "$file" > /dev/null 2>&1; then
            echo "${file#"$root"/}"
        fi
    done
}

case "$1" in
    --expand)
        build_tool "$root"
        find "$expanded_folder" -name '*.swift' -print0 | xargs -0 "$binary" --in-place --
        exit 0
        ;;
    --refused)
        refused
        exit 0
        ;;
    --count-corpus)
        record "$root" --count
        exit 0
        ;;
    --instructions)
        instructions
        exit 0
        ;;
    --record)
        record "$root"
        exit 0
        ;;
    --count | --check | --time)
        record "$root" "$1"
        exit 0
        ;;
    *)
        # Anything else is the comparison below.
        ;;
esac

# The ref is resolved to a commit first, so it can never be read as an option.
if ! commit=$(git rev-parse --verify --quiet --end-of-options "$1^{commit}"); then
    echo "error: '$1' is not a commit" >&2
    exit 2
fi
base="$scratch/base"
mkdir -p "$base"
git archive "$commit" -- Sources | tar -x -C "$base"
record "$base" > "$scratch/base.txt"
record "$root" > "$scratch/head.txt"
diff -u --label "$1" --label "working tree" "$scratch/base.txt" "$scratch/head.txt" || true
