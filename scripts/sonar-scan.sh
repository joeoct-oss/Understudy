#!/usr/bin/env bash
#
#  sonar-scan.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' sonar/ folder, and each repository
# that SonarQube Cloud analyzes holds an unchanged copy at scripts/sonar-scan.sh, so change it
# only in engineering-standards.
#
# Runs SonarQube Cloud's analysis and waits for its quality gate: exits non-zero when the gate
# fails. The rules, the gate and the server-side settings (exclusions, the coverage and
# duplication exclusions, the Python version and the ignored issues) come from the organization's
# shared settings, applied to SonarQube Cloud from engineering-standards. What only the scanner
# can take is in the repository's own sonar-project.properties, which the scanner reads by
# itself: the organization, the project key, and the sources and tests kept apart.
# - The scanner comes from SonarSource's download site at a pinned version, and both the download
#   and the scanner jar in it are checked against their SHA-256.
# - The version Sonar records is the newest released version in CHANGELOG.md, the first
#   `## X.Y.Z - YYYY-MM-DD` heading, so the release commit itself starts a new version and new
#   code on main is everything after it. With no release yet, no version is passed and new code
#   on main is everything since the first analysis. A pull request is always compared with main.
# - Needs SONAR_TOKEN and Java 17 or later (on GitHub's Ubuntu runners). Pull requests from forks
#   get no secrets, so they stop here. Dependabot's pull requests get the Dependabot secrets
#   instead of the Actions secrets, so SONAR_TOKEN is in both.
#
# Usage: SONAR_TOKEN=... scripts/sonar-scan.sh

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1

scanner_version="8.5.0.16571"
scanner_sha256="900b76db8a0efb845ed45d7a44b522bda05c8059bcaa6864c9e969de3a8c05f9"
zip_sha256="4d0e8b2631974c90427a4085dd6ca8be7e3587de2055a69a96d020941e3a629e"
binaries="https://binaries.sonarsource.com/Distribution/sonar-scanner-cli"

if [[ ! -f sonar-project.properties ]]; then
    echo "::error::sonar-project.properties is missing; it names the project and its sources." >&2
    exit 1
fi
if [[ -z "${SONAR_TOKEN:-}" ]]; then
    echo "::error::SONAR_TOKEN is not set. A pull request from a fork gets no secrets, so a maintainer pushes its branch to this repository to run the checks." >&2
    exit 1
fi

# Whether the file at $2 has the sha256 $1, with sha256sum on Linux and shasum on a Mac.
has_sha256() {
    local expected="$1" path="$2" found
    [[ -f "$path" ]] || return 1
    if command -v sha256sum > /dev/null; then
        found="$(sha256sum "$path")"
    else
        found="$(shasum -a 256 "$path")"
    fi
    [[ "${found%% *}" == "$expected" ]]
}

work_dir="${RUNNER_TEMP:-$(mktemp -d)}"
# The jar is kept in ~/.cache/sonar-scanner (the checks workflow caches it on pull requests) and
# used when its checksum matches, so most runs download nothing.
cache_dir="${SONAR_SCANNER_CACHE:-$HOME/.cache/sonar-scanner}"
mkdir -p "$cache_dir"
jar="$cache_dir/sonar-scanner-cli-$scanner_version.jar"
if ! has_sha256 "$scanner_sha256" "$jar"; then
    # From SonarSource's own download site, since Maven Central answers 429 (too many requests) to
    # shared runners. The download waits longer each time it fails: 15, 30, 60 and 120 seconds.
    zip=$(mktemp "$work_dir/sonar-scanner-cli.XXXXXX")
    for delay in 15 30 60 120 0; do
        if curl --fail --silent --show-error --location --proto '=https' \
            "$binaries/sonar-scanner-cli-$scanner_version.zip" --output "$zip"; then
            break
        fi
        if [[ "$delay" -eq 0 ]]; then
            echo "::error::Couldn't download the SonarQube scanner from binaries.sonarsource.com." >&2
            exit 1
        fi
        echo "::warning::The scanner download failed. Retrying in $delay seconds." >&2
        sleep "$delay"
    done
    if ! has_sha256 "$zip_sha256" "$zip"; then
        echo "::error::The SonarQube scanner download doesn't match its sha256." >&2
        exit 1
    fi
    unzip -p "$zip" "sonar-scanner-$scanner_version/lib/sonar-scanner-cli-$scanner_version.jar" > "$jar"
    if ! has_sha256 "$scanner_sha256" "$jar"; then
        echo "::error::The SonarQube scanner jar doesn't match its sha256." >&2
        exit 1
    fi
fi

version="$(sed -n -E 's/^## ([0-9]+\.[0-9]+\.[0-9]+) - [0-9]{4}-[0-9]{2}-[0-9]{2}[[:space:]]*$/\1/p' \
    CHANGELOG.md 2> /dev/null | head -n 1)"
version_argument=()
if [[ -n "$version" ]]; then
    version_argument=(-Dsonar.projectVersion="$version")
fi

# The project's "automatic configuration" setting stays off in Sonar: when on, it replaces the
# paths in sonar-project.properties with its own. An empty list expands to nothing under set -u
# in the Mac's bash 3.2, as spelled.
java -jar "$jar" \
    ${version_argument[@]+"${version_argument[@]}"} \
    -Dsonar.qualitygate.wait=true \
    -Dsonar.qualitygate.timeout=300
