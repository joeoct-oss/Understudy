#!/usr/bin/env bash
#
#  main-swift-result.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/main-swift-result.sh, so change it only in
# engineering-standards.
#
# Prints "<analysis id> <commit>" for main's newest CodeQL Swift result, or nothing when main has
# none. codeql-swift.yml runs it to decide whether tonight's scan is needed, and to fetch the
# result a pull request that touches no Swift uploads again for its own commit.
# - Main gets a Python result on every push, and a Swift one only when a push touches Swift, so
#   the newest Swift result can sit many pages back. It reads page after page, newest first, and
#   stops at the first Swift result or at an empty page.
#
# Usage: GH_TOKEN=<token with security-events: read> GH_REPO=<owner/repo> \
#        scripts/main-swift-result.sh

set -euo pipefail

page=1
while :; do
    response=$(gh api "repos/$GH_REPO/code-scanning/analyses?ref=refs/heads/main&tool_name=CodeQL&per_page=100&page=$page")
    if [[ $(jq 'length' <<< "$response") -eq 0 ]]; then
        exit 0
    fi
    result=$(jq --raw-output \
        'first(.[] | select(.category == "/language:swift")) | "\(.id) \(.commit_sha)"' \
        <<< "$response")
    if [[ -n "$result" ]]; then
        echo "$result"
        exit 0
    fi
    page=$((page + 1))
done
