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
# Needs npx, jq and Chrome; CHROME_PATH names a Chrome that isn't in the usual place, and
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
lighthouse_version=13.9.1
most_tries=3
reports="$(mktemp -d)"
trap 'rm -rf -- "${reports:?}"' EXIT
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"
failed=0

# check_page <path> <most kilobytes> <most ms until it looks complete>
check_page() {
    local path="$1" most_kilobytes="$2" most_milliseconds="$3"
    local report="$reports/report.json" attempt figures verdict size shown moved
    for ((attempt = 1; attempt <= most_tries; attempt++)); do
        # Throttled for real, rather than estimated from a fast load.
        if ! npx --yes "lighthouse@$lighthouse_version" "$site$path" \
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
        figures="$(jq --raw-output '
            .audits
            | [
                (."total-byte-weight".numericValue / 1024 | round),
                (."speed-index".numericValue | round),
                (."cumulative-layout-shift".numericValue * 1000 | round / 1000)
              ]
            | map(tostring) | join(" ")' "$report")"
        verdict="$(jq --null-input --raw-output --arg figures "$figures" \
            --argjson kilobytes "$most_kilobytes" --argjson milliseconds "$most_milliseconds" '
            ($figures | split(" ") | map(tonumber)) as [$size, $shown, $moved]
            | if $size <= $kilobytes and $shown <= $milliseconds and $moved <= 0.05 then "passed" else "over" end')"
        read -r size shown moved <<< "$figures"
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
