#!/usr/bin/env bats
load helpers

count_files() { find "$1" -type f | wc -l | tr -d ' '; }

@test "refuses to run without --src (never sorts the Desktop by default)" {
  run "$SCRIPTS/rescue-cd.sh" --go
  [ "$status" -eq 1 ]
  [[ "$output" == *"Which extracted disc folder should I sort? Give it with --src"* ]]
}

@test "dry-run moves nothing and evaluates heuristics" {
  make_extract "$T/Disc"
  before=$(count_files "$T/Disc")
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc"
  [ "$status" -eq 0 ]
  [[ "$output" == *"would move: Projects -> keepers/  (qxd=1 fonts=0 images=0)"* ]]
  [ "$(count_files "$T/Disc")" -eq "$before" ]
}

@test "--go sorts into keepers/_junk/_review and deletes nothing" {
  make_extract "$T/Disc"
  before=$(count_files "$T/Disc")
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go
  [ "$status" -eq 0 ]
  D="$HOME/Desktop/CD-Archive/Disc"
  [ -f "$D/keepers/Fonts/Helvetica" ]
  [ -f "$D/keepers/Projects/Layout.qxd" ]
  [ -f "$D/_junk/System Folder/Finder" ]
  [ -f "$D/_review/Applications/SimpleText" ]
  [ -f "$D/_review/Read Me" ]
  after=$(( $(count_files "$D/keepers") + $(count_files "$D/_junk") + $(count_files "$D/_review") ))
  [ "$after" -eq "$before" ]
  [ -f "$D/loot-report.md" ] && [ -f "$D/loot-report.json" ]
  python3 -c "import json,sys; m=json.load(open(sys.argv[1])); assert len(m['files'])==2 and all(len(f['sha256'])==64 for f in m['files'])" "$D/keepers.manifest.json"
  unzip -l "$D/Disc-keepers.zip" | grep -q 'keepers/Fonts/Helvetica'
}

@test "--clone keeps an untouched copy of the extract" {
  make_extract "$T/Disc"
  cp -a "$T/Disc" "$T/orig"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --clone
  [ "$status" -eq 0 ]
  diff -r "$T/orig" "$HOME/Desktop/CD-Archive/Disc/full-extract"
}

@test "settings come from the config file, and the environment overrides it" {
  make_extract "$T/Disc"
  printf 'STARMAX_OUT=~/Archive\nSTARMAX_JUNK=Projects\n' > "$STARMAX_CONFIG"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go
  [ "$status" -eq 0 ]
  [ -d "$HOME/Archive/Disc/_junk/Projects" ]
  make_extract "$T/Disc2"
  STARMAX_OUT="$T/envout" run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc2" --go
  [ -d "$T/envout/Disc2/keepers" ]
}

@test "--convert-fonts unpacks a suitcase to the original TrueType font" {
  command -v fondu >/dev/null || skip "fondu not installed"
  ttf=$(find_ttf); [ -n "$ttf" ] || skip "no .ttf on this machine"
  make_extract "$T/Disc"
  python3 "$REPO/tests/fixtures/make_suitcase.py" "$ttf" "$T/Disc/Fonts/Classic.dfont"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --convert-fonts
  [ "$status" -eq 0 ]
  [[ "$output" == *'"suitcases": 1, "outputs": 1'* ]]
  out=$(find "$HOME/Desktop/CD-Archive/Disc/keepers/fonts-converted" -name '*.ttf')
  cmp "$ttf" "$out"
  [ -f "$HOME/Desktop/CD-Archive/Disc/keepers/Fonts/Classic.dfont" ]   # original kept
}

@test "macOS: suitcase in a real resource fork with Finder type FFIL is converted" {
  on_mac || skip "needs macOS resource forks"
  command -v fondu >/dev/null || skip "fondu not installed"
  ttf=$(find_ttf); [ -n "$ttf" ] || skip "no .ttf"
  make_extract "$T/Disc"
  python3 "$REPO/tests/fixtures/make_suitcase.py" "$ttf" "$T/rsrc.bin"
  f="$T/Disc/Fonts/Classic Suitcase"
  : > "$f"
  cp "$T/rsrc.bin" "$f/..namedfork/rsrc"
  xattr -wx com.apple.FinderInfo "4646494C444D4F560000000000000000 00000000000000000000000000000000" "$f"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go --convert-fonts
  [ "$status" -eq 0 ]
  out=$(find "$HOME/Desktop/CD-Archive/Disc/keepers/fonts-converted" -name '*.ttf')
  cmp "$ttf" "$out"
}

@test "macOS: manifest hashes resource forks and the keepers zip keeps them" {
  on_mac || skip "needs macOS resource forks"
  make_extract "$T/Disc"
  f="$T/Disc/Fonts/Suitcase"
  : > "$f"
  printf 'resource fork bytes' > "$f/..namedfork/rsrc"
  run "$SCRIPTS/rescue-cd.sh" --src "$T/Disc" --go
  [ "$status" -eq 0 ]
  D="$HOME/Desktop/CD-Archive/Disc"
  python3 -c "
import json,sys
m={e['path']:e for e in json.load(open(sys.argv[1]))['files']}
e=m['Fonts/Suitcase']; assert e['size']==0 and e['rsrc_size']==19, e" "$D/keepers.manifest.json"
  mkdir "$T/unz" && ditto -x -k "$D/Disc-keepers.zip" "$T/unz"
  [ "$(cat "$T/unz/keepers/Fonts/Suitcase/..namedfork/rsrc")" = "resource fork bytes" ]
}
