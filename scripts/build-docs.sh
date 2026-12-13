#!/usr/bin/env bash
#
#  build-docs.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#

# Builds the docs of each documented product, Understudy, UnderstudySamples and UnderstudyHTTP:
# its DocC catalog with the API docs of its public symbols, with warnings as errors, so a broken
# symbol link, article link or tutorial directive fails here instead of on the Swift Package
# Index, which builds the same three (.spi.yml). It uses only the Swift toolchain: SwiftPM writes
# the symbol graphs and `docc` builds each catalog, so the package needs no docs plugin. Each
# archive is written to .build/docs/<module>.doccarchive.
#
# Usage: scripts/build-docs.sh

set -euo pipefail
cd "$(dirname "$0")/.."

modules=(Understudy UnderstudySamples UnderstudyHTTP)
output=".build/docs"

swift package dump-symbol-graph --minimum-access-level public
rm -rf -- "${output:?}"

for module in "${modules[@]}"; do
    graphs="$output/symbol-graphs/$module"
    mkdir -p "$graphs"
    # Only this module's graphs: DocC builds one module at a time, and the others belong to the
    # other products, the macros and swift-syntax.
    found=0
    for graph in ".build/"*"/symbolgraph/$module.symbols.json" ".build/"*"/symbolgraph/$module@"*".symbols.json"; do
        if [[ -f "$graph" ]]; then
            cp "$graph" "$graphs/"
            found=1
        fi
    done
    if [[ "$found" -eq 0 ]]; then
        echo "error: swift package dump-symbol-graph wrote no graph for the $module module." >&2
        exit 1
    fi

    module_lowercased=$(tr '[:upper:]' '[:lower:]' <<< "$module")
    docc convert "Sources/$module/$module.docc" \
        --additional-symbol-graph-dir "$graphs" \
        --fallback-display-name "$module" \
        --fallback-bundle-identifier "com.github.joeoct-oss.$module_lowercased" \
        --output-path "$output/$module.doccarchive" \
        --warnings-as-errors
    echo "$module's docs build with no warnings: $output/$module.doccarchive"
done
