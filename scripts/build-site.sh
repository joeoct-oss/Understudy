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
# - pages, which needs Python 3.11 or later and perl: the combined archive and site/ go into
#   .build/site, every DocC page gets the site's second theme layer (site/css/docc.css,
#   site/js/docc.js, and site/docc/header.html as DocC's custom header, the top bar that links
#   back to the landing page), scripts/build-examples.py writes the examples pages from the
#   tests they show, and scripts/build-tutorials.py writes the site's own tutorial pages from the
#   .tutorial files, over DocC's.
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
# The header, the pages' frame and the examples' and tutorials' word lists are build inputs, not
# pages.
rm -rf -- "${output:?}/docc" "${output:?}/templates" "${output:?}/examples/examples.toml" \
    "${output:?}/tutorials/tutorials.toml"

# The header without its file comment, on one line, for DocC's custom-header template.
header=$(sed '/^<!--/,/^-->/d' site/docc/header.html | tr '\n' ' ')
export SITE_DOCS_HEAD='<link rel="preload" href="/fonts/inter-latin-variable.woff2" as="font" type="font/woff2" crossorigin><link rel="stylesheet" href="/css/docc.css"><script defer src="/js/docc.js"></script>'
# DocC's renderer shows a template with this id in a custom-header element, in its shadow root.
export SITE_DOCS_HEADER="<template id=\"custom-header\">$header</template>"

for folder in "$output/documentation" "$output/tutorials"; do
    if [[ ! -d "$folder" ]]; then
        echo "error: the docs have no ${folder#"$output"/} folder." >&2
        exit 1
    fi
done

# The list goes to a file first, so set -e stops the script when find fails.
page_list=$(mktemp)
trap 'rm -f -- "$page_list"' EXIT
find "$output/documentation" "$output/tutorials" -name index.html -print0 > "$page_list"

pages=0
while IFS= read -r -d '' page; do
    # perl, not sed, so neither the header's characters nor a GNU or BSD sed flag matter.
    perl -0pi -e 's{</head>}{$ENV{SITE_DOCS_HEAD}</head>}; s{(<body[^>]*>)}{$1$ENV{SITE_DOCS_HEADER}}' "$page"
    if ! grep -q 'id="custom-header"' "$page"; then
        echo "error: $page has no <body> tag to put the site's header after." >&2
        exit 1
    fi
    pages=$((pages + 1))
done < "$page_list"
if ((pages == 0)); then
    echo "error: found no DocC pages to restyle in $output." >&2
    exit 1
fi

python3 -I scripts/build-examples.py "$output"
python3 -I scripts/build-tutorials.py "$output"

echo "The site is in $output, with $pages DocC pages restyled."
