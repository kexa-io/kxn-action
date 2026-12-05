#!/bin/bash
# Install the kxn binary from the kexa-io/kxn GitHub releases and verify its
# SHA-256 against the release's checksums.txt.
set -euo pipefail

VERSION="${KXN_VERSION:-latest}"
REPO="kexa-io/kxn"

# GITHUB_TOKEN avoids the anonymous API rate limit.
AUTH=()
if [ -n "${GITHUB_TOKEN:-}" ]; then
  AUTH=(-H "Authorization: Bearer $GITHUB_TOKEN")
fi

case "$(uname -s)" in
  Linux)  TARGET_OS="unknown-linux-gnu" ;;
  Darwin) TARGET_OS="apple-darwin" ;;
  *)      echo "::error::Unsupported OS: $(uname -s) (use a Linux or macOS runner)"; exit 1 ;;
esac

case "$(uname -m)" in
  x86_64|amd64)  TARGET_ARCH="x86_64" ;;
  aarch64|arm64) TARGET_ARCH="aarch64" ;;
  *)             echo "::error::Unsupported architecture: $(uname -m)"; exit 1 ;;
esac

if [ "$VERSION" = "latest" ]; then
  VERSION=$(curl -fsSL "${AUTH[@]}" "https://api.github.com/repos/$REPO/releases/latest" | jq -r '.tag_name // empty')
  if [ -z "$VERSION" ]; then
    echo "::error::Could not resolve the latest kxn release"
    exit 1
  fi
fi
# Accept "0.67.0" as well as "v0.67.0".
case "$VERSION" in v*) ;; *) VERSION="v$VERSION" ;; esac

ASSET="kxn-${TARGET_ARCH}-${TARGET_OS}.tar.gz"
BASE="https://github.com/$REPO/releases/download/$VERSION"
WORK=$(mktemp -d)
trap 'rm -r "$WORK"' EXIT

echo "Installing kxn $VERSION ($ASSET)"
curl -fsSL "$BASE/$ASSET" -o "$WORK/$ASSET" || { echo "::error::Download failed: $BASE/$ASSET"; exit 1; }
curl -fsSL "$BASE/checksums.txt" -o "$WORK/checksums.txt" || { echo "::error::Download failed: $BASE/checksums.txt"; exit 1; }

EXPECTED=$(awk -v f="$ASSET" '$2 == f { print $1 }' "$WORK/checksums.txt")
if command -v sha256sum >/dev/null; then
  ACTUAL=$(sha256sum "$WORK/$ASSET" | awk '{ print $1 }')
else
  ACTUAL=$(shasum -a 256 "$WORK/$ASSET" | awk '{ print $1 }')
fi
if [ -z "$EXPECTED" ] || [ "$EXPECTED" != "$ACTUAL" ]; then
  echo "::error::Checksum mismatch for $ASSET (expected '${EXPECTED:-none}', got '$ACTUAL')"
  exit 1
fi

tar -xzf "$WORK/$ASSET" -C "$WORK"
BIN_DIR="${RUNNER_TOOL_CACHE:-$HOME/.local}/kxn/$VERSION/bin"
mkdir -p "$BIN_DIR"
install -m 0755 "$WORK/kxn" "$BIN_DIR/kxn"
echo "$BIN_DIR" >> "$GITHUB_PATH"
echo "$("$BIN_DIR/kxn" --version) installed"
