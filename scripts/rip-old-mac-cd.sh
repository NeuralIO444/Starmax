#!/bin/bash
# rip-old-mac-cd.sh — image an OS 9-era HFS CD and extract every HFS volume on it
# Preferred hardware: HL-DT-ST DVDRAM GP60NB60 (more reliable on aged CDs).
#
# Usage: scripts/rip-old-mac-cd.sh [options] [name]
#
# Options:
#   -d, --device DEV     Disc to image (e.g. /dev/disk4; default $STARMAX_DEVICE if set). A slice such as /dev/disk4s1s2
#                        is widened to its whole disc unless --slice-only is given.
#                        A regular file is treated as an existing image (handy for re-runs/tests).
#   --slice-only         Image only the slice given with --device (the old behaviour)
#   --resume-with DEV    Re-read only the unreadable sectors of an existing rip from another
#                        drive, using the same ddrescue map. Needs the rip's name.
#   -o, --outdir DIR     Image dir (default: $STARMAX_IMAGES, ~/cd-archive)
#   -n, --no-eject       Skip eject
#   --slow               More conservative ddrescue (extra retries, lower speed) for aged CDs
#   -v, --verbose
#   -h, --help
#
# The whole disc is imaged from the raw device (/dev/rdiskN) as the preservation master,
# so every HFS slice and the partition map are kept in one file. Each HFS volume is then
# copied out to a temporary image for impluse (it can't read whole-disc images) and extracted
# to $STARMAX_EXTRACT_ROOT/<name>/ (one subfolder per volume when the disc has several).
# Name optional (auto from first volume or OldMacCD-<timestamp>); refuses to overwrite an image.
# Writes <name>.iso, .sha256, .status (complete / incomplete N bytes unreadable), the ddrescue map,
# and <name>.extracts (one extract folder per line, for rescue/wizard).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$SCRIPT_DIR/lib/common.sh"

ARCHIVE_DIR="$STARMAX_IMAGES"
LOG_DIR="$STARMAX_LOGS"
DEV_PREFIX="${STARMAX_DEV_PREFIX:-/dev}"   # tests point this at a temp dir
FORCE_DEV="${STARMAX_DEVICE:-}"
SLICE_ONLY=0
RESUME_DEV=""
NO_EJECT=0
VERBOSE=0
SLOW=0
NAME=""

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    -d|--device) FORCE_DEV="$2"; shift 2 ;;
    --slice-only) SLICE_ONLY=1; shift ;;
    --resume-with) RESUME_DEV="$2"; shift 2 ;;
    -o|--outdir) ARCHIVE_DIR="$2"; shift 2 ;;
    -n|--no-eject) NO_EJECT=1; shift ;;
    --slow) SLOW=1; shift ;;
    -v|--verbose) VERBOSE=1; shift ;;
    -h|--help) usage ;;
    -*) echo "Unknown option \"$1\". See: starmax help rip" >&2; exit 1 ;;
    *) NAME="$1"; shift ;;
  esac
done

[[ -n "$RESUME_DEV" && -z "$NAME" ]] && { echo "To resume, also give the rip's name, for example: starmax rip --resume-with $RESUME_DEV \"My Disc\"" >&2; exit 1; }

mkdir -p "$ARCHIVE_DIR" "$LOG_DIR"
TS=$(date +%Y%m%d-%H%M%S)
LOG="$LOG_DIR/rip-$TS.log"
exec > >(tee -a "$LOG") 2>&1
echo "=== Starmax rip $TS ==="
echo "Log: $LOG"
[[ $VERBOSE -eq 1 ]] && starmax_show_config

IMPLUSE=$(starmax_find_impluse) || {
  echo "Starmax needs impluse-hfs to read old Mac discs, and it isn't installed yet."
  echo "Setup steps: https://github.com/NeuralIO444/Starmax/wiki/How-to-Rip-a-CD  (starmax doctor checks everything)"
  exit 1
}

# Inside Starmax.app there's no Terminal to type a password into, so sudo asks through a
# macOS dialog instead (SUDO_ASKPASS, set by the app).
SUDO=(sudo)
[[ -n "${SUDO_ASKPASS:-}" ]] && SUDO=(sudo -A)

# /dev/disk4s1s2 -> disk4 ; disk4 -> disk4
whole_of() { local id="${1##*/}"; id="${id#r}"; echo "${id%%s[0-9]*}"; }
raw_of() { echo "$DEV_PREFIX/r$(whole_of "$1")"; }

# --- Which device to image ---------------------------------------------------
CD_DISK=""   # whole-disc identifier for eject, empty for image files
pick_device() {
  local dev="$1"
  if [[ -f "$dev" ]]; then
    SRC_DEV="$dev"; echo "Source is an image file: $SRC_DEV"; return
  fi
  CD_DISK=$(whole_of "$dev")
  if [[ $SLICE_ONLY -eq 1 ]]; then
    SRC_DEV="$dev"; echo "Slice only: $SRC_DEV (whole disc $CD_DISK not imaged)"
  else
    SRC_DEV=$(raw_of "$dev"); echo "Imaging whole disc: $SRC_DEV (from $dev)"
  fi
}

if [[ -n "$RESUME_DEV" ]]; then
  pick_device "$RESUME_DEV"
elif [[ -n "$FORCE_DEV" ]]; then
  pick_device "$FORCE_DEV"
else
  echo "Tip: prefer the GP60NB60. 'drutil -drive 1 status' confirms media."
  # Optical discs (CD/DVD/BD partition scheme) that carry at least one Apple_HFS slice.
  # Internal and external hard drives also use Apple_HFS, so they are never candidates.
  DISKS=()
  while IFS= read -r d; do [[ -n "$d" ]] && DISKS+=("$d"); done < <(diskutil list | awk '
    /^\/dev\// { d=$1; optical=0 }
    /CD_partition_scheme|DVD_partition_scheme|BD_partition_scheme/ { optical=1 }
    optical && /Apple_HFS/ && !seen[d]++ { print d }')
  if [[ ${#DISKS[@]} -eq 0 ]]; then
    echo "No optical disc with an HFS volume found yet."
    echo "  1. Put the disc in the drive. If macOS offers to initialize it, choose Ignore."
    echo "  2. Check the drive sees it: drutil -drive 1 status  (should not say 'No Media Inserted')"
    echo "  3. Still nothing? Find it in 'diskutil list' and run: starmax rip --device /dev/diskN \"Name\""
    exit 1
  fi
  if [[ ${#DISKS[@]} -gt 1 ]]; then
    echo "There's more than one HFS disc inserted (${DISKS[*]}), so I'll let you choose."
    echo "Pick one with --device, for example: starmax rip --device ${DISKS[0]} \"Name\""
    exit 1
  fi
  pick_device "${DISKS[0]}"
fi

[[ -z "$NAME" ]] && NAME="OldMacCD-$TS"
ISO="$ARCHIVE_DIR/$NAME.iso"
MAP="$ARCHIVE_DIR/$NAME.ddrescue.map"

if [[ -n "$RESUME_DEV" ]]; then
  [[ -f "$ISO" ]] || { echo "There's no rip called \"$NAME\" to resume ($ISO). starmax status lists your rips."; exit 1; }
  [[ -f "$MAP" ]] || { echo "\"$NAME\" was ripped without ddrescue, so there's no map to resume from. Install ddrescue (brew install ddrescue) and rip it again under a new name."; exit 1; }
  command -v ddrescue >/dev/null 2>&1 || { echo "Resuming needs ddrescue: brew install ddrescue"; exit 1; }
elif [[ -e "$ISO" ]]; then
  echo "A rip called \"$NAME\" already exists, so I've left it alone ($ISO)."
  echo "Pick another name, or to re-read its unreadable sectors: starmax rip --resume-with /dev/diskN \"$NAME\""
  exit 1
fi

# --- Image ---------------------------------------------------------------------
echo "Imaging $SRC_DEV -> $ISO"
if command -v ddrescue >/dev/null 2>&1; then
  # Raw devices are already uncached, so no -d. Optical sectors are 2048 bytes.
  OPTS=(-b 2048 -r3)
  [[ $SLOW -eq 1 ]] && OPTS=(-b 2048 -r5 --max-read-rate=4M)
  [[ -n "$RESUME_DEV" ]] && echo "Resuming with existing map: only unreadable areas are read."
  "${SUDO[@]}" ddrescue "${OPTS[@]}" "$SRC_DEV" "$ISO" "$MAP" || echo "ddrescue finished with residual errors (map: $MAP)"
else
  echo "Note: ddrescue isn't installed (brew install ddrescue), so I'm using dd. Unreadable sectors can't be tracked or retried later."
  "${SUDO[@]}" dd if="$SRC_DEV" of="$ISO" bs=2048 || { echo "dd failed"; exit 1; }
fi
"${SUDO[@]}" chown "$USER:$(id -gn)" "$ISO" "$MAP" 2>/dev/null || "${SUDO[@]}" chown "$USER" "$ISO" 2>/dev/null || true
[[ -s "$ISO" ]] || { echo "The disc image came out empty, so there's nothing to extract. Check the drive sees the disc (drutil -drive 1 status) and try the other drive."; exit 1; }

# --- Find HFS volumes ------------------------------------------------------------
WORK="$ARCHIVE_DIR/.work-$TS"
VOLS=()
while IFS= read -r v; do [[ -n "$v" ]] && VOLS+=("$v"); done < <(python3 "$STARMAX_LIB/apm.py" list "$ISO" || true)
[[ ${#VOLS[@]} -eq 0 ]] && echo "Note: I couldn't find an HFS volume inside the image, so there's nothing to extract. The image is kept: $ISO"

# Image file for volume N: the master itself when it's a bare volume, else a carved copy.
vol_image() {
  local idx="$1" length
  length=$(printf '%s\n' "${VOLS[$idx]}" | cut -f4)
  if [[ -z "$length" ]]; then echo "$ISO"; return; fi
  mkdir -p "$WORK"
  python3 "$STARMAX_LIB/apm.py" carve "$ISO" "$idx" "$WORK/vol$idx.img"
  echo "$WORK/vol$idx.img"
}
vol_name() { "$IMPLUSE" list "$1" 2>/dev/null | awk -F' contains ' '/^💿 / { sub(/^💿 /, "", $1); print $1; exit }' || true; }

# --- Auto-name from the first volume ---------------------------------------------
if [[ "$NAME" == OldMacCD-* && ${#VOLS[@]} -gt 0 ]]; then
  VOL=$(vol_name "$(vol_image 0)")
  SAFE=$(printf '%s' "$VOL" | tr -cd '[:alnum:] ._-')
  if [[ -n "$SAFE" && ! -e "$ARCHIVE_DIR/$SAFE.iso" ]]; then
    mv "$ISO" "$ARCHIVE_DIR/$SAFE.iso"
    [[ -f "$MAP" ]] && mv "$MAP" "$ARCHIVE_DIR/$SAFE.ddrescue.map"
    NAME="$SAFE"; ISO="$ARCHIVE_DIR/$NAME.iso"; MAP="$ARCHIVE_DIR/$NAME.ddrescue.map"
    echo "Auto-named from volume: $NAME"
  fi
fi

# --- Checksum and completeness (after any rename) --------------------------------
SHA=$(shasum -a 256 "$ISO" | awk '{print $1}')
echo "$SHA  $NAME.iso" > "$ISO.sha256"
if [[ -f "$MAP" ]]; then
  STATUS=$(python3 "$STARMAX_LIB/ddmap.py" "$MAP" "$(wc -c < "$ISO" | tr -d ' ')")
else
  STATUS="unknown (no ddrescue map)"
fi
echo "$STATUS" > "$ISO.status"
# Plain-words version of the status for people; .status keeps the machine-readable line
human_status() {
  case "$1" in
    complete*) echo "complete, every sector was read" ;;
    incomplete*)
      local bad total
      read -r _ bad total <<< "$1"
      echo "incomplete, $(printf "%'d" "$bad" 2>/dev/null || echo "$bad") of $(printf "%'d" "$total" 2>/dev/null || echo "$total") bytes unreadable" ;;
    *) echo "$1" ;;
  esac
}
echo "SHA-256: $SHA"
echo "Image size: $(wc -c < "$ISO" | tr -d ' ') bytes"
echo "Status: $(human_status "$STATUS")"
case "$STATUS" in incomplete*)
  echo "Some sectors are unreadable. Try the other drive:"
  echo "  scripts/rip-old-mac-cd.sh --resume-with /dev/diskN \"$NAME\"" ;;
esac

# --- Extract each volume -------------------------------------------------------------
DEST="$STARMAX_EXTRACT_ROOT/$NAME"
if [[ -e "$DEST" ]]; then
  DEST="$DEST ($TS)"
  echo "Extract folder exists; this run extracts to: $DEST"
fi

# Full extract, then a per-item fallback for volumes that trip impluse (empty names, dupFNErr)
extract_volume() {
  local img="$1" dir="$2" err="$LOG_DIR/extract-$TS-$3.err"
  mkdir -p "$dir"
  if (cd "$dir" && "$IMPLUSE" extract "$img" ':') >"$err" 2>&1; then
    echo "  full extract OK"; return 0
  fi
  echo "  full extract failed; trying item by item (see $err)"
  python3 - "$IMPLUSE" "$img" "$dir" "$err" <<'PY' || echo "  fallback extract failed too; see $err"
import subprocess, sys, os, re, json
DISC, FOLDER, FILE = '\U0001F4BF', '\U0001F4C1', '\U0001F4C4'
impluse, img, dest, err = sys.argv[1:5]
out = subprocess.run([impluse, 'list', img], capture_output=True, text=True).stdout
vol, items, seen = None, [], set()
for line in out.splitlines():
    m = re.match('^' + DISC + r' (.+) contains \d+ items$', line)
    if m: vol = m.group(1); continue
    if vol and line[:3] in (' ' + FOLDER + ' ', ' ' + FILE + ' '):
        name = line[3:].split('\t')[0].split(' contains ')[0].strip()
        if name and name not in seen: seen.add(name); items.append(name)
if not items: sys.exit(1)
os.makedirs(dest, exist_ok=True); os.chdir(dest)
ok = bad = 0; fails = []
for name in items:
    r = subprocess.run([impluse, 'extract', img, f'{vol}:{name}'], capture_output=True, text=True)
    if r.returncode == 0 or 'already exists' in (r.stdout + r.stderr): ok += 1
    else: bad += 1; fails.append({'name': name, 'err': r.stderr[:300]}); print(f'  FAIL: {name}')
print(f'  {ok}/{len(items)} top-level items OK')
if fails:
    with open(err + '.json', 'w') as f: json.dump(fails, f, indent=2)
    print('  Failures:', err + '.json')
PY
}

EXTRACTS="$ARCHIVE_DIR/$NAME.extracts"
: > "$EXTRACTS"
i=0
while [[ $i -lt ${#VOLS[@]} ]]; do
  img=$(vol_image "$i")
  if [[ ${#VOLS[@]} -eq 1 ]]; then
    dir="$DEST"
  else
    vname=$(vol_name "$img" | tr -cd '[:alnum:] ._-')
    dir="$DEST/${vname:-volume-$i}"
    [[ -e "$dir" ]] && dir="$dir-$i"
  fi
  echo "Volume $i -> $dir"
  extract_volume "$img" "$dir" "$i"
  printf '%s\n' "$dir" >> "$EXTRACTS"
  i=$((i+1))
done
# Carved images are copies of parts of the master; re-carve with scripts/lib/apm.py if needed.
[[ -d "$WORK" ]] && rm -rf "$WORK"

echo
echo "Files extracted: $(find "$DEST" -type f 2>/dev/null | wc -l | tr -d ' ')"
echo "Image (preservation master): $ISO"
echo "SHA-256: $SHA"
echo "Status: $(human_status "$STATUS")"
if [[ $NO_EJECT -eq 0 && -n "$CD_DISK" ]]; then diskutil eject "$CD_DISK" >/dev/null 2>&1 || true; fi
starmax_notify "Rip of $NAME finished: $STATUS"
echo "=== Complete. Log: $LOG ==="
