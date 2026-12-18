#!/usr/bin/env bats
load helpers

@test "auto-detect images the whole optical disc and extracts every volume" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$SCRIPTS/rip-old-mac-cd.sh" "Starmax 1"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Imaging whole disc: $STARMAX_DEV_PREFIX/rdisk4"* ]]
  cmp "$STARMAX_DEV_PREFIX/rdisk4" "$HOME/cd-archive/Starmax 1.iso"
  [ -f "$HOME/Desktop/Starmax 1/Starmax 1/Read Me" ]
  [ -f "$HOME/Desktop/Starmax 1/Starmax 1 B/B only" ]
  grep -qx disk4 "$STUB_LOG"                       # ejected
  ! compgen -G "$HOME/cd-archive/.work-*" >/dev/null   # carved copies cleaned up
}

@test "checksum file verifies and status reports a complete rip" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$SCRIPTS/rip-old-mac-cd.sh" "Disc"
  [ "$status" -eq 0 ]
  (cd "$HOME/cd-archive" && shasum -a 256 -c "Disc.iso.sha256")
  if command -v ddrescue >/dev/null; then grep -q '^complete' "$HOME/cd-archive/Disc.iso.status"; fi
}

@test "unnamed rip is auto-named from the first volume and the checksum names the final file" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$SCRIPTS/rip-old-mac-cd.sh"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Auto-named from volume: Starmax 1"* ]]
  grep -q '  Starmax 1.iso$' "$HOME/cd-archive/Starmax 1.iso.sha256"
  (cd "$HOME/cd-archive" && shasum -a 256 -c "Starmax 1.iso.sha256")
  if command -v ddrescue >/dev/null; then [ -f "$HOME/cd-archive/Starmax 1.ddrescue.map" ]; fi
}

@test "a forced slice is widened to the whole disc" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$SCRIPTS/rip-old-mac-cd.sh" --device /dev/disk4s1s2 "Forced"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Imaging whole disc: $STARMAX_DEV_PREFIX/rdisk4 (from /dev/disk4s1s2)"* ]]
}

@test "--slice-only images just the slice (bare volume, extracted straight into the folder)" {
  make_tree "$T/src/Solo"
  make_disc bare "$T/slice.img" "$T/src/Solo"
  run "$SCRIPTS/rip-old-mac-cd.sh" --slice-only --device "$T/slice.img" "Solo"
  [ "$status" -eq 0 ]
  [ -f "$HOME/Desktop/Solo/Read Me" ]
}

@test "item-by-item fallback runs when the full extract fails" {
  make_tree "$T/src/Flaky"
  make_disc bare "$T/flaky.img" "$T/src/Flaky"
  STUB_IMPLUSE_FAIL_FULL=1 run "$SCRIPTS/rip-old-mac-cd.sh" --device "$T/flaky.img" "Flaky"
  [ "$status" -eq 0 ]
  [[ "$output" == *"4/4 top-level items OK"* ]]
  [ -f "$HOME/Desktop/Flaky/Projects/Layout.qxd" ]
}

@test "refuses to overwrite an existing image" {
  make_tree "$T/src/Dup"; make_disc bare "$T/dup.img" "$T/src/Dup"
  run "$SCRIPTS/rip-old-mac-cd.sh" --device "$T/dup.img" "Dup"
  [ "$status" -eq 0 ]
  run "$SCRIPTS/rip-old-mac-cd.sh" --device "$T/dup.img" "Dup"
  [ "$status" -eq 1 ]
  [[ "$output" == *"already exists"* ]]
}

@test "auto-detect ignores hard drives and refuses two HFS discs at once" {
  sed 's/disk4/disk5/g' "$STUB_DISKUTIL_LIST" > "$T/two.txt"
  cat "$STUB_DISKUTIL_LIST" >> "$T/two.txt"
  STUB_DISKUTIL_LIST="$T/two.txt" run "$SCRIPTS/rip-old-mac-cd.sh" "X"
  [ "$status" -eq 1 ]
  [[ "$output" == *"more than one HFS disc"* ]]
  grep -v disk4 "$STUB_DISKUTIL_LIST" | sed 's/Apple_APFS/Apple_HFS /' > "$T/hd.txt"
  STUB_DISKUTIL_LIST="$T/hd.txt" run "$SCRIPTS/rip-old-mac-cd.sh" "X"
  [ "$status" -eq 1 ]
  [[ "$output" == *"No optical disc"* ]]
}

@test "--resume-with re-reads only the bad sectors from a second drive" {
  command -v ddrescue >/dev/null || skip "ddrescue not installed"
  disc_with_two_volumes "$T/good.img"
  size=$(wc -c < "$T/good.img" | tr -d ' ')
  mkdir -p "$HOME/cd-archive"
  # First drive: bytes 4096..12287 unreadable (zeros in the image, '-' in the map)
  python3 - "$T/good.img" "$HOME/cd-archive/Aged.iso" <<'PY'
import sys; d = bytearray(open(sys.argv[1], 'rb').read()); d[4096:12288] = bytes(8192)
open(sys.argv[2], 'wb').write(d)
PY
  printf '# Rescue Logfile\n0x00000000     +       1\n0x00000000  0x00001000  +\n0x00001000  0x00002000  -\n0x00003000  0x%08X  +\n' \
    $((size - 12288)) > "$HOME/cd-archive/Aged.ddrescue.map"
  run "$SCRIPTS/rip-old-mac-cd.sh" --resume-with "$T/good.img" "Aged"
  [ "$status" -eq 0 ]
  cmp "$T/good.img" "$HOME/cd-archive/Aged.iso"
  grep -q '^complete' "$HOME/cd-archive/Aged.iso.status"
  [ -f "$HOME/Desktop/Aged/Starmax 1 B/B only" ]
}

@test "an incomplete rip is flagged with the resume command" {
  command -v ddrescue >/dev/null || skip "ddrescue not installed"
  make_tree "$T/src/Bad"; make_disc bare "$T/bad.img" "$T/src/Bad"
  size=$(wc -c < "$T/bad.img" | tr -d ' ')
  mkdir -p "$HOME/cd-archive"; cp "$T/bad.img" "$HOME/cd-archive/Bad.iso"
  printf '0x00000000     +       1\n0x00000000  0x%08X  +\n0x%08X  0x00000800  -\n' $((size - 2048)) $((size - 2048)) \
    > "$HOME/cd-archive/Bad.ddrescue.map"
  # The second "drive" reports a shorter disc: ddrescue trims its map, so the tail is never read
  head -c $((size - 2048)) "$T/bad.img" > "$T/short.img"
  run "$SCRIPTS/rip-old-mac-cd.sh" --resume-with "$T/short.img" "Bad"
  [[ "$output" == *"Status: incomplete, 2,048 of 12,288 bytes unreadable"* || "$output" == *"Status: incomplete, 2048 of 12288 bytes unreadable"* ]]
  grep -qx 'incomplete 2048 12288' "$HOME/cd-archive/Bad.iso.status"
  [[ "$output" == *"--resume-with /dev/diskN \"Bad\""* ]]
}
