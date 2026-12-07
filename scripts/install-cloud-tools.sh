#!/usr/bin/env bash
#
#  install-cloud-tools.sh
#  engineering-standards
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# This is a shared file. Its home is engineering-standards' swift/ folder, and each
# repository holds an unchanged copy at scripts/install-cloud-tools.sh, so change it only in
# engineering-standards.
#
# Installs mise and every pinned tool in a cloud session's container, Swift included. The cloud
# environment's setup script runs it once, as root, when a container is built, after the
# repositories are cloned side by side; nothing else should.
# - mise itself is the release .mise.toml's [env] names as PIN_MISE_VERSION, downloaded over HTTPS
#   only and checked against PIN_MISE_LINUX_X64_SHA256 before it runs.
# - Each checkout beside this one that has a .mise.toml, this repository's included, gets
#   `mise install --locked`, which installs each tool only from the URL and sha256 its mise.lock
#   holds and checks the GitHub release attestations where a tool publishes them.
# - This repository's versions become mise's global defaults, so a tool also runs outside a
#   checkout and in a checkout that doesn't list it, such as Swift in engineering-standards. The
#   lock is enforced for the checkouts' own configs only (locked_scopes), since the global config
#   has none. Where the setup script runs the copies of several repositories, the last one's
#   defaults stand; every repository pins the same versions, which the shared settings drift
#   check compares.
# - The base image puts its own copies first on PATH, such as an older Ruff in ~/.local/bin, so the
#   shims are linked over them there, and /etc/profile.d puts the shims first for login shells.
#
# Usage: scripts/install-cloud-tools.sh

set -euo pipefail

cd "$(dirname "$0")/.." || exit 1

# Prints the value of `key = "value"` in .mise.toml, and stops when the key is missing.
pinned() {
    local value
    value="$(sed -n "s/^$1 *= *\"\(.*\)\"/\1/p" .mise.toml | head -n 1)"
    if [[ -z "$value" ]]; then
        echo "error: .mise.toml pins no $1." >&2
        exit 1
    fi
    printf '%s\n' "$value"
}

if [[ "$(uname -s)-$(uname -m)" != "Linux-x86_64" ]]; then
    echo "error: .mise.toml pins mise for Linux x86_64 only, not $(uname -s)-$(uname -m)." >&2
    exit 1
fi

mise_version="$(pinned PIN_MISE_VERSION)"
mise_checksum="$(pinned PIN_MISE_LINUX_X64_SHA256)"
download="$(mktemp)"
trap 'rm -f "$download"' EXIT
echo "==> Downloading mise $mise_version"
curl --fail --silent --show-error --location --proto '=https' --output "$download" \
    "https://github.com/jdx/mise/releases/download/v$mise_version/mise-v$mise_version-linux-x64"
if ! echo "$mise_checksum  $download" | sha256sum --check --quiet -; then
    echo "error: the mise download doesn't match the sha256 in .mise.toml." >&2
    exit 1
fi
install -m 755 "$download" /usr/local/bin/mise

shims="$HOME/.local/share/mise/shims"
for checkout in ../*/; do
    if [[ -f "$checkout.mise.toml" ]]; then
        echo "==> mise install in ${checkout%/}"
        (cd "$checkout" && mise trust --yes .mise.toml && mise install --locked)
    fi
done

# Every tool this repository pins, as tool@version words.
read -r -a defaults < <(mise ls --current --json | python3 -I -c '
import json
import sys

versions = json.load(sys.stdin)
print(" ".join(name + "@" + entries[0]["requested_version"] for name, entries in versions.items()))
')
if [[ ${#defaults[@]} -eq 0 ]]; then
    echo "error: mise lists no tool in .mise.toml." >&2
    exit 1
fi
mkdir -p "$HOME/.config/mise"
printf '[settings]\nlocked_scopes = ["project"]\n' > "$HOME/.config/mise/config.toml"
mise use --global "${defaults[@]}"

mkdir -p "$HOME/.local/bin"
for shim in "$shims"/*; do
    ln -sf "$shim" "$HOME/.local/bin/${shim##*/}"
done
echo "export PATH=\"$shims:\$PATH\"" > /etc/profile.d/mise.sh
echo "==> mise $mise_version, tools: ${defaults[*]}"
