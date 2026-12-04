#!/usr/bin/env bash
#
#  install-tuist.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' swift/ folder, and each Swift
# repository holds an unchanged copy at scripts/install-tuist.sh, so change it only in
# engineering-standards.
#
# Installs the Tuist that .mise.toml pins, on a Mac without mise, such as GitHub's macOS runners:
# it downloads the release's tuist.zip over HTTPS only, checks it against PIN_TUIST_MACOS_SHA256
# in .mise.toml, and unpacks it into the folder given. A version bump that forgets the checksum
# fails here instead of running an unchecked binary. In a GitHub workflow it also puts the folder
# on the PATH of the later steps.
# The version is the `tuist` line under [tools], where mise installs Tuist on a Mac, or else
# PIN_TUIST_VERSION under [env], where only CI installs it. Update the checksum with the version,
# from the release's SHASUMS256.txt.
#
# Usage: scripts/install-tuist.sh <folder>

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1

if [[ $# -ne 1 ]]; then
    echo "usage: scripts/install-tuist.sh <folder>" >&2
    exit 2
fi
folder="$1"

# `tuist = "X"` or `tuist = { version = "X", ... }`, else `PIN_TUIST_VERSION = "X"`.
version="$(sed -n -E 's/^tuist *= *(\{ *version *= *)?"([^"]+)".*/\2/p' .mise.toml | head -n 1)"
if [[ -z "$version" ]]; then
    version="$(sed -n -E 's/^PIN_TUIST_VERSION *= *"([^"]+)".*/\1/p' .mise.toml | head -n 1)"
fi
sha256="$(sed -n -E 's/^PIN_TUIST_MACOS_SHA256 *= *"([0-9a-f]+)".*/\1/p' .mise.toml | head -n 1)"
if [[ -z "$version" || ${#sha256} -ne 64 ]]; then
    echo "error: .mise.toml must pin tuist (or PIN_TUIST_VERSION) and PIN_TUIST_MACOS_SHA256." >&2
    exit 1
fi

mkdir -p "$folder"
archive="$folder/tuist.zip"
curl -fsSL --proto '=https' --tlsv1.2 --retry 3 -o "$archive" \
    "https://github.com/tuist/tuist/releases/download/$version/tuist.zip"
echo "$sha256  $archive" | shasum -a 256 --check --strict
unzip -q -o "$archive" -d "$folder"
rm -f "$archive"
"$folder/tuist" version
if [[ -n "${GITHUB_PATH:-}" ]]; then
    (cd "$folder" && pwd) >> "$GITHUB_PATH"
fi
