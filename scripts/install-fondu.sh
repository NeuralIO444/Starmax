#!/bin/bash
# install-fondu.sh — build fondu (Mac font suitcase converter) from source
#
# Homebrew has no fondu, and the MacPorts port fails on recent macOS: its Makefile
# links CoreServices by file path, which no longer exists on disk. fondu itself
# doesn't need CoreServices (only its sibling tools do), so this builds fondu alone.
#
# Usage: scripts/install-fondu.sh [PREFIX]     installs PREFIX/bin/fondu (default /usr/local)

set -euo pipefail

PREFIX="${1:-/usr/local}"
URL="http://deb.debian.org/debian/pool/main/f/fondu/fondu_0.0.20060102.orig.tar.gz"
SHA256="22bb535d670ebc1766b602d804bebe7e84f907c219734e6a955fcbd414ce5794"

if command -v fondu >/dev/null 2>&1; then echo "fondu already installed: $(command -v fondu)"; exit 0; fi
command -v cc >/dev/null 2>&1 || { echo "Need a C compiler (xcode-select --install)."; exit 1; }

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
curl -fsSL -o "$WORK/fondu.tgz" "$URL"
echo "$SHA256  $WORK/fondu.tgz" | shasum -a 256 -c - >/dev/null || { echo "Checksum mismatch for $URL"; exit 1; }
tar -xzf "$WORK/fondu.tgz" -C "$WORK"
cd "$WORK"/fondu-*
./configure >/dev/null
make fondu DARWIN_CORE= CFLAGS="-O2 -w" >/dev/null
mkdir -p "$PREFIX/bin" 2>/dev/null || true
if [[ -w "$PREFIX/bin" ]]; then cp fondu "$PREFIX/bin/"; else sudo cp fondu "$PREFIX/bin/"; fi
echo "Installed $PREFIX/bin/fondu"
