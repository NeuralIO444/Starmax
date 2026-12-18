# Shared bats setup: a throwaway HOME, stubbed macOS tools, fixture builders.
REPO="$(cd "$BATS_TEST_DIRNAME/.." && pwd)"
SCRIPTS="$REPO/scripts"

setup() {
  T="$(mktemp -d)"
  export HOME="$T/home" USER="${USER:-tester}"
  mkdir -p "$HOME/Desktop"
  export STARMAX_CONFIG="$HOME/no-config"
  unset STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT STARMAX_KEEP STARMAX_JUNK \
    STARMAX_KEEP_PATTERNS STARMAX_QXD_THRESHOLD STARMAX_FONT_THRESHOLD STARMAX_IMAGE_THRESHOLD \
    STARMAX_DEVICE STARMAX_NOTIFY XDG_CONFIG_HOME
  export STUB_LOG="$T/stub.log"
  local extra=""
  [[ "$(uname)" != Darwin ]] && extra="$REPO/tests/stubs-linux:"
  export PATH="$REPO/tests/stubs:$extra$PATH"
  export STARMAX_DEV_PREFIX="$T/dev"
  mkdir -p "$STARMAX_DEV_PREFIX"
  export STUB_DISKUTIL_LIST="$REPO/tests/fixtures/diskutil-list.txt"
}

teardown() { rm -rf "$T"; }

# make_tree DIR : a small classic-Mac-looking volume
make_tree() {
  mkdir -p "$1/Fonts" "$1/System Folder" "$1/Projects"
  echo "readme" > "$1/Read Me"
  echo "font" > "$1/Fonts/Helvetica"
  echo "sys" > "$1/System Folder/Finder"
  echo "doc" > "$1/Projects/Layout.qxd"
}

make_disc() { python3 "$REPO/tests/fixtures/make_disc.py" "$@"; }

# disc_with_two_volumes OUT : APM disc holding "Starmax 1" and "Starmax 1 B"
disc_with_two_volumes() {
  make_tree "$T/src/Starmax 1"
  make_tree "$T/src/Starmax 1 B"; echo "only on B" > "$T/src/Starmax 1 B/B only"
  make_disc apm "$1" "$T/src/Starmax 1" "$T/src/Starmax 1 B"
}

# A TrueType font to wrap in test suitcases (any will do).
find_ttf() {
  local f
  for f in /usr/share/fonts/truetype/dejavu/DejaVuSans.ttf /System/Library/Fonts/Supplemental/Arial.ttf \
           /Library/Fonts/Arial.ttf; do
    [[ -f "$f" ]] && { echo "$f"; return; }
  done
  find /usr/share/fonts /System/Library/Fonts -name '*.ttf' 2>/dev/null | head -1
}

on_mac() { [[ "$(uname)" == Darwin ]]; }

# An extract folder as rip produces it
make_extract() { make_tree "$1"; mkdir -p "$1/Applications"; echo app > "$1/Applications/SimpleText"; }

# set_type FILE TYPE CREATOR [FLAGS_HEX] : Finder type/creator (and flags) like a classic Mac file
set_type() {
  python3 - "$@" <<'PY'
import os, sys, subprocess
path, typ, creator = sys.argv[1], sys.argv[2], sys.argv[3]
flags = int(sys.argv[4], 16) if len(sys.argv) > 4 else 0
fi = typ.encode("mac_roman").ljust(4)[:4] + creator.encode("mac_roman").ljust(4)[:4] + flags.to_bytes(2, "big") + bytes(22)
if sys.platform == "darwin":
    subprocess.run(["xattr", "-wx", "com.apple.FinderInfo", fi.hex(), path], check=True)
else:
    os.setxattr(path, b"user.com.apple.FinderInfo", fi)
PY
}
get_type() { python3 -c "import sys; sys.path.insert(0, '$REPO/scripts/lib'); import macmeta; fi = macmeta.finder_info(sys.argv[1]); print(fi[:4].decode() if fi else '', int.from_bytes(fi[8:10], 'big') if fi else 0)" "$1"; }
