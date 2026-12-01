#!/usr/bin/env bash
#
#  lint-tools.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# Shared by scripts/lint.sh and scripts/format.sh, which source it. It is the one home for the
# SwiftLint and shfmt versions and the sha256s of their release files: find_swiftlint installs that version
# into .tools/ (git-ignored) when it is missing, from the GitHub release, with the sha256 checked.
# check_swift_format stops when the toolchain's `swift format` isn't SWIFT_FORMAT_VERSION's major
# and minor, because two versions can format the same file two ways. Waypoint pins the same
# versions in its .mise.toml; an upgrade updates both.
# - SwiftLint comes from $SWIFTLINT, then .tools/bin/swiftlint, then an install.
# - shfmt, which owns the shell layout, comes from $SHFMT, else .tools/bin/shfmt, linked to an
#   install of SHFMT_VERSION's release binary with its sha256 checked (Linux amd64 and arm64,
#   macOS arm64). It gets no layout or simplify flag, only --diff or --write: it reads its
#   settings from .editorconfig only then, and a flag such as -i or -s makes it ignore that file.
# - The linted paths are LINT_PATHS; shfmt checks SHELL_PATHS.

set -euo pipefail

# shellcheck disable=SC2034 # Read by scripts/lint.sh and scripts/format.sh, which source this file.
LINT_PATHS=(Sources Tests Tools Benchmarks ApplePlatforms Swift5Mode Package.swift)
SWIFTLINT_VERSION="0.65.1"
SWIFTLINT_LINUX_AMD64_SHA256="caeed6f4a679c35539ffaf124f6c4ab4a8416917f7d8796279dc52b74026059d"
SWIFTLINT_LINUX_ARM64_SHA256="9ffa52f478e6d8eb485d37d14715ffac90abc81c58f3370d598bf75be05605f8"
SWIFT_FORMAT_VERSION="6.4"
# shellcheck disable=SC2034 # Read by scripts/lint.sh and scripts/format.sh, which source this file.
SHELL_PATHS=(scripts)
SHFMT_VERSION="3.12.0"
SHFMT_LINUX_AMD64_SHA256="d9fbb2a9c33d13f47e7618cf362a914d029d02a6df124064fff04fd688a745ea"
SHFMT_LINUX_ARM64_SHA256="5f3fe3fa6a9f766e6a182ba79a94bef8afedafc57db0b1ad32b0f67fae971ba4"
SHFMT_DARWIN_ARM64_SHA256="d903802e0ce3ecbc82b98512f55ba370b0d37a93f3f78de394f5b657052b33dd"

# Installs SWIFTLINT_VERSION into .tools/swiftlint-<version> and links .tools/bin/swiftlint. Linux
# only: the macOS runners and a Mac use their own SwiftLint through $SWIFTLINT.
install_swiftlint() {
    local arch checksum install_dir unpack_dir zip_path
    case "$(uname -m)" in
        x86_64)
            arch="amd64"
            checksum="$SWIFTLINT_LINUX_AMD64_SHA256"
            ;;
        aarch64 | arm64)
            arch="arm64"
            checksum="$SWIFTLINT_LINUX_ARM64_SHA256"
            ;;
        *)
            echo "error: no SwiftLint Linux release for $(uname -m)." >&2
            exit 1
            ;;
    esac
    install_dir=".tools/swiftlint-$SWIFTLINT_VERSION"
    if [[ ! -x "$install_dir/swiftlint" ]]; then
        echo "==> Downloading SwiftLint $SWIFTLINT_VERSION ($arch)"
        zip_path="$(mktemp)"
        curl --fail --silent --show-error --location --proto '=https' --output "$zip_path" \
            "https://github.com/realm/SwiftLint/releases/download/$SWIFTLINT_VERSION/swiftlint_linux_$arch.zip"
        if ! echo "$checksum  $zip_path" | sha256sum --check --quiet -; then
            rm -f "$zip_path"
            echo "error: the SwiftLint download doesn't match the sha256 in scripts/lint-tools.sh." >&2
            exit 1
        fi
        # Unzipped beside the final folder and moved in whole, so a cut-off install leaves nothing
        # at the path the next run trusts.
        mkdir -p .tools
        unpack_dir="$(mktemp -d .tools/swiftlint-unpack.XXXXXX)"
        unzip -q -o "$zip_path" -d "$unpack_dir"
        rm -f "$zip_path"
        rm -rf "${install_dir:?}"
        mv "$unpack_dir" "$install_dir"
    fi
    mkdir -p .tools/bin
    ln -sf "../swiftlint-$SWIFTLINT_VERSION/swiftlint" .tools/bin/swiftlint
}

find_swiftlint() {
    if [[ -z "${SWIFTLINT:-}" ]]; then
        if [[ ! -x .tools/bin/swiftlint ]]; then
            if [[ "$(uname -s)" != "Linux" ]]; then
                echo "error: set SWIFTLINT to a SwiftLint $SWIFTLINT_VERSION binary." >&2
                exit 1
            fi
            install_swiftlint
        fi
        SWIFTLINT=.tools/bin/swiftlint
    fi
    local found
    found="$("$SWIFTLINT" version)"
    if [[ "$found" != "$SWIFTLINT_VERSION" ]]; then
        echo "error: SwiftLint $found found, scripts/lint-tools.sh pins $SWIFTLINT_VERSION." >&2
        exit 1
    fi
}

check_swift_format() {
    local found
    found="$(swift format --version)"
    if [[ "$found" != "$SWIFT_FORMAT_VERSION" && "$found" != "$SWIFT_FORMAT_VERSION".* ]]; then
        echo "error: swift format $found found, scripts/lint-tools.sh expects $SWIFT_FORMAT_VERSION." >&2
        exit 1
    fi
}

# Whether the file at $2 has the sha256 $1, with sha256sum on Linux and shasum on a Mac.
has_sha256() {
    local expected="$1" path="$2" found
    if command -v sha256sum > /dev/null; then
        found="$(sha256sum "$path")"
    else
        found="$(shasum -a 256 "$path")"
    fi
    [[ "${found%% *}" == "$expected" ]]
}

# Installs SHFMT_VERSION into .tools/shfmt-<version> and links .tools/bin/shfmt.
install_shfmt() {
    local platform checksum install_dir download_path
    case "$(uname -s)-$(uname -m)" in
        Linux-x86_64)
            platform="linux_amd64"
            checksum="$SHFMT_LINUX_AMD64_SHA256"
            ;;
        Linux-aarch64 | Linux-arm64)
            platform="linux_arm64"
            checksum="$SHFMT_LINUX_ARM64_SHA256"
            ;;
        Darwin-arm64)
            platform="darwin_arm64"
            checksum="$SHFMT_DARWIN_ARM64_SHA256"
            ;;
        *)
            echo "error: no pinned shfmt release for $(uname -s) $(uname -m); set SHFMT to a shfmt $SHFMT_VERSION binary." >&2
            exit 1
            ;;
    esac
    install_dir=".tools/shfmt-$SHFMT_VERSION"
    # An installed binary is trusted only while it still has the pinned sha256, so a file
    # changed in .tools/ since is downloaded again rather than run.
    if [[ ! -x "$install_dir/shfmt" ]] || ! has_sha256 "$checksum" "$install_dir/shfmt"; then
        echo "==> Downloading shfmt $SHFMT_VERSION ($platform)"
        mkdir -p "$install_dir"
        # Downloaded beside the final path and renamed onto it once checked, so a cut-off or
        # wrong download, or a run beside this one, never sees a partial file at that path.
        download_path="$(mktemp "$install_dir/download.XXXXXX")"
        curl --fail --silent --show-error --location --proto '=https' --output "$download_path" \
            "https://github.com/mvdan/sh/releases/download/v$SHFMT_VERSION/shfmt_v${SHFMT_VERSION}_$platform"
        if ! has_sha256 "$checksum" "$download_path"; then
            rm -f "$download_path"
            echo "error: the shfmt download doesn't match the sha256 in scripts/lint-tools.sh." >&2
            exit 1
        fi
        chmod +x "$download_path"
        mv -f "$download_path" "$install_dir/shfmt"
    fi
    mkdir -p .tools/bin
    ln -sf "../shfmt-$SHFMT_VERSION/shfmt" .tools/bin/shfmt
}

find_shfmt() {
    if [[ -z "${SHFMT:-}" ]]; then
        # Installs only when SHFMT_VERSION's binary is missing or changed, and points
        # .tools/bin/shfmt at it for editors and hand runs. The scripts run the versioned path,
        # so a run beside this one that relinks .tools/bin/shfmt never changes which binary this
        # run uses. A $SHFMT set by hand is the caller's own choice of binary, checked only by
        # its version below.
        install_shfmt
        SHFMT=".tools/shfmt-$SHFMT_VERSION/shfmt"
    fi
    local found
    found="$("$SHFMT" --version)"
    if [[ "$found" != "v$SHFMT_VERSION" ]]; then
        echo "error: shfmt $found found, scripts/lint-tools.sh pins v$SHFMT_VERSION." >&2
        exit 1
    fi
}
