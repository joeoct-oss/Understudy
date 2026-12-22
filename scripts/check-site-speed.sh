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
# Mbit/s, 150 ms), and the page must keep to three limits: how much it downloads, how soon its
# main content shows, and how much its content moves while it loads. A shared runner has slow
# moments, so a page gets up to three tries and passes on its first good one.
#
# Needs npx, jq and Chrome; CHROME_PATH names a Chrome that isn't in the usual place.
#
# Usage: scripts/check-site-speed.sh <address of the site>

set -euo pipefail

if [[ $# -ne 1 ]]; then
    echo "usage: scripts/check-site-speed.sh <address of the site>" >&2
    exit 2
fi
site="${1%/}"
lighthouse_version=13.9.1
most_tries=3
reports="$(mktemp -d)"
trap 'rm -rf -- "${reports:?}"' EXIT
summary="${GITHUB_STEP_SUMMARY:-/dev/null}"
failed=0

# check_page <path> <most kilobytes> <main content, ms>
check_page() {
    local path="$1" most_kilobytes="$2" most_content="$3"
    local report="$reports/report.json" attempt figures verdict size shown moved
    for ((attempt = 1; attempt <= most_tries; attempt++)); do
        # Throttled for real, rather than estimated from a fast load, which misjudges DocC's app.
        npx --yes "lighthouse@$lighthouse_version" "$site$path" \
            --only-audits=largest-contentful-paint,cumulative-layout-shift,total-byte-weight \
            --throttling-method=devtools --throttling.cpuSlowdownMultiplier=4 \
            --throttling.requestLatencyMs=150 --throttling.downloadThroughputKbps=1600 \
            --throttling.uploadThroughputKbps=750 \
            --chrome-flags="--headless=new --no-sandbox${CHROME_FLAGS:+ $CHROME_FLAGS}" \
            --output=json --output-path="$report" --quiet
        figures="$(jq --raw-output '
            .audits
            | [
                (."total-byte-weight".numericValue / 1024 | round),
                (."largest-contentful-paint".numericValue | round),
                (."cumulative-layout-shift".numericValue * 1000 | round / 1000)
              ]
            | map(tostring) | join(" ")' "$report")"
        verdict="$(jq --null-input --raw-output --arg figures "$figures" \
            --argjson kilobytes "$most_kilobytes" --argjson content "$most_content" '
            ($figures | split(" ") | map(tonumber)) as [$size, $shown, $moved]
            | if $size <= $kilobytes and $shown <= $content and $moved <= 0.05 then "passed" else "over" end')"
        read -r size shown moved <<< "$figures"
        echo "$path: $size KB, main content at $shown ms, movement $moved: $verdict on try $attempt"
        [[ "$verdict" == "over" ]] || break
    done
    echo "| $path | $size of $most_kilobytes KB | $shown of $most_content ms | $moved of 0.05 | $verdict |" >> "$summary"
    if [[ "$verdict" == "over" ]]; then
        echo "::error::$path is over its budget of $most_kilobytes KB, $most_content ms and 0.05 of movement."
        failed=1
    fi
}

{
    echo "## Speed on a phone"
    echo
    echo "| Page | Download | Main content | Movement | Result |"
    echo "| --- | --- | --- | --- | --- |"
} >> "$summary"

check_page / 90 1500
check_page /examples/ 90 1500
check_page /tutorials/understudy/writeyourfirsttestdouble/ 90 1500
check_page /documentation/understudy/ 320 2000
check_page /documentation/understudyhttp/stubserver/ 320 2000

exit "$failed"
