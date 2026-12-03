#!/usr/bin/env bash
#
#  lint-tools.sh
#  Understudy
#
#  Created by Yousef Mohamed <youseef.elserwey@gmail.com>.
#  Copyright © 2026 Yousef Mohamed. MIT License.
#
# Shared by scripts/lint.sh and scripts/format.sh, which source it. The SwiftLint, shfmt and
# swift-format versions and the sha256s of the release files live in .mise.toml, their one home,
# which scripts/bootstrap.sh installs from. find_swiftlint uses the pinned version from mise where
# it is installed (the Mac), and otherwise installs it into .tools/ (git-ignored) from the GitHub
# release, with the sha256 checked. check_swift_format stops when the toolchain's
# `swift format` isn't the pinned major and minor, because two versions can format the same file
# two ways. Waypoint pins the same versions in its .mise.toml; an upgrade updates both.
# - SwiftLint comes from $SWIFTLINT; on a Mac, from mise, so the copy scripts/bootstrap.sh
#   installs is the one that runs; on Linux, from .tools/bin/swiftlint, installed and checked
#   against its sha256 when missing. mise is never asked on Linux.
# - shfmt, which owns the shell layout, comes from $SHFMT, else the pinned release binary in
#   .tools/, installed and checked against its sha256 before every run (Linux amd64 and arm64,
#   macOS arm64), so the default path always runs a checked binary. It gets no layout or simplify
#   flag, only --diff or --write: it reads its settings from .editorconfig only then, and a flag
#   such as -i or -s makes it ignore that file.
# - The linted paths are LINT_PATHS; shfmt checks SHELL_PATHS.

set -euo pipefail

# Prints the value of `key = "value"` in .mise.toml, and stops when the key is missing. sed only,
# since scripts/lint.sh runs in the Swift image, which has no Python.
pinned() {
    local value
    value="$(sed -n "s/^$1 *= *\"\(.*\)\"/\1/p" .mise.toml | head -n 1)"
    if [[ -z "$value" ]]; then
        echo "error: .mise.toml pins no $1." >&2
        exit 1
    fi
    printf '%s\n' "$value"
}

# shellcheck disable=SC2034 # Read by scripts/lint.sh and scripts/format.sh, which source this file.
LINT_PATHS=(Sources Tests Tools Benchmarks ApplePlatforms Swift5Mode Package.swift)
SWIFT_FORMAT_VERSION="$(pinned UNDERSTUDY_SWIFT_FORMAT)"
# shellcheck disable=SC2034 # Read by scripts/lint.sh and scripts/format.sh, which source this file.
SHELL_PATHS=(scripts)
SWIFTLINT_VERSION="$(pinned swiftlint)"
SHFMT_VERSION="$(pinned shfmt)"

# Installs SWIFTLINT_VERSION into .tools/swiftlint-<version> and links .tools/bin/swiftlint. Linux
# only: a Mac gets it from mise, and the macOS runners don't run SwiftLint.
install_swiftlint() {
    local arch checksum install_dir unpack_dir zip_path
    case "$(uname -m)" in
        x86_64)
            arch="amd64"
            checksum="$(pinned UNDERSTUDY_SWIFTLINT_LINUX_AMD64_SHA256)"
            ;;
        aarch64 | arm64)
            arch="arm64"
            checksum="$(pinned UNDERSTUDY_SWIFTLINT_LINUX_ARM64_SHA256)"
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
            echo "error: the SwiftLint download doesn't match the sha256 in .mise.toml." >&2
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

# Prints the path of the pinned version of a mise tool, or nothing when mise or the tool is
# missing.
from_mise() {
    if command -v mise > /dev/null 2>&1; then
        mise which "$1" 2> /dev/null || true
    fi
}

find_swiftlint() {
    if [[ -z "${SWIFTLINT:-}" ]]; then
        if [[ "$(uname -s)" == "Darwin" ]]; then
            SWIFTLINT="$(from_mise swiftlint)"
        elif [[ -x .tools/bin/swiftlint ]]; then
            SWIFTLINT=.tools/bin/swiftlint
        fi
    fi
    if [[ -z "${SWIFTLINT:-}" ]]; then
        if [[ "$(uname -s)" != "Linux" ]]; then
            echo "error: no SwiftLint $SWIFTLINT_VERSION. Run scripts/bootstrap.sh, or set SWIFTLINT." >&2
            exit 1
        fi
        install_swiftlint
        SWIFTLINT=.tools/bin/swiftlint
    fi
    local found
    found="$("$SWIFTLINT" version)"
    if [[ "$found" != "$SWIFTLINT_VERSION" ]]; then
        echo "error: SwiftLint $found found, .mise.toml pins $SWIFTLINT_VERSION." >&2
        exit 1
    fi
}

check_swift_format() {
    local found
    found="$(swift format --version)"
    if [[ "$found" != "$SWIFT_FORMAT_VERSION" && "$found" != "$SWIFT_FORMAT_VERSION".* ]]; then
        echo "error: swift format $found found, .mise.toml pins $SWIFT_FORMAT_VERSION." >&2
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
            checksum="$(pinned UNDERSTUDY_SHFMT_LINUX_AMD64_SHA256)"
            ;;
        Linux-aarch64 | Linux-arm64)
            platform="linux_arm64"
            checksum="$(pinned UNDERSTUDY_SHFMT_LINUX_ARM64_SHA256)"
            ;;
        Darwin-arm64)
            platform="darwin_arm64"
            checksum="$(pinned UNDERSTUDY_SHFMT_DARWIN_ARM64_SHA256)"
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
            echo "error: the shfmt download doesn't match the sha256 in .mise.toml." >&2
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
        echo "error: shfmt $found found, .mise.toml pins v$SHFMT_VERSION." >&2
        exit 1
    fi
}
