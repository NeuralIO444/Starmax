#!/usr/bin/env bats
# Features folded in from the engineering-pass / tui-wizard branches
load helpers

OUT() { echo "$HOME/Desktop/CD-Archive/$1"; }

@test "extensionless Quark document (type XDOC) makes its folder a keeper" {
  mkdir -p "$T/Disc/Club Flyers" "$T/Disc/Misc"
  echo q > "$T/Disc/Club Flyers/Friday Flyer"; set_type "$T/Disc/Club Flyers/Friday Flyer" XDOC XPR3
  echo m > "$T/Disc/Misc/notes"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go
  [ "$status" -eq 0 ]
  [ -f "$(OUT Disc)/keepers/Club Flyers/Friday Flyer" ]
  [ -f "$(OUT Disc)/_review/Misc/notes" ]
  grep -q '"type": "XDOC"' "$(OUT Disc)/types.json"
  grep -q '"type": "XDOC"' "$(OUT Disc)/keepers.manifest.json"
}

@test "--plan writes valid JSON (even for awkward names) and moves nothing" {
  make_extract "$T/Disc"; mkdir -p "$T/Disc/Say \"Hi\" & <Bye>"
  before=$(find "$T/Disc" | wc -l)
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --plan
  [ "$status" -eq 0 ]
  python3 -c "
import json,sys
p=json.load(open(sys.argv[1])); acts={a['item']:a['action'] for a in p['actions']}
assert acts['Projects']=='keepers' and acts['System Folder']=='_junk' and acts['Applications']=='_review', acts
assert 'Say \"Hi\" & <Bye>' in acts" "$(OUT Disc)/plan.json"
  [ "$(find "$T/Disc" | wc -l)" -eq "$before" ]
}

@test "full-extract clone is made by default; --no-clone skips it" {
  make_extract "$T/A"; make_extract "$T/B"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/A" --go
  [ -d "$(OUT A)/full-extract/Projects" ]
  run "$SCRIPTS/rescue-cd.sh" --src "$T/B" --go --no-clone
  [ ! -d "$(OUT B)/full-extract" ]
}

@test "legacy ~/.starmax.toml keep patterns and image threshold still apply" {
  mkdir -p "$T/Disc/Club 98" "$T/Disc/Photos" "$T/Disc/Few"
  echo x > "$T/Disc/Club 98/a"
  for i in 1 2 3 4 5; do echo i > "$T/Disc/Photos/p$i.jpg"; done
  echo i > "$T/Disc/Few/one.jpg"
  printf 'keep_patterns = "Club*,Flyer*"\nimage_threshold = 5\nnotify = 0\n' > "$HOME/.starmax.toml"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go
  [ "$status" -eq 0 ]
  [ -d "$(OUT Disc)/keepers/Club 98" ]
  [ -d "$(OUT Disc)/keepers/Photos" ]
  [ -d "$(OUT Disc)/_review/Few" ]
}

@test "an extract with nothing to junk or review still finishes and verifies" {
  mkdir -p "$T/Disc/Fonts"; echo f > "$T/Disc/Fonts/Helvetica"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go
  [ "$status" -eq 0 ]
  grep -q '"ok": true' "$(OUT Disc)/verification.json"
  [ -f "$(OUT Disc)/keepers.manifest.json" ]
}

@test "verification.json accounts for every source file, including ones left behind" {
  make_extract "$T/Disc"
  mkdir -p "$(OUT Disc)/keepers/Fonts"            # already there: Fonts stays in the source
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --no-clone
  [ "$status" -eq 0 ]
  python3 -c "
import json,sys; v=json.load(open(sys.argv[1]))
assert v['ok'] and v['left_in_source']==1 and v['sorted_files']+1==v['source_files'], v" "$(OUT Disc)/verification.json"
}

@test "--export-modern --sanitize: typed extensions, safe names, no collisions, originals untouched" {
  make_extract "$T/Disc"
  mkdir -p "$T/Disc/Projects/Old"
  echo pict1 > "$T/Disc/Projects/Logo"; set_type "$T/Disc/Projects/Logo" PICT 8BIM
  echo pict2 > "$T/Disc/Projects/Old/Logo"; set_type "$T/Disc/Projects/Old/Logo" PICT 8BIM
  echo q > "$T/Disc/Projects/Spring: Flyer?"; set_type "$T/Disc/Projects/Spring: Flyer?" XDOC XPR3
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --sanitize
  [ "$status" -eq 0 ]
  M="$(OUT Disc)/modern"
  [ -f "$M/images/Logo.pict" ] && [ -f "$M/images/Logo-2.pict" ]
  [ -f "$M/qxd/Spring_ Flyer_.qxd" ]
  [ -f "$M/qxd/Layout.qxd" ]
  [ -f "$(OUT Disc)/keepers/Projects/Spring: Flyer?" ]          # original name kept
  [ "$(get_type "$(OUT Disc)/keepers/Projects/Logo")" = "PICT 0" ]
}

@test "--strip-icons only changes the modern copies, never keepers" {
  make_extract "$T/Disc"
  echo art > "$T/Disc/Projects/Poster"; set_type "$T/Disc/Projects/Poster" PICT 8BIM 0400
  printf '' > "$T/Disc/Projects/Icon"$'\r'
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --strip-icons
  [ "$status" -eq 0 ]
  K="$(OUT Disc)/keepers/Projects"
  [ "$(get_type "$K/Poster")" = "PICT 1024" ]                  # keeper keeps its custom-icon flag
  [ -f "$K/Icon"$'\r' ]                                         # and its Icon file
  [ ! -e "$(OUT Disc)/modern/images/Icon"$'\r' ]
  [ -f "$(OUT Disc)/modern/images/Poster.pict" ]
  flags=$(get_type "$(OUT Disc)/modern/images/Poster.pict" | cut -d' ' -f2)
  [ "${flags:-0}" -eq 0 ]
}

@test "--quick-view makes PICT previews, or reports the ones it couldn't" {
  make_extract "$T/Disc"
  echo pict > "$T/Disc/Projects/Cover.pict"     # not a real PICT: only the Linux sips stub accepts it
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --quick-view
  [ "$status" -eq 0 ]
  if on_mac; then
    [[ "$output" == *'"preview_failures": ["Cover.pict"]'* ]]   # real sips refuses it, and says so
    [ ! -e "$(OUT Disc)/modern/previews/Cover.png" ]
  else
    [ -s "$(OUT Disc)/modern/previews/Cover.png" ]
  fi
}

@test "modern/fonts gets recovered fonts, not empty suitcases; fonts.md lists both" {
  command -v fondu >/dev/null || skip "fondu not installed"
  ttf=$(find_ttf); [ -n "$ttf" ] || skip "no .ttf"
  make_extract "$T/Disc"
  python3 "$REPO/tests/fixtures/make_suitcase.py" "$ttf" "$T/Disc/Fonts/Classic.dfont"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --convert-fonts --export-modern
  [ "$status" -eq 0 ]
  cmp "$ttf" "$(find "$(OUT Disc)/modern/fonts" -name '*.ttf' | head -1)"
  grep -q 'Classic.dfont (.dfont) -> ' "$(OUT Disc)/fonts.md"
}

@test "batch --dry-run moves nothing; --skip-processed skips finished discs" {
  make_extract "$T/in/A"; make_extract "$T/in/B"
  run "$SCRIPTS/batch-rescue.sh" --dry-run "$T/in"
  [ "$status" -eq 0 ]
  [ -d "$T/in/A/Projects" ] && [ ! -d "$(OUT A)/keepers" ]
  run "$SCRIPTS/rescue-cd.sh" --src "$T/in/A" --go
  run "$SCRIPTS/batch-rescue.sh" --skip-processed "$T/in"
  [[ "$output" == *"SKIP (already processed): A"* ]]
  [[ "$output" == *"OK: B"* ]]
}

@test "status lists images and rescues and flags what needs attention" {
  mkdir -p "$HOME/cd-archive/.work-1"; touch -t 202001010000 "$HOME/cd-archive/.work-1"
  head -c 2048 /dev/zero > "$HOME/cd-archive/Aged.iso"; echo "incomplete 4096 2048" > "$HOME/cd-archive/Aged.iso.status"
  make_extract "$T/Disc"
  "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go >/dev/null
  run "$REPO/bin/starmax" status
  [ "$status" -eq 0 ]
  [[ "$output" == *"Aged"*"incomplete 4096"* ]]
  [[ "$output" == *"Disc"*"verified ✓"* ]]
  [[ "$output" == *'starmax rip --resume-with /dev/diskN "Aged"'* ]]
  [[ "$output" == *"leftover temp images"* ]]
}

@test "rip uses preferred_device from ~/.starmax.toml and lists extract folders" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  printf 'preferred_device = "/dev/disk4s1s2"\n' > "$HOME/.starmax.toml"
  STUB_DISKUTIL_LIST=/nonexistent run "$SCRIPTS/rip-old-mac-cd.sh" "Pref"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Imaging whole disc: $STARMAX_DEV_PREFIX/rdisk4 (from /dev/disk4s1s2)"* ]]
  [ "$(wc -l < "$HOME/cd-archive/Pref.extracts" | tr -d ' ')" -eq 2 ]
}

@test "wizard --yes --dry-run finds the HFS disc and names it from the volume" {
  run "$REPO/bin/starmax" wizard --yes --dry-run
  [ "$status" -eq 0 ]
  [[ "$output" == *"Disc: /dev/disk4  (Starmax 1, Starmax 1 B)"* ]]
  [[ "$output" == *"starmax rip --device /dev/disk4 'Starmax 1'"* ]]
  [[ "$output" == *"--export-modern --sanitize --convert-fonts --quick-view --extract-sit --notify"* ]]
}

@test "wizard --yes rips and rescues every volume, then remembers the answers" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$REPO/bin/starmax" wizard --yes
  [ "$status" -eq 0 ]
  [ -d "$(OUT 'Starmax 1 - Starmax 1')/keepers" ]
  [ -d "$(OUT 'Starmax 1 - Starmax 1 B')/keepers" ]
  [[ "$output" == *"Done"* ]]
  grep -q '"name": "Starmax 1"' "$HOME/.config/starmax/wizard.json"
}
