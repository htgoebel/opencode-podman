#!/bin/bash
# Upgrade opencode: fetch the release tarballs' sha256 checksums from the
# GitHub API (falling back to downloading them), update the pinned values
# in devops/build-image.sh, and rebuild the image.
set -euo pipefail

usage() {
	cat <<-EOT
		Usage: $(basename "$0") VERSION | --latest

		Upgrade opencode: fetch release sha256 checksums from the GitHub
		API, update the pinned values in devops/build-image.sh, and rebuild.

		Arguments:
		  VERSION     Version to upgrade to, e.g. 1.18.14

		Options:
		  --latest    Upgrade to the latest release
		  -h, --help  Display this help message and exit
	EOT
}

case "${1:-}" in
--help | -h)
	usage
	exit 0
	;;
--)
	shift
	break;;
esac

if [ $# -ne 1 ]; then
	usage >&2
	exit 1
fi

if ! command -v jq >/dev/null 2>&1; then
	echo "Error: jq not found. Install jq first." >&2
	exit 1
fi

OPENCODE_REPO="anomalyco/opencode"
if [ "$1" = "--latest" ]; then
	API="https://api.github.com/repos/$OPENCODE_REPO/releases/latest"
else
	VERSION="$1"
	API="https://api.github.com/repos/$OPENCODE_REPO/releases/tags/v$VERSION"
fi

echo "Fetching release metadata ..."
if ! JSON=$(curl -fsSL "$API"); then
	echo "Error: failed to fetch release metadata from $API" >&2
	exit 1
fi

if [ "$1" = "--latest" ]; then
	VERSION=$(printf '%s' "$JSON" | jq -r '.tag_name | sub("^v";"")')
	echo "Latest version: $VERSION"
fi
[ -n "$VERSION" ] || { echo "Could not determine version" >&2; exit 1; }

XASSET="opencode-linux-x64-musl.tar.gz"
AASSET="opencode-linux-arm64-musl.tar.gz"

get_digest() {
	printf '%s' "$JSON" | jq -r --arg name "$1" \
		'.assets[] | select(.name == $name) | .digest // empty | sub("^sha256:";"")'
}

XSHA=$(get_digest "$XASSET")
ASHA=$(get_digest "$AASSET")

if [ -n "$XSHA" ] && [ -n "$ASHA" ]; then
	echo "Using sha256 digests from GitHub API (no download needed):"
	echo "  $XASSET sha256: $XSHA"
	echo "  $AASSET sha256: $ASHA"
else
	echo "No digests via API; downloading tarballs to compute sha256"
	TMP=$(mktemp -d)
	trap 'rm -rf "$TMP"' EXIT
	BASE="https://github.com/$OPENCODE_REPO/releases/download/v$VERSION"
	echo "Downloading $XASSET"
	curl -fsSL -o "$TMP/$XASSET" "$BASE/$XASSET"
	XSHA=$(sha256sum "$TMP/$XASSET" | cut -d' ' -f1)
	echo "  sha256: $XSHA"
	echo "Downloading $AASSET"
	curl -fsSL -o "$TMP/$AASSET" "$BASE/$AASSET"
	ASHA=$(sha256sum "$TMP/$AASSET" | cut -d' ' -f1)
	echo "  sha256: $ASHA"
fi

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
BUILD_SCRIPT="$SCRIPT_DIR/build-image.sh"

echo "Upgrading opencode to version $VERSION"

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
