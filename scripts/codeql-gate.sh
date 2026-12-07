#!/usr/bin/env bash
#
#  codeql-gate.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/codeql-gate.sh, so change it only in
# engineering-standards.
#
# The CodeQL gates' one rule, for codeql.yml's "CodeQL gate" (category /language:python) and
# codeql-swift.yml's "CodeQL Swift gate" (/language:swift): a pull request or merge group fails
# when its scan didn't pass, when GitHub hasn't finished processing the scan's upload, or when its
# ref has an open alert in that category, of high severity or higher or an error, that main
# doesn't have.
# - The analyze action only warns when its wait for GitHub to process the upload times out, so
#   the alerts could still be an earlier scan's: the upload must be complete.
# - Only the category's own alerts count, so an alert from another scan, such as the workflow
#   scan codeql.yml ran before zizmor owned workflow security, isn't this gate's to judge.
# - Each list of alerts is read on its own, so a failed lookup fails the gate instead of reading
#   as none.
#
# Usage: GH_TOKEN=<token with security-events: read> GH_REPO=<owner/repo> GITHUB_REF=<ref> \
#        SCAN=<result of the scan job> SARIF_ID=<the scan's sarif-id> \
#        scripts/codeql-gate.sh <category> <name of the scan, for messages>

set -euo pipefail

category="$1"
scan_name="$2"

if [[ "$SCAN" != "success" ]]; then
    echo "::error::The $scan_name scan didn't pass: $SCAN."
    exit 1
fi

status=$(gh api "repos/$GH_REPO/code-scanning/sarifs/${SARIF_ID:?no sarif-id from the scan}" \
    --jq '.processing_status')
if [[ "$status" != "complete" ]]; then
    echo "::error::GitHub hasn't finished processing this scan's upload ($SARIF_ID): $status."
    exit 1
fi

blocking=".[] | select(.most_recent_instance.category == \"$category\")
    | select(.rule.security_severity_level == \"high\"
    or .rule.security_severity_level == \"critical\" or .rule.severity == \"error\")
    | (.number | tostring) + \" \" + .rule.id + \" \" + .html_url"
list() {
    gh api --paginate --jq "$blocking" \
        "repos/$GH_REPO/code-scanning/alerts?ref=$1&state=open&tool_name=CodeQL&per_page=100"
}
on_main=$(list refs/heads/main)
on_ref=$(list "$GITHUB_REF")
new_alerts=""
while read -r number rule link; do
    if [[ -n "$number" ]] && ! grep --quiet "^$number " <<< "$on_main"; then
        new_alerts+="$rule $link"$'\n'
    fi
done <<< "$on_ref"
if [[ -n "$new_alerts" ]]; then
    echo "::error::New $scan_name alerts of high severity or higher, or errors:"
    echo "$new_alerts"
    exit 1
fi
echo "No new $scan_name alert of high severity or higher, and no error, on $GITHUB_REF."
