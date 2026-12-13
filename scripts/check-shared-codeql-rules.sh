#!/usr/bin/env bash
#
#  check-shared-codeql-rules.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' workflows/ folder, and each
# repository holds an unchanged copy at scripts/check-shared-codeql-rules.sh, so change it only in
# engineering-standards.
#
# Checks, before a CodeQL scan starts, that it can read the organization's shared CodeQL rules,
# so a missing or revoked secret fails with its name instead of inside the CodeQL action. Both
# CodeQL workflows (codeql.yml, codeql-swift.yml) run it from the repository's root.
# - A run on main may only read the rules at main: another ref tries a rules change, and its
#   results would become main's.
# - A fork's pull request has no secrets and scans with the plain security-extended suite, so
#   there is nothing to read.
# - Otherwise the secret must be set and must read the rules file at the ref asked for.
#
# Usage: CONFIG_READ_TOKEN=<token> SHARED_RULES_REF=<ref> FROM_FORK=<true|false> \
#        GITHUB_REF=<ref of the run> scripts/check-shared-codeql-rules.sh

set -euo pipefail

secret_name="ENGINEERING_STANDARDS_CODEQL_CONFIG_READ_TOKEN"
rules_repository="joeoct-oss/engineering-standards"
rules_file="quality/codeql-config.yml"
rules_ref="${SHARED_RULES_REF:-main}"

if [[ "${GITHUB_REF:-}" == "refs/heads/main" && "$rules_ref" != "main" ]]; then
    echo "::error::shared-rules-ref other than main can't run on main, since the results would become main's. Run it on a scratch branch."
    exit 1
fi

if [[ "${FROM_FORK:-false}" == "true" ]]; then
    echo "A fork's pull request has no secrets, so it scans with security-extended, which holds every shared query."
    exit 0
fi

if [[ -z "${CONFIG_READ_TOKEN:-}" ]]; then
    echo "::error::$secret_name is missing (Actions secrets, or Dependabot secrets on a Dependabot pull request)."
    exit 1
fi

if ! GH_TOKEN="$CONFIG_READ_TOKEN" gh api --silent --method GET \
    "repos/$rules_repository/contents/$rules_file" -f ref="$rules_ref"; then
    echo "::error::$secret_name can't read $rules_file at $rules_ref in $rules_repository: the token was revoked or lost its access, or the ref doesn't exist."
    exit 1
fi
echo "$secret_name reads $rules_file at $rules_ref in $rules_repository."
