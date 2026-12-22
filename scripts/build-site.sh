#!/usr/bin/env bash
#
#  build-site.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Builds the website into .build/site: the hand-written pages in site/, the documentation of the
# three products as DocC's own pages, restyled, and the examples pages. It runs in two parts,
# which the Website workflow runs in two jobs, and which run one after the other with no argument:
# - docs, which needs the Swift toolchain: scripts/build-docs.sh builds each product's archive,
#   with warnings as errors, and `docc merge` combines them into .build/docs/Combined.doccarchive,
#   so /documentation/ lists all three and links between them work.
# - pages, which needs Python 3.11 or later: the combined archive and site/ go into .build/site,
#   scripts/build-examples.py writes the examples pages from the tests they show,
#   scripts/build-tutorials.py writes the site's own tutorial pages from the .tutorial files, over
#   DocC's, scripts/build-docs-openings.py puts the opening of each documentation page in the page
#   itself, and scripts/finish-site.py gives every page the site's top bar and appearance, and
#   DocC's pages the site's second theme layer (site/css/docc.css and site/js/docc.js).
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
cp -R "$docs/Combined.doccarchive/." "$output/"
# DocC's own root page and favicon give way to the landing page and the site's mark. Every DocC
# page has its own index.html under /documentation/ or /tutorials/, so none needs the root one.
rm -f -- "$output/index.html" "$output/favicon.ico"
cp -R site/. "$output/"
# The pages' shared parts and the examples' and tutorials' word lists are build inputs, not pages.
rm -rf -- "${output:?}/templates" "${output:?}/examples/examples.toml" \
    "${output:?}/tutorials/tutorials.toml"

python3 -I scripts/build-examples.py "$output"
python3 -I scripts/build-tutorials.py "$output"
python3 -I scripts/build-docs-openings.py "$output"
python3 -I scripts/finish-site.py "$output"

echo "The site is in $output."
