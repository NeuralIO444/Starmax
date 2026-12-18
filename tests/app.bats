#!/usr/bin/env bats
# Starmax.app (Platypus), starmax doctor, and the wizard's conversation
load helpers

OUT() { echo "$HOME/Desktop/CD-Archive/$1"; }

# A stand-in for Platypus's command line tool: copies the script and bundled files into
# Contents/Resources the way Platypus does, and records its arguments.
fake_platypus() {
  mkdir -p "$T/bin"
  cat > "$T/bin/platypus" <<'SH'
#!/bin/bash
printf '%s\n' "$@" > "$PLATYPUS_ARGS"
files=(); script=""; app=""
while [[ $# -gt 0 ]]; do
  case "$1" in
    -f) files+=("$2"); shift 2 ;;
    -a|-o|-p|-I|-V|-u|-T|-i) shift 2 ;;
    -D|-y) shift ;;
    *) if [[ -z "$script" ]]; then script="$1"; else app="$1"; fi; shift ;;
  esac
done
R="$app/Contents/Resources"; mkdir -p "$R"
cp "$script" "$R/script"; chmod +x "$R/script"
for f in "${files[@]}"; do cp "$f" "$R/"; done
SH
  chmod +x "$T/bin/platypus"
  export PATH="$T/bin:$PATH" PLATYPUS_ARGS="$T/platypus-args"
}

build_app() { fake_platypus; "$REPO/app/build-app.sh" "$T/dist" >/dev/null; APP="$T/dist/Starmax.app/Contents/Resources"; }

@test "doctor says everything is in place, kindly" {
  run "$REPO/bin/starmax" doctor
  [ "$status" -eq 0 ]
  [[ "$output" == *"✓ impluse-hfs"* ]]
  [[ "$output" == *"ready to go"* ]]
}

@test "doctor explains a missing impluse-hfs and how to add it" {
  mkdir -p "$T/nobin"; for t in python3 bash; do ln -s "$(command -v $t)" "$T/nobin/$t"; done
  PATH="$T/nobin" run python3 "$REPO/scripts/lib/doctor.py"
  [ "$status" -eq 1 ]
  [[ "$output" == *"✗ impluse-hfs"*"to add it: build it once"* ]]
}

@test "build-app.sh calls Platypus with a progress-bar droplet for folders and packs the code" {
  build_app
  grep -qx 'Progress Bar' "$PLATYPUS_ARGS"
  grep -qx -- '-D' "$PLATYPUS_ARGS" && grep -qx 'public.folder' "$PLATYPUS_ARGS"
  tar -tf "$APP/starmax-payload.tar" | grep -qx 'bin/starmax'
  tar -tf "$APP/starmax-payload.tar" | grep -qx 'scripts/lib/wizard.py'
  tar -tf "$APP/starmax-payload.tar" | grep -qx 'app/askpass.sh'
  ! tar -tf "$APP/starmax-payload.tar" | grep -q pycache
  if on_mac; then grep -qx -- '-i' "$PLATYPUS_ARGS"; fi      # icon built with sips + iconutil
}

@test "opening the app rescues the inserted disc, with progress and a notification" {
  build_app
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  run "$APP/script"
  [ "$status" -eq 0 ]
  [[ "$output" == *"DETAILS:SHOW"* ]]
  [[ "$output" == *"Using the recommended settings"* ]]
  [[ "$output" == *"PROGRESS:60"* && "$output" == *"PROGRESS:100"* ]]
  [[ "$output" == *"NOTIFICATION:Starmax|Starmax 1: all done"* ]]
  [ -d "$(OUT 'Starmax 1 - Starmax 1')/keepers" ]
  [ -x "$HOME/Library/Application Support/Starmax/$(cat "$APP/starmax-version")/bin/starmax" ]
}

@test "dropping folders on the app rescues each; other files are skipped politely" {
  build_app
  make_extract "$T/Disc A"; echo x > "$T/notes.txt"
  run "$APP/script" "$T/Disc A" "$T/notes.txt"
  [ "$status" -eq 0 ]
  [ -d "$(OUT 'Disc A')/keepers" ]
  [[ "$output" == *'Skipping "notes.txt": drop a folder of extracted files'* ]]
}

@test "the app alerts kindly when no disc is inserted" {
  build_app
  STUB_DISKUTIL_LIST=/dev/null run "$APP/script"
  [ "$status" -eq 1 ]
  [[ "$output" == *"ALERT:Starmax|No old Mac disc found."* ]]
}

@test "rip uses sudo -A (a password dialog) when the app sets SUDO_ASKPASS" {
  disc_with_two_volumes "$STARMAX_DEV_PREFIX/rdisk4"
  mkdir -p "$T/bin"; printf '#!/bin/bash\necho "sudo $*" >> "%s"\n[[ $1 == -A ]] && shift\nexec "$@"\n' "$T/sudo.log" > "$T/bin/sudo"; chmod +x "$T/bin/sudo"
  PATH="$T/bin:$PATH" SUDO_ASKPASS=/bin/true run "$SCRIPTS/rip-old-mac-cd.sh" "Pw"
  [ "$status" -eq 0 ]
  grep -q '^sudo -A ' "$T/sudo.log"
}

@test "wizard walks through four friendly steps and shows the plan" {
  run "$REPO/bin/starmax" wizard --yes --dry-run
  [ "$status" -eq 0 ]
  for s in "Step 1 of 4 · Checking your tools" "Step 2 of 4 · Finding the disc" "Step 3 of 4 · A few choices" "Step 4 of 4 · Rescuing"; do
    [[ "$output" == *"$s"* ]]
  done
  [[ "$output" == *"Here's the plan:"* ]]
  [[ "$output" == *"Nothing was run because of --dry-run."* ]]
}

@test "wizard suggests a fresh name when a rip by that name exists" {
  mkdir -p "$HOME/cd-archive"; : > "$HOME/cd-archive/Starmax 1.iso"
  run "$REPO/bin/starmax" wizard --yes --dry-run
  [[ "$output" == *'You already have a rip called "Starmax 1", so I'"'"'ll suggest "Starmax 1 2" to keep both.'* ]]
  [[ "$output" == *"starmax rip --device /dev/disk4 'Starmax 1 2'"* ]]
}

@test "wizard without a disc explains what to do and stops gently" {
  STUB_DISKUTIL_LIST=/dev/null run "$REPO/bin/starmax" wizard --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"I don't see an old Mac disc yet."* ]]
  [[ "$output" == *"choose Ignore"* ]]
}

@test "wizard stops kindly when impluse-hfs isn't installed" {
  mkdir -p "$T/nobin"; for t in python3 bash dirname sed awk tr cat; do ln -s "$(command -v $t)" "$T/nobin/$t"; done
  PATH="$T/nobin" run "$REPO/bin/starmax" wizard --yes
  [ "$status" -eq 1 ]
  [[ "$output" == *"Starmax needs impluse-hfs to read old Mac discs, and it isn't installed yet."* ]]
}

@test "interactive: decline the recommendations, pick options one by one, then decline to start" {
  # name (Return), recommended? n, then 8 options, then Ready? n
  STARMAX_PLAIN=1 run python3 "$REPO/tests/drive_tty.py" "|n|y|n|y|n|n|n|y|n|n" "$REPO/bin/starmax" wizard
  [ "$status" -eq 0 ]
  [[ "$output" == *"Here's what I recommend doing with the files:"* ]]
  [[ "$output" == *"No problem, let's go through them one at a time."* ]]
  [[ "$output" == *"All right, nothing was changed."* ]]
  python3 -c "
import json,sys; a=json.load(open(sys.argv[1]))
assert a['modern'] and not a['sanitize'] and a['fonts'] and not a['quick'] and a['sit'] and not a['notify'], a" "$HOME/.config/starmax/wizard.json"
}

@test "interactive: saved choices are offered next time" {
  mkdir -p "$HOME/.config/starmax"; echo '{"name": "Old", "modern": false}' > "$HOME/.config/starmax/wizard.json"
  STARMAX_PLAIN=1 run python3 "$REPO/tests/drive_tty.py" "|y|n" "$REPO/bin/starmax" wizard
  [ "$status" -eq 0 ]
  [[ "$output" == *"· Modern copies"* ]]
  [[ "$output" == *"Use your saved choices?"* ]]
}

@test "interactive with rich: the colour version asks the same questions" {
  python3 -c "import rich" 2>/dev/null || skip "rich not installed"
  run python3 "$REPO/tests/drive_tty.py" "|y|n" "$REPO/bin/starmax" wizard
  [ "$status" -eq 0 ]
  [[ "$output" == *"Use these recommended settings?"* ]]
  [[ "$output" == *"nothing was changed"* ]]
}
