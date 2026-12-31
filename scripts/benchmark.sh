#!/usr/bin/env bash
#
#  benchmark.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Measures what Understudy costs a project that uses it, and prints one Markdown table. Each row is
# a median with its range over 10 runs, after warm-up runs. The areas:
# - spies, arguments, written, fakes, feeds, waiting, clock, sleepers, traits: the benchmarks in
#   Benchmarks/, a package of its own, run one at a time in debug, as a project builds its tests.
#   What came after 0.9 has areas of its own, which a comparison leaves out where an older commit
#   can't build them: answers by argument, calls through written spies, calls passed on to a working
#   fake, stream feeds, and a clock with many sleepers;
# - requests, bodies, server-clock: the stub server's benchmarks, in the same package. A row whose
#   name ends in "floor" is the same work through a bare protocol class that answers at once, so what
#   the stub server costs is the row before it less the floor;
# - servers: a server's whole life in a test, the first of a process and after many others. Each run
#   is a process of its own, and none warms it up;
# - samples, fixtures: making a sample beside a memberwise `init`, and loading a JSON fixture from a
#   small bundle and a large one;
# - plugin: each command of the tool the spy plugin runs, on generated modules;
# - macros: how long the macros take to expand the corpus, Benchmarks/Corpus/, in process
#   (scripts/compare-expansions.sh --time);
# - instructions: how many instructions the macros take for each file of the corpus, on Linux with
#   valgrind (scripts/compare-expansions.sh --instructions). Two counts repeat almost exactly, so
#   they show a small change that a time on a shared machine can't;
# - code: how much code the macros write for the corpus and for the sources under Tests/
#   (scripts/compare-expansions.sh --count); it never varies from run to run;
# - build: how long `swift build --build-tests` takes for a generated test target of 100 doubles,
#   each with 10 requirements, and one of 10 protocols, each inheriting the one before: after a
#   change to every double, and after a change to one;
# - build-shapes: the same for 100 doubles that use what the macros took from 1.1 on;
# - build-fakes: the same for 100 class doubles with a working fake behind them, beside the same
#   doubles without one;
# - build-samples: the same for 100 structs of 10 properties and 100 enums of 5 cases with `@Sample`,
#   beside the same types without it;
# - build-plugin: a module of 100 protocols and a test target that uses their spies, written by the
#   spy plugin, beside the same with `@GenerateSpies` in the module: after an edit to every
#   protocol, to one, to one test, and to nothing. A clean build isn't timed, since most of it is
#   swift-syntax;
# - build-pasted, build-shapes-pasted: the doubles of build and build-shapes with the written code
#   pasted in place of the macros. What a build takes less than its pair is the macros' work, and
#   the rest is the compiler's on what they wrote.
# - build-xcode, on a Mac and only when named: the spy plugin's sample app, PluginSample/, built by
#   xcodebuild, clean and with nothing changed.
# The build areas are minutes of builds, so they run only when named, or with --all.
# Timings vary from machine to machine and run to run: compare numbers from the same machine. The line
# above the table names it: the Swift version, the system and how many cores it has.
#
# With `--compare`, it measures the working tree and another commit in turns and says which rows
# moved: scripts/compare-benchmarks.py, whose header holds the rules. Call a number faster or slower
# only from there. That script runs this one for each side and sets:
# - BENCHMARK_RUNS and BENCHMARK_WARM_UPS: the runs of each benchmark that are kept, and those before
#   them that aren't;
# - BENCHMARK_COMPARING: builds only the suite being run, since an older side may not build them all,
#   and leaves out what isn't the same on both sides, such as the sources under Tests/;
# - BENCHMARK_PACKAGES: the folder the generated packages stay in from one run to the next.
#
# Usage: scripts/benchmark.sh [--all] [--only <area>]...
#        scripts/benchmark.sh --compare <git ref> [--all] [--only <area>]... [--rounds <n>]
#            [--most-more <percent>]
#        scripts/benchmark.sh --machine   prints the line that names the machine

set -euo pipefail
cd "$(dirname "$0")/.."

root="$PWD"
runs="${BENCHMARK_RUNS:-10}"
warm_ups="${BENCHMARK_WARM_UPS:-2}"
if [[ "${1:-}" == --compare ]]; then
    shift
    exec python3 -I scripts/compare-benchmarks.py "$@"
fi

# The machine the numbers are from, as "Swift 6.4.3, Linux x86_64, 4 cores".
machine() {
    local version
    version=$(swift --version 2> /dev/null | sed -n 's/.*Swift version \([0-9.]*\).*/\1/p')
    echo "Swift ${version:-of unknown version}, $(uname -sm), $(getconf _NPROCESSORS_ONLN) cores"
}

if [[ "${1:-}" == --machine ]]; then
    echo "$(machine)."
    exit 0
fi

areas=()
all=false
while [[ $# -gt 0 ]]; do
    case "$1" in
        --all) all=true ;;
        --only)
            shift
            areas+=("${1:?--only needs an area}")
            ;;
        *)
            echo "usage: $0 [--all] [--only <area>]... (the header of this script lists the areas)" >&2
            exit 2
            ;;
    esac
    shift
done
if [[ ${#areas[@]} -eq 0 ]]; then
    areas=(spies arguments written fakes feeds waiting clock sleepers traits requests bodies server-clock servers samples fixtures plugin macros)
    if command -v valgrind > /dev/null; then
        areas+=(instructions)
    else
        echo "No valgrind here, so no instructions are counted." >&2
    fi
    areas+=(code)
    if $all; then
        areas+=(build build-shapes build-fakes build-samples build-plugin build-pasted build-shapes-pasted)
    fi
fi

scratch=$(mktemp -d)
trap 'rm -rf -- "${scratch:?}"' EXIT
table="$scratch/table.md"
touch "$table"

# Runs the Benchmarks/ suite named `$1`, which adds its rows to the table. The package gets the
# root package's pins, so it measures the swift-syntax the package is built and tested with.
run_suite() {
    local suite="$1"
    cp Package.resolved Benchmarks/
    if [[ -n "${BENCHMARK_COMPARING:-}" ]]; then
        export BENCHMARK_SUITES="$suite"
    fi
    BENCHMARK_TABLE="$table" swift test --package-path Benchmarks --no-parallel --filter "^$suite\." >&2
}

# Adds a row for each kind of server `ServerBenchmarks` samples, from one process a run.
server_rows() {
    local whole_table="$table" kind run
    for kind in 0 999 9999 floor; do
        table="$scratch/server-$kind.md"
        touch "$table"
        for run in $(seq "$runs"); do
            BENCHMARK_SERVER="$kind" run_suite ServerBenchmarks
        done
        local summary
        summary=$(awk -F ' \\| ' '{ print $3 }' "$table" | summarize)
        awk -F ' \\| ' -v median="${summary%%|*}" -v range="${summary#*|}" 'NR == 1 {
            printf "%s | %s | %s | %s | %s\n", $1, $2, median, range, $5
        }' "$table" >> "$whole_table"
    done
    table="$whole_table"
}

# Adds the macro rows: expansion time, from the tool's median, fastest and slowest lines.
macro_rows() {
    local out
    out=$(scripts/compare-expansions.sh --time)
    local sources median fastest slowest
    sources=$(awk '/^sources/ {print $2}' <<< "$out")
    median=$(awk '/^median/ {print $3}' <<< "$out")
    fastest=$(awk '/^fastest/ {print $3}' <<< "$out")
    slowest=$(awk '/^slowest/ {print $3}' <<< "$out")
    echo "| Macros | Expanding the $sources files of the corpus | $median | $fastest–$slowest | ms |" >> "$table"
}

# Adds a row for each corpus file with the instructions its expansion takes, in millions.
instruction_rows() {
    local counts
    counts=$(scripts/compare-expansions.sh --instructions)
    awk -F ': instructions ' '{
        name = $1
        sub(/.*\//, "", name)
        sub(/\.swift$/, "", name)
        printf "| Macro work | Expanding `%s` of the corpus | %.2f | – | million instructions |\n", name, $2 / 1e6
    }' <<< "$counts" >> "$table"
}

# Adds the generated code rows for the corpus and for the sources under Tests/. They never vary, so they have no range. A file whose macros are refused can lose code, so a count can be
# negative.
code_rows() {
    local out
    if [[ -n "${BENCHMARK_COMPARING:-}" ]]; then
        code_total "of the corpus" "$(scripts/compare-expansions.sh --count-corpus)"
        return
    fi
    out=$(scripts/compare-expansions.sh --count)
    code_total "of the corpus" "$(grep '^Benchmarks/Corpus/' <<< "$out")"
    code_total "under \`Tests/\`" "$(grep '^Tests/' <<< "$out")"
}

# Adds the two rows for the macro uses `$1` names, summed over their files' lines, `$2`.
code_total() {
    local where="$1" out="$2" totals uses lines declarations
    totals=$(awk -F ', ' '
        /: sources [0-9]+, macro uses [0-9]+, lines written -?[0-9]+, declarations written -?[0-9]+$/ {
            sub(/.* /, "", $(NF - 2)); sub(/.* /, "", $(NF - 1)); sub(/.* /, "", $NF)
            uses += $(NF - 2); lines += $(NF - 1); declarations += $NF; next
        }
        { unread = 1; exit 1 }
        END { if (unread || !NR) exit 1; print uses, lines, declarations }' <<< "$out") || {
        echo "error: compare-expansions.sh --count printed a line this script can't read" >&2
        return 1
    }
    read -r uses lines declarations <<< "$totals"
    {
        echo "| Generated code | Lines written for the $uses macro uses $where | $lines | – | lines |"
        echo "| Generated code | Declarations written for the $uses macro uses $where | $declarations | – | declarations |"
    } >> "$table"
}

# Prints the median, fastest and slowest of the numbers on standard input, as "median|range".
summarize() {
    sort -n | awk '{ v[NR] = $1 } END {
        m = (NR % 2) ? v[(NR + 1) / 2] : (v[NR / 2] + v[NR / 2 + 1]) / 2
        printf "%.1f|%.1f–%.1f\n", m, v[1], v[NR]
    }'
}

# The time now in seconds, with its fraction, which the `date` of a Mac doesn't give.
seconds_now() {
    python3 -I -c 'import time; print(f"{time.time():.3f}")'
}

# The seconds `swift build --build-tests` takes in the package at `$1`; fails when the build does.
build_seconds() {
    local package="$1" start end
    start=$(seconds_now)
    swift build --package-path "$package" --build-tests --quiet >&2 || return 1
    end=$(seconds_now)
    awk -v s="$start" -v e="$end" 'BEGIN { printf "%.2f\n", e - s }'
}

# How `build_row` changes a file before each build. `edit` is for a file whose spy a tool writes: one
# that was only touched gets the same spy, which the tool doesn't write again.
change='touch'

# Gives the requirement named `revision<n>` in each of the files `$1`... a name it hasn't had.
edit() {
    local file
    revision=$((${revision:-0} + 1))
    for file in "$@"; do
        sed "s/revision[0-9]*/revision$revision/" "$file" > "$scratch/edited.swift"
        cp "$scratch/edited.swift" "$file"
    done
}

# Times the warm-up and the kept builds of the package at `$1` after changing the files `$3`..., if
# any, and adds the row named `$2`.
build_row() {
    local package="$1" name="$2"
    shift 2
    local times=() run
    for run in $(seq "$((warm_ups + runs))"); do
        if [[ $# -gt 0 ]]; then
            "$change" "$@"
        fi
        local seconds
        seconds=$(build_seconds "$package") || exit 1
        if [[ $run -gt $warm_ups ]]; then
            times+=("$seconds")
        fi
    done
    local summary
    summary=$(printf '%s\n' "${times[@]}" | summarize)
    echo "| Build | $name | ${summary%%|*} | ${summary#*|} | s |" >> "$table"
}

# Writes the generated package `$1` with the files of the kind `$2`, builds it once, and sets
# `package` to its folder. With a third argument, `pasted`, the code the macros write takes their
# place in its files.
make_package() {
    package="${BENCHMARK_PACKAGES:-$scratch}/$1"
    python3 -I "$root/Benchmarks/generate-build-package.py" "$root" "$package" "$2"
    if [[ "${3:-}" == pasted ]]; then
        scripts/compare-expansions.sh --expand "$package/Tests"
    fi
    cp Package.resolved "$package/"
    swift build --package-path "$package" --build-tests --quiet >&2
}

# Adds the rows for the 100 files of the target `$1`, called `$2`: all changed, and one.
target_rows() {
    local files=("$package/Tests/$1"/*.swift)
    build_row "$package" "$2, every file changed" "${files[@]}"
    build_row "$package" "$2, one file changed" "${files[0]}"
}

# Adds the build rows of the doubles 0.9 measured.
build_rows() {
    make_package build doubles
    target_rows ManyDoubles "100 doubles of 10 requirements"
    local chain=("$package"/Tests/InheritedProtocols/*.swift)
    build_row "$package" "10 inherited protocols, every protocol changed" "${chain[@]}"
}

# Adds the build rows of class doubles without a working fake and with one.
fake_build_rows() {
    make_package fakes fakes
    target_rows PlainClasses "100 class doubles of 10 functions"
    target_rows ForwardingClasses "100 class doubles of 10 functions, in front of a fake"
}

# Adds the build rows of types with `@Sample` and of the same types without it.
sample_build_rows() {
    make_package samples samples
    target_rows SampledTypes "100 structs and 100 enums with \`@Sample\`, and a test that makes each"
    target_rows PlainTypes "The same types without \`@Sample\`"
}

# Adds the build rows of a module of 100 protocols and its tests, the spies written by the plugin and
# by the macro in the module itself.
plugin_build_rows() {
    make_package plugin plugin
    change='edit'
    local module name
    for module in Orders SpiedOrders; do
        name="100 protocols of another module, spies by the plugin"
        if [[ "$module" == SpiedOrders ]]; then
            name="100 protocols of another module, spies by \`@GenerateSpies\` there"
        fi
        target_rows "$module" "$name"
        build_row "$package" "$name, one test changed" "$package/Tests/${module}Tests/Service000Tests.swift"
        build_row "$package" "$name, nothing changed"
    done
    change='touch'
}

# Adds the build rows of the spy plugin's sample app in Xcode, for a Mac.
xcode_rows() {
    if ! command -v xcodebuild > /dev/null; then
        echo "error: build-xcode needs Xcode" >&2
        exit 2
    fi
    local project=PluginSample/PluginSample.xcodeproj
    mkdir -p "$project/project.xcworkspace/xcshareddata/swiftpm"
    cp Package.resolved "$project/project.xcworkspace/xcshareddata/swiftpm/"
    local actions name run start end times summary
    for actions in "clean build-for-testing" build-for-testing; do
        name="The spy plugin's sample app in Xcode, nothing changed"
        if [[ "$actions" == clean* ]]; then
            name="The spy plugin's sample app in Xcode, a clean build with swift-syntax"
        fi
        times=()
        for run in $(seq "$((warm_ups + runs))"); do
            start=$(seconds_now)
            # shellcheck disable=SC2086 # two actions are two words
            xcodebuild $actions -quiet -project "$project" -scheme SampleApp \
                -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath "$scratch/xcode" \
                -skipMacroValidation -onlyUsePackageVersionsFromResolvedFile >&2
            end=$(seconds_now)
            if [[ $run -gt $warm_ups ]]; then
                times+=("$(awk -v start="$start" -v end="$end" 'BEGIN { printf "%.2f\n", end - start }')")
            fi
        done
        summary=$(printf '%s\n' "${times[@]}" | summarize)
        echo "| Build | $name | ${summary%%|*} | ${summary#*|} | s |" >> "$table"
    done
}

# Adds a row named `$1` with the milliseconds the spy plugin's tool takes to run with the rest of the
# arguments. SwiftPM builds the tool in debug for a plugin, so it is built in debug here.
tool_row() {
    local name="$1"
    shift
    python3 -I - "$name" "$warm_ups" "$runs" "$tool" "$@" >> "$table" << 'EOF'
import statistics, subprocess, sys, time

name, warm_ups, runs, *command = sys.argv[1:]
times = []
for _ in range(int(warm_ups) + int(runs)):
    start = time.perf_counter()
    subprocess.run(command, check=True, stdout=sys.stderr)
    times.append((time.perf_counter() - start) * 1e3)
kept = times[int(warm_ups):]
print(f"| Spy plugin | {name} | {statistics.median(kept):.0f} | {min(kept):.0f}–{max(kept):.0f} | ms |")
EOF
}

# Adds the rows of each command of the spy plugin's tool, on modules of several sizes.
plugin_rows() {
    swift build --product understudy-spies --quiet >&2
    local tool modules module size
    tool="$(swift build --show-bin-path)/understudy-spies"
    modules="${BENCHMARK_PACKAGES:-$scratch}/modules"
    python3 -I "$root/Benchmarks/generate-build-package.py" "$root" "$modules" modules
    for module in Names Crowded Sparse Family; do
        find "$modules/Tests/$module" -name '*.swift' | LC_ALL=C sort > "$modules/$module.txt"
    done
    tool_row "\`test-names\` on 500 test files" test-names --sources "$modules/Names.txt" --output "$modules/names.swift"
    for module in Crowded Sparse Family; do
        case "$module" in
            Crowded) size="100 files with 100 marked protocols" ;;
            Sparse) size="1,000 files with 10 marked protocols" ;;
            *) size="10 marked protocols that inherit one" ;;
        esac
        tool_row "\`write\` on $size" write --module "$module" --sources "$modules/$module.txt" \
            --test-names "$modules/names.swift" --public-spies "$modules/$module-public.swift" \
            --internal-spies "$modules/$module-internal.swift" --list "$modules/$module-list.swift"
    done
    printf '%s\n' "$modules/Crowded-list.swift" > "$modules/lists.txt"
    tool_row "\`check\` on a list of 100 protocols" check --lists "$modules/lists.txt" --output "$modules/check.swift"
}

for area in "${areas[@]}"; do
    case "$area" in
        spies) run_suite SpyBenchmarks ;;
        arguments) run_suite ArgumentBenchmarks ;;
        written) run_suite WrittenSpyBenchmarks ;;
        fakes) run_suite WorkingFakeBenchmarks ;;
        feeds) run_suite StreamFeedBenchmarks ;;
        sleepers) run_suite SleeperBenchmarks ;;
        waiting) run_suite WaitingBenchmarks ;;
        clock) run_suite ClockBenchmarks ;;
        traits) run_suite TraitBenchmarks ;;
        requests) run_suite RequestBenchmarks ;;
        bodies) run_suite BodyBenchmarks ;;
        server-clock) run_suite ServerClockBenchmarks ;;
        servers) server_rows ;;
        samples) run_suite SampleBenchmarks ;;
        fixtures) run_suite FixtureBenchmarks ;;
        plugin) plugin_rows ;;
        macros) macro_rows ;;
        instructions) instruction_rows ;;
        code) code_rows ;;
        build) build_rows ;;
        build-shapes)
            make_package shapes shapes
            target_rows ManyShapes "100 doubles of newer shapes"
            ;;
        build-fakes) fake_build_rows ;;
        build-samples) sample_build_rows ;;
        build-plugin) plugin_build_rows ;;
        build-xcode) xcode_rows ;;
        build-pasted)
            make_package pasted doubles pasted
            target_rows ManyDoubles "100 doubles of 10 requirements, their code pasted in"
            ;;
        build-shapes-pasted)
            make_package shapes-pasted shapes pasted
            target_rows ManyShapes "100 doubles of newer shapes, their code pasted in"
            ;;
        *)
            echo "error: unknown area '$area'" >&2
            exit 2
            ;;
    esac
done

echo "$(machine)."
echo
echo "| Area | Measure | Median | Range | Unit |"
echo "| --- | --- | --- | --- | --- |"
cat "$table"
