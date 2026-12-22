#!/usr/bin/env bash
#
#  build-site.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Builds the website into .build/site: the hand-written pages in site/, the documentation of the
# three products, and the examples and tutorials pages. It runs in two parts, which the Website
# workflow runs in two jobs, and which run one after the other with no argument:
# - docs, which needs the Swift toolchain: scripts/build-docs.sh builds each product's DocC
#   archive, with warnings as errors, and `docc merge` combines them into
#   .build/docs/Combined.doccarchive, so links between the products work.
# - pages, which needs Python 3.11 or later: site/ goes into .build/site,
#   scripts/build-docs-pages.py writes the documentation pages from the combined archive's data,
#   scripts/build-examples.py the examples pages from the tests they show,
#   scripts/build-tutorials.py the tutorial pages from the .tutorial files, and
#   scripts/finish-site.py gives every page the site's top bar and appearance.
#
# Usage: scripts/build-site.sh [docs | pages]

set -euo pipefail
cd "$(dirname "$0")/.."

part="${1:-all}"
if [[ "$part" != "all" && "$part" != "docs" && "$part" != "pages" ]]; then
    echo "usage: scripts/build-site.sh [docs | pages]" >&2
    exit 1
fi

docs=".build/docs"
output=".build/site"

if [[ "$part" != "pages" ]]; then
    scripts/build-docs.sh
    rm -rf -- "${docs:?}/Combined.doccarchive"
    docc merge \
        "$docs/Understudy.doccarchive" \
        "$docs/UnderstudyHTTP.doccarchive" \
        "$docs/UnderstudySamples.doccarchive" \
        --synthesized-landing-page-name Documentation \
        --synthesized-landing-page-topics-style list \
        --output-path "$docs/Combined.doccarchive"
fi
if [[ "$part" == "docs" ]]; then
    echo "The combined docs are in $docs/Combined.doccarchive."
    exit 0
fi
if [[ ! -d "$docs/Combined.doccarchive/documentation" ]]; then
    echo "error: $docs/Combined.doccarchive holds no docs: run scripts/build-site.sh docs first." >&2
    exit 1
fi

rm -rf -- "${output:?}"
mkdir -p "$output"
# DocC's own tutorial pages mark the addresses scripts/build-tutorials.py writes over.
cp -R "$docs/Combined.doccarchive/tutorials" "$output/"
cp -R site/. "$output/"
# The pages' shared parts and each section's list of words are build inputs, not pages.
rm -rf -- "${output:?}/templates" "${output:?}/documentation/documentation.toml" \
    "${output:?}/examples/examples.toml" "${output:?}/tutorials/tutorials.toml"

python3 -I scripts/build-docs-pages.py "$docs/Combined.doccarchive" "$output"
python3 -I scripts/build-examples.py "$output"
python3 -I scripts/build-tutorials.py "$output"
python3 -I scripts/finish-site.py "$output"

echo "The site is in $output."
