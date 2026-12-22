#!/usr/bin/env bash
#
#  check-site-speed.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Holds the website to its speed budget, on a deployed copy of it. Lighthouse opens one page of
# each kind the way a middling phone on a slow network would (four times slower processor, 1.6
# Mbit/s, 150 ms), and the page must keep to three limits: how much it downloads, how soon it
# looks complete, and how much its content moves while it loads. A shared runner has slow moments,
# so a page gets up to three tries and passes on its first good one.
#
# "Looks complete" is Lighthouse's Speed Index, taken from pictures of the screen, so it counts all
# of the first screen, not only its largest part.
#
# Lighthouse and all it needs come from npm at the versions scripts/site-speed/package-lock.json pins,
# each checked against its recorded hash, with no install script run.
#
# Needs npm, jq and Chrome; CHROME_PATH names a Chrome that isn't in the usual place, and
# CHROME_FLAGS adds to its flags, such as --no-sandbox where it runs as root in a container.
#
# Usage: scripts/check-site-speed.sh <address of the site>

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: scripts/check-site-speed.sh <address of the site>" >&2
    exit 2
fi
site="${1%/}"
if [[ -z "$site" ]]; then
    echo "::error::The site is deployed, but its log held no address, so its speed wasn't checked."
    exit 1
fi
most_tries=3
reports="$(mktemp -d)"
trap 'rm -rf -- "${reports:?}"' EXIT
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"
failed=0

tools="$reports/tools"
mkdir "$tools"
cp -- "$(dirname "${BASH_SOURCE[0]}")"/site-speed/package*.json "$tools"
for ((attempt = 1; ; attempt++)); do
    ! npm ci --prefix "$tools" --ignore-scripts --no-audit --no-fund || break
    if [[ "$attempt" -eq "$most_tries" ]]; then
        echo "::error::Lighthouse couldn't be installed in $most_tries tries, so the site's speed wasn't checked."
        exit 1
    fi
done
lighthouse="$tools/node_modules/.bin/lighthouse"

# check_page <path> <most kilobytes> <most ms until it looks complete>
check_page() {
    local path="$1" most_kilobytes="$2" most_milliseconds="$3"
    local report="$reports/report.json" attempt figures verdict size shown moved
    for ((attempt = 1; attempt <= most_tries; attempt++)); do
        # Throttled for real, rather than estimated from a fast load.
        if ! "$lighthouse" "$site$path" \
            --only-audits=speed-index,cumulative-layout-shift,total-byte-weight \
            --throttling-method=devtools --throttling.cpuSlowdownMultiplier=4 \
            --throttling.requestLatencyMs=150 --throttling.downloadThroughputKbps=1600 \
            --throttling.uploadThroughputKbps=750 \
            --chrome-flags="--headless=new${CHROME_FLAGS:+ $CHROME_FLAGS}" \
            --output=json --output-path="$report" --quiet; then
            verdict="failed" size="?" shown="?" moved="?"
            echo "$path: Lighthouse didn't finish on try $attempt"
            continue
        fi
        # Judged on the figures as measured; the ones it prints are rounded up, so that a page a
        # little over its budget never reads as one that keeps to it.
        figures="$(jq --raw-output \
            --argjson kilobytes "$most_kilobytes" --argjson milliseconds "$most_milliseconds" '
            .audits
            | (."total-byte-weight".numericValue / 1024) as $size
            | ."speed-index".numericValue as $shown
            | ."cumulative-layout-shift".numericValue as $moved
            | (if $size <= $kilobytes and $shown <= $milliseconds and $moved <= 0.05 then "passed" else "over" end) as $verdict
            | [($size | ceil), ($shown | ceil), ($moved * 1000 | ceil / 1000), $verdict]
            | map(tostring) | join(" ")' "$report")"
        read -r size shown moved verdict <<< "$figures"
        echo "$path: $size KB, looks complete at $shown ms, movement $moved: $verdict on try $attempt"
        [[ "$verdict" != "passed" ]] || break
    done
    echo "| $path | $size of $most_kilobytes KB | $shown of $most_milliseconds ms | $moved of 0.05 | $verdict |" >> "$summary"
    if [[ "$verdict" == "over" ]]; then
        echo "::error::$path is over its budget of $most_kilobytes KB, $most_milliseconds ms and 0.05 of movement."
        failed=1
    elif [[ "$verdict" == "failed" ]]; then
        echo "::error::Lighthouse didn't finish on $path in $most_tries tries."
        failed=1
    fi
}

{
    echo "## Speed on a phone"
    echo
    echo "| Page | Download | Looks complete | Movement | Result |"
    echo "| --- | --- | --- | --- | --- |"
} >> "$summary"

check_page / 90 1500
check_page /examples/ 90 1500
check_page /tutorials/understudy/writeyourfirsttestdouble/ 90 1500
check_page /documentation/understudy/ 90 1500
check_page /documentation/understudyhttp/stubserver/ 90 1500

exit "$failed"
