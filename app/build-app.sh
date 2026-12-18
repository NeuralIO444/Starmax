#!/bin/bash
# build-app.sh — make Starmax.app with Platypus
#
# Usage: app/build-app.sh [output-folder]      (default: dist/)
#
# Needs Platypus's command line tool: install Platypus from https://sveinbjorn.org/platypus,
# then Platypus → Settings → install the command line tool. Re-run this after pulling updates;
# the app carries its own copy of the Starmax code.

set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
OUT="${1:-$ROOT/dist}"

command -v platypus >/dev/null 2>&1 || {
  echo "Platypus's command line tool isn't installed yet."
  echo "Install Platypus from https://sveinbjorn.org/platypus, then open it and choose"
  echo "Settings → install the command line tool. Then run this again."
  exit 1
}

VERSION="$(git -C "$ROOT" describe --tags --always --dirty 2>/dev/null || date +%Y%m%d)"
STAGE="$(mktemp -d)"
trap 'rm -rf "$STAGE"' EXIT

# The Starmax code, packed as one file (no caches)
tar -C "$ROOT" --exclude '__pycache__' --exclude '*.pyc' -cf "$STAGE/starmax-payload.tar" bin scripts app/askpass.sh
echo "$VERSION" > "$STAGE/starmax-version"

# App icon from app/icon-1024.png
ICON_ARGS=()
if command -v iconutil >/dev/null 2>&1; then
  SET="$STAGE/Starmax.iconset"; mkdir -p "$SET"
  for s in 16 32 128 256 512; do
    sips -z $s $s "$ROOT/app/icon-1024.png" --out "$SET/icon_${s}x${s}.png" >/dev/null
    sips -z $((s*2)) $((s*2)) "$ROOT/app/icon-1024.png" --out "$SET/icon_${s}x${s}@2x.png" >/dev/null
  done
  iconutil -c icns "$SET" -o "$STAGE/Starmax.icns" && ICON_ARGS=(-i "$STAGE/Starmax.icns")
fi

mkdir -p "$OUT"
platypus \
  -a "Starmax" \
  -o "Progress Bar" \
  -p /bin/bash \
  -I org.neuralio444.starmax \
  -V "$VERSION" \
  -u "NeuralIO444" \
  -D -T "public.folder" \
  -f "$STAGE/starmax-payload.tar" \
  -f "$STAGE/starmax-version" \
  ${ICON_ARGS[@]+"${ICON_ARGS[@]}"} \
  -y \
  "$ROOT/app/Starmax.sh" "$OUT/Starmax.app"

echo "Built $OUT/Starmax.app ($VERSION)"
echo "Open it with a disc inserted, or drop extracted folders on it."
