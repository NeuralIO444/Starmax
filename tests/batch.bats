#!/usr/bin/env bats
load helpers

@test "processes every disc folder, not just the first" {
  for d in "Starmax 1" "Starmax 2" "Starmax 3"; do make_extract "$T/in/$d"; done
  run "$SCRIPTS/batch-rescue.sh" "$T/in"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Batch complete: 3 items"* ]]
  for d in "Starmax 1" "Starmax 2" "Starmax 3"; do [ -d "$HOME/Desktop/CD-Archive/$d/keepers" ]; done
}

@test "--only filters by name, flags pass through, output dir is skipped" {
  make_extract "$T/in/Starmax 1"; make_extract "$T/in/Other"
  mkdir -p "$HOME/Desktop/CD-Archive"
  run "$SCRIPTS/batch-rescue.sh" --only 'Starmax*' --clone "$HOME/Desktop"
  [ "$status" -eq 0 ]
  run "$SCRIPTS/batch-rescue.sh" --only 'Starmax*' --clone "$T/in"
  [ "$status" -eq 0 ]
  [[ "$output" == *"Batch complete: 1 items"* ]]
  [ -d "$HOME/Desktop/CD-Archive/Starmax 1/full-extract" ]
  [ ! -d "$HOME/Desktop/CD-Archive/Other" ]
}

@test "a failing disc is reported and the batch carries on" {
  make_extract "$T/in/A"; make_extract "$T/in/B"
  mkdir -p "$HOME/Desktop/CD-Archive"; echo blocker > "$HOME/Desktop/CD-Archive/A"   # A can't get an output folder
  run "$SCRIPTS/batch-rescue.sh" "$T/in"
  [ "$status" -eq 0 ]
  [[ "$output" == *"FAILED: A"* ]]
  [[ "$output" == *"OK: B"* ]]
}
