#!/usr/bin/env bats
load helpers

STARMAX="$REPO/bin/starmax"

@test "help lists every command" {
  run "$STARMAX" help
  [ "$status" -eq 0 ]
  for c in rip rescue batch index config; do [[ "$output" == *"starmax $c"* ]]; done
}

@test "works through a symlink, like an install in /usr/local/bin" {
  mkdir -p "$T/bin"; ln -s "$STARMAX" "$T/bin/starmax"
  run "$T/bin/starmax" rescue --help
  [ "$status" -eq 0 ]
  [[ "$output" == *"--convert-fonts"* ]]
}

@test "config init writes a file that config then reports" {
  run "$STARMAX" config init
  [ "$status" -eq 0 ]
  sed -i.bak 's|^STARMAX_OUT=.*|STARMAX_OUT=~/Elsewhere|' "$STARMAX_CONFIG"
  run "$STARMAX" config
  [[ "$output" == *"STARMAX_OUT           $HOME/Elsewhere"* ]]
  run "$STARMAX" config init
  [ "$status" -eq 1 ]
}

@test "rip -> rescue -> index end to end through the CLI" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$STARMAX" rip "Starmax 1"
  [ "$status" -eq 0 ]
  run "$STARMAX" rescue --src "$HOME/Desktop/Starmax 1/Starmax 1" --name "S1-A" --go
  [ "$status" -eq 0 ]
  run "$STARMAX" rescue --src "$HOME/Desktop/Starmax 1/Starmax 1 B" --name "S1-B" --go
  [ "$status" -eq 0 ]
  run "$STARMAX" index
  [ "$status" -eq 0 ]
  # Both volumes carry the same Fonts/Helvetica and Projects/Layout.qxd
  [[ "$output" == *"2 discs, 4 files, 2 unique, 2 duplicated"* ]]
  grep -q "across discs" "$HOME/Desktop/CD-Archive/archive-duplicates.md"
}

@test "index keeps files apart when only the resource fork differs, and skips empty files" {
  mkdir -p "$T/out/A" "$T/out/B"
  same=$(printf 'a%.0s' {1..64})
  cat > "$T/out/A/keepers.manifest.json" <<JSON
{"files": [{"path": "Suitcase", "size": 0, "sha256": "$same", "rsrc_size": 10, "rsrc_sha256": "r1"},
           {"path": "Empty", "size": 0, "sha256": "$same"}]}
JSON
  cat > "$T/out/B/keepers.manifest.json" <<JSON
{"files": [{"path": "Suitcase", "size": 0, "sha256": "$same", "rsrc_size": 10, "rsrc_sha256": "r2"},
           {"path": "Empty", "size": 0, "sha256": "$same"}]}
JSON
  STARMAX_OUT="$T/out" run "$STARMAX" index
  [ "$status" -eq 0 ]
  [[ "$output" == *"2 discs, 2 files, 2 unique, 0 duplicated"* ]]
}

@test "unknown command fails with usage" {
  run "$STARMAX" frobnicate
  [ "$status" -eq 1 ]
  [[ "$output" == *"Unknown command"* ]]
}
