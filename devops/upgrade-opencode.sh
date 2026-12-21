#!/bin/sh
# Upgrade opencode: download the release tarballs for the given version
# (or the latest release with --latest), compute their sha256 checksums,
# update the pinned values in devops/build-image.sh, and rebuild the image.
set -eu

usage() {
	echo "Usage: $0 VERSION | --latest" >&2
	echo "Example: $0 1.18.14" >&2
	echo "         $0 --latest" >&2
	exit 1
}

[ $# -eq 1 ] || usage

if [ "$1" = "--latest" ]; then
	echo "Resolving latest release ..."
	VERSION=$(curl -fsSLI -o /dev/null -w '%{url_effective}' \
		"https://github.com/anomalyco/opencode/releases/latest" | sed 's|.*/tag/v||')
	[ -n "$VERSION" ] || { echo "Could not resolve latest version" >&2; exit 1; }
else
	VERSION="$1"
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BUILD_SCRIPT="$SCRIPT_DIR/build-image.sh"

XASSET="opencode-linux-x64-musl.tar.gz"
AASSET="opencode-linux-arm64-musl.tar.gz"
BASE="https://github.com/anomalyco/opencode/releases/download/v$VERSION"

echo "Upgrading opencode to version $VERSION"

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

echo "Downloading $XASSET"
curl -fsSL -o "$TMP/$XASSET" "$BASE/$XASSET"
XSHA=$(sha256sum "$TMP/$XASSET" | cut -d' ' -f1)
echo "  sha256: $XSHA"

echo "Downloading $AASSET"
curl -fsSL -o "$TMP/$AASSET" "$BASE/$AASSET"
ASHA=$(sha256sum "$TMP/$AASSET" | cut -d' ' -f1)
echo "  sha256: $ASHA"

echo "Updating $BUILD_SCRIPT"
sed -i \
	-e "s|^OPENCODE_VERSION=.*|OPENCODE_VERSION=\"$VERSION\"|" \
	-e "s|^OPENCODE_SHA256_X86_64=.*|OPENCODE_SHA256_X86_64=\"$XSHA\"|" \
	-e "s|^OPENCODE_SHA256_AARCH64=.*|OPENCODE_SHA256_AARCH64=\"$ASHA\"|" \
	"$BUILD_SCRIPT"

grep -E '^OPENCODE_(VERSION|SHA256_)' "$BUILD_SCRIPT"

echo "Rebuilding image ..."
REPO_NAME=$(git -C "$SCRIPT_DIR" remote get-url origin | sed -E 's|.*github.com[:/]||; s|\.git$||')
"$BUILD_SCRIPT" "$REPO_NAME"
