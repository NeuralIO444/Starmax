#!/bin/bash
# rescue-cd.sh — sort an extracted disc into keepers/_junk/_review and modernize copies
#
# Usage: scripts/rescue-cd.sh [options] --src DIR [name]   (or: rescue-cd.sh [options] DIR [name])
#
# Options:
#   --go                 Live mode (default dry-run)
#   --plan               Write plan.json (what would move where, and why) and stop
#   --no-clone           Skip the untouched copy in full-extract/ (made by default)
#   -s, --src DIR        Source extracted folder (required)
#   -n, --name NAME      Disc name (default: the source folder's name)
#   -o, --outdir DIR     Output base (default: $STARMAX_OUT, ~/Desktop/CD-Archive)
#   --keep LIST          Extra keep names (comma)
#   --junk LIST          Extra junk names (comma)
#   --convert-pict       Side-by-side PICT/PCT → PNG via sips
#   --extract-sit        Extract .sit/.sitx with unar (if present)
#   --convert-fonts      Side-by-side font suitcase → TTF/PFB/BDF via fondu, in keepers/fonts-converted/
#   --export-modern      Copies for today's apps in modern/{fonts,qxd,images,other}
#   --sanitize           Safe file names in modern/ (implies --export-modern; originals keep theirs)
#   --quick-view         PNG previews of PICTs and poster frames of movies in modern/previews/
#   --strip-icons        Clear classic custom icons on the modern/ copies (implies --export-modern)
#   --notify             macOS notification when done (or STARMAX_NOTIFY=1)
#   --no-heuristics      Disable content heuristics
#   -v, --verbose        Also print the active settings
#   -h, --help
#
# Sorting: a top-level item goes to keepers when it matches STARMAX_KEEP_PATTERNS, or holds at
# least STARMAX_QXD_THRESHOLD QuarkXPress files, STARMAX_FONT_THRESHOLD fonts or
# STARMAX_IMAGE_THRESHOLD images — recognised by Finder type code (XDOC, FFIL, PICT…) or extension.
#
# NOTHING is deleted or renamed in place. Junk goes to _junk/; you trash it in Finder after review.
# Every run checks that each source file ended up somewhere (verification.json).

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
# shellcheck source=lib/common.sh
. "$SCRIPT_DIR/lib/common.sh"

SRC=""
NAME=""
OUTBASE="$STARMAX_OUT"
GO=0
PLAN=0
CLONE=1
VERBOSE=0
CONVERT_PICT=0
EXTRACT_SIT=0
CONVERT_FONTS=0
EXPORT_MODERN=0
SANITIZE=0
QUICK_VIEW=0
STRIP_ICONS=0
HEURISTICS=1
EXTRA_KEEP=""
EXTRA_JUNK=""

usage() { awk 'NR>1 && /^#/ {sub(/^# ?/, ""); print; next} NR>1 {exit}' "$0"; exit 0; }

while [[ $# -gt 0 ]]; do
  case "$1" in
    --go) GO=1; shift ;;
    --plan) PLAN=1; shift ;;
    --clone) CLONE=1; shift ;;            # default now; kept for old scripts
    --no-clone) CLONE=0; shift ;;
    -s|--src) SRC="$2"; shift 2 ;;
    -n|--name) NAME="$2"; shift 2 ;;
    -o|--outdir) OUTBASE="$2"; shift 2 ;;
    --keep) EXTRA_KEEP="$2"; shift 2 ;;
    --junk) EXTRA_JUNK="$2"; shift 2 ;;
    --convert-pict) CONVERT_PICT=1; shift ;;
    --extract-sit) EXTRACT_SIT=1; shift ;;
    --convert-fonts) CONVERT_FONTS=1; shift ;;
    --export-modern) EXPORT_MODERN=1; shift ;;
    --sanitize) SANITIZE=1; EXPORT_MODERN=1; shift ;;
    --quick-view) QUICK_VIEW=1; EXPORT_MODERN=1; shift ;;
    --strip-icons) STRIP_ICONS=1; EXPORT_MODERN=1; shift ;;
    --notify) STARMAX_NOTIFY=1; shift ;;
    --verify|--manifest) shift ;;        # always on now; kept for old scripts
    --no-heuristics) HEURISTICS=0; shift ;;
    -v|--verbose) VERBOSE=1; shift ;;
    -h|--help) usage ;;
    -*) echo "Unknown option \"$1\". See: starmax help rescue" >&2; exit 1 ;;
    *)
      if [[ -z "$SRC" ]]; then SRC="$1"
      elif [[ -z "$NAME" ]]; then NAME="$1"
      fi
      shift ;;
  esac
done

# No default source: defaulting to ~/Desktop once meant --go could sort the whole Desktop.
[[ -z "$SRC" ]] && { echo "Which extracted disc folder should I sort? Give it with --src, for example: starmax rescue --src ~/Desktop/\"My Disc\"" >&2; exit 1; }
SRC="${SRC%/}"
[[ -z "$NAME" ]] && NAME="$(basename "$SRC")"

DEST="$OUTBASE/$NAME"
KEEP="$DEST/keepers"
JUNK="$DEST/_junk"
REVIEW="$DEST/_review"
CLONE_DEST="$DEST/full-extract"
MODERN="$DEST/modern"
LOG="$DEST/rescue.log"

if [[ ! -d "$SRC" ]]; then echo "I can't find the folder \"$SRC\". Tip: drag the folder into Terminal to paste its exact path."; exit 1; fi
mkdir -p "$DEST"
exec > >(tee -a "$LOG") 2>&1

echo "=== Starmax rescue: $NAME ==="
echo "Source: $SRC"
echo "Dest:   $DEST"
if [[ $PLAN -eq 1 ]]; then MODE=PLAN; elif [[ $GO -eq 1 ]]; then MODE=LIVE; else MODE=DRY-RUN; fi
echo "Mode:   $MODE"
echo "Clone:  $([[ $CLONE -eq 1 ]] && echo ON || echo OFF)"
echo "Heuristics: $([[ $HEURISTICS -eq 1 ]] && echo "ON (qxd>=$STARMAX_QXD_THRESHOLD fonts>=$STARMAX_FONT_THRESHOLD images>=$STARMAX_IMAGE_THRESHOLD)" || echo OFF)"
[[ $VERBOSE -eq 1 ]] && starmax_show_config

# --- Classification lists ---
junk_names=( "Desktop DB" "Desktop DF" "Preferences" "Previous System Folder" "Extensions" "System Folder" )
review_names=( "Applications" )
keep_names=( "Fonts" )
keep_patterns=()
IFS=',' read -ra ek <<< "${STARMAX_KEEP:-},${EXTRA_KEEP:-}"
IFS=',' read -ra ej <<< "${STARMAX_JUNK:-},${EXTRA_JUNK:-}"
IFS=',' read -ra kp <<< "${STARMAX_KEEP_PATTERNS:-},"
for x in "${ek[@]}"; do [[ -n "$x" ]] && keep_names+=("$x"); done
for x in "${ej[@]}"; do [[ -n "$x" ]] && junk_names+=("$x"); done
for x in "${kp[@]}"; do [[ -n "$x" ]] && keep_patterns+=("$x"); done
if [[ -f "$HOME/.starmax-keep" ]]; then     # older one-pattern-per-line file
  while IFS= read -r x; do [[ -n "$x" && "$x" != \#* ]] && keep_patterns+=("$x"); done < "$HOME/.starmax-keep"
fi

in_list() { local needle="$1" x; shift; for x in "$@"; do [[ "$x" == "$needle" ]] && return 0; done; return 1; }

# classify NAME -> "keepers|reason", "_junk|reason" or "_review|reason"
classify() {
  local base="$1" pat c qxd fonts images
  if in_list "$base" "${keep_names[@]}"; then echo "keepers|explicit keep"; return; fi
  if in_list "$base" "${junk_names[@]}"; then echo "_junk|explicit junk"; return; fi
  if in_list "$base" "${review_names[@]}"; then echo "_review|explicit review"; return; fi
  if [[ ${#keep_patterns[@]} -gt 0 ]]; then
    for pat in "${keep_patterns[@]}"; do
      # shellcheck disable=SC2254
      case "$base" in $pat) echo "keepers|pattern $pat"; return ;; esac
    done
  fi
  if [[ $HEURISTICS -eq 1 ]]; then
    c=$(python3 "$STARMAX_LIB/macmeta.py" counts "$SRC/$base")
    qxd=$(printf '%s' "$c" | sed 's/.*"qxd": \([0-9]*\).*/\1/')
    fonts=$(printf '%s' "$c" | sed 's/.*"fonts": \([0-9]*\).*/\1/')
    images=$(printf '%s' "$c" | sed 's/.*"images": \([0-9]*\).*/\1/')
    if [[ $qxd -ge $STARMAX_QXD_THRESHOLD || $fonts -ge $STARMAX_FONT_THRESHOLD || $images -ge $STARMAX_IMAGE_THRESHOLD ]]; then
      echo "keepers|qxd=$qxd fonts=$fonts images=$images"; return
    fi
  fi
  echo "_review|default"
}

# 0 for a folder that doesn't exist (e.g. no _junk/ on this disc) instead of failing under pipefail
count_files() { [[ -d "$1" ]] || { echo 0; return; }; find "$1" -type f 2>/dev/null | wc -l | tr -d ' '; }

# --- Plan (every top-level item, where it goes and why) ---
PLAN_TSV="$DEST/.plan.tsv"
: > "$PLAN_TSV"
while IFS= read -r -d '' entry; do
  base=$(basename "$entry")
  r=$(classify "$base")
  printf '%s\t%s\t%s\n' "$base" "${r%%|*}" "${r#*|}" >> "$PLAN_TSV"
done < <(find "$SRC" -mindepth 1 -maxdepth 1 -print0 2>/dev/null)

if [[ $PLAN -eq 1 ]]; then
  python3 - "$PLAN_TSV" "$DEST/plan.json" "$NAME" "$SRC" <<'PY'
import json, sys, time
tsv, out, name, src = sys.argv[1:5]
rows = [l.rstrip("\n").split("\t") for l in open(tsv, encoding="utf-8", errors="surrogateescape") if l.strip()]
acts = [{"item": i, "action": a, "reason": r} for i, a, r in rows]
json.dump({"name": name, "source": src, "generated": int(time.time()), "actions": acts},
          open(out, "w"), indent=2, ensure_ascii=False)
for a in acts: print(f"  {a['action']:<8} {a['item']}  ({a['reason']})")
PY
  rm -f "$PLAN_TSV"
  echo "Plan: $DEST/plan.json"
  exit 0
fi

# --- Clone (full unmodified copy) ---
if [[ $CLONE -eq 1 ]]; then
  echo
  echo "--- clone (full unmodified copy) ---"
  if [[ $GO -eq 1 ]]; then
    if [[ -d "$CLONE_DEST" ]]; then
      echo "  full-extract already exists, skipped."
    else
      mkdir -p "$CLONE_DEST"
      cp -a "$SRC"/. "$CLONE_DEST"/ && echo "  cloned to $CLONE_DEST"
    fi
  else
    echo "  would clone entire source to $CLONE_DEST"
  fi
fi

# --- Sort ---
SOURCE_FILES=$(count_files "$SRC")
echo
echo "--- classification ---"
while IFS=$'\t' read -r base action reason; do
  [[ -z "$base" ]] && continue
  case "$action" in keepers) dest="$KEEP" ;; _junk) dest="$JUNK" ;; *) dest="$REVIEW" ;; esac
  if [[ $GO -eq 1 ]]; then
    mkdir -p "$dest"
    if [[ -e "$dest/$base" ]]; then
      echo "  skip (exists): $base"
    else
      mv "$SRC/$base" "$dest/$base" && echo "  moved: $base -> $action/  ($reason)"
    fi
  else
    echo "  would move: $base -> $action/  ($reason)"
  fi
done < "$PLAN_TSV"
rm -f "$PLAN_TSV"

if [[ $GO -eq 0 ]]; then
  echo
  echo "Dry-run complete. Re-run with --go (or --plan for plan.json)."
  exit 0
fi
mkdir -p "$KEEP"

# --- Nothing lost: every source file is sorted or still in the source ---
SORTED=$(( $(count_files "$KEEP") + $(count_files "$JUNK") + $(count_files "$REVIEW") ))
LEFT=$(count_files "$SRC")
CLONED=0; [[ -d "$CLONE_DEST" ]] && CLONED=$(count_files "$CLONE_DEST")
VERIFY_OK=1; [[ $((SORTED + LEFT)) -eq $SOURCE_FILES ]] || VERIFY_OK=0
printf '{"source_files": %s, "sorted_files": %s, "left_in_source": %s, "full_extract_files": %s, "ok": %s}\n' \
  "$SOURCE_FILES" "$SORTED" "$LEFT" "$CLONED" "$([[ $VERIFY_OK -eq 1 ]] && echo true || echo false)" > "$DEST/verification.json"
if [[ $VERIFY_OK -eq 1 ]]; then
  echo "Verified: $SOURCE_FILES source files = $SORTED sorted + $LEFT left in source"
else
  echo "Heads up, file count mismatch: $SOURCE_FILES files in the source, but $SORTED sorted + $LEFT still there."
  echo "Nothing was deleted. The counts are in verification.json."
fi

# --- PICT side-by-side ---
if [[ $CONVERT_PICT -eq 1 ]]; then
  echo
  echo "--- PICT → PNG (side-by-side) ---"
  find "$KEEP" -type f \( -iname '*.pict' -o -iname '*.pct' \) -print0 2>/dev/null | while IFS= read -r -d '' f; do
    png="${f%.*}.png"
    if [[ -e "$png" ]]; then
      echo "  skip (exists): $png"
    else
      sips -s format png "$f" --out "$png" >/dev/null 2>&1 && echo "  converted: $(basename "$f") → $(basename "$png")" || echo "  failed: $f"
    fi
  done || true
fi

# --- StuffIt ---
if [[ $EXTRACT_SIT -eq 1 ]]; then
  echo
  echo "--- StuffIt extract ---"
  if ! command -v unar >/dev/null 2>&1; then
    echo "  unar not found (brew install unar). Skipping."
  else
    find "$KEEP" -type f \( -iname '*.sit' -o -iname '*.sitx' \) -print0 2>/dev/null | while IFS= read -r -d '' f; do
      base=$(basename "$f")
      outdir="$KEEP/unarchived/${base%.*}"
      if [[ -d "$outdir" ]]; then
        echo "  skip (exists): $outdir"
      else
        mkdir -p "$outdir"
        unar -quiet -output-directory "$outdir" "$f" && echo "  extracted: $base → unarchived/" || echo "  failed: $f"
      fi
    done || true
  fi
fi

# --- Font suitcases ---
if [[ $CONVERT_FONTS -eq 1 ]]; then
  echo
  echo "--- font suitcases → fonts-converted/ (side-by-side) ---"
  python3 "$STARMAX_LIB/fonts.py" "$KEEP" || echo "  font conversion failed"
fi

# --- Modern copies ---
if [[ $EXPORT_MODERN -eq 1 ]]; then
  echo
  echo "--- modern/ (copies for today's apps) ---"
  margs=()
  [[ $SANITIZE -eq 1 ]] && margs+=(--sanitize)
  [[ $QUICK_VIEW -eq 1 ]] && margs+=(--quick-view)
  [[ $STRIP_ICONS -eq 1 ]] && margs+=(--strip-icons)
  python3 "$STARMAX_LIB/modern.py" export "$KEEP" "$MODERN" ${margs[@]+"${margs[@]}"} || echo "  modern export failed"
fi

# --- Reports ---
echo
echo "--- reports ---"
python3 "$STARMAX_LIB/macmeta.py" types "$KEEP" "$DEST/types.json" || true
python3 "$STARMAX_LIB/fonts.py" inventory "$KEEP" "$DEST" || true
python3 - "$KEEP" "$DEST" "$NAME" "$CLONE" "$CONVERT_FONTS" <<'PY' || true
import json, os, sys, time, hashlib
from pathlib import Path
sys.path.insert(0, os.environ["STARMAX_LIB"])
import macmeta
keep, dest, name, clone, fonts_done = Path(sys.argv[1]), Path(sys.argv[2]), sys.argv[3], sys.argv[4] == "1", sys.argv[5] == "1"

def sha256_file(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for chunk in iter(lambda: f.read(1 << 20), b""):
            h.update(chunk)
    return h.hexdigest()

files, manifest, groups = [], [], {"fonts": [], "qxd": [], "images": [], "other": []}
for p in macmeta.walk_files(keep):
    rel = str(p.relative_to(keep))
    st = p.stat()
    ftype, creator = macmeta.type_creator(p)
    cat = macmeta.category(p, ftype)
    ext = p.suffix.lower()
    files.append({"path": rel, "size": st.st_size, "mtime": int(st.st_mtime), "ext": ext,
                  "type": ftype, "creator": creator, "category": cat,
                  "is_font": cat == "fonts", "is_qxd": cat == "qxd",
                  "is_pict": ext in (".pict", ".pct") or ftype == "PICT", "is_sit": ext in (".sit", ".sitx")})
    groups[cat].append(rel + (f"  [{ftype}]" if ftype else ""))
    entry = {"path": rel, "size": st.st_size, "mtime": int(st.st_mtime), "sha256": sha256_file(p)}
    rsrc = Path(str(p) + "/..namedfork/rsrc")
    try:
        rs = rsrc.stat().st_size
    except OSError:
        rs = 0
    if rs:
        entry["rsrc_size"] = rs
        entry["rsrc_sha256"] = sha256_file(rsrc)
    if ftype:
        entry["type"], entry["creator"] = ftype, creator
    manifest.append(entry)

json.dump({"name": name, "generated": int(time.time()), "files": files}, open(dest / "loot-report.json", "w"), indent=2)
json.dump({"format": 2, "generated": int(time.time()), "files": manifest}, open(dest / "keepers.manifest.json", "w"), indent=2)
with open(dest / "loot-report.md", "w") as f:
    f.write(f"# Loot report — {name}\n\nGenerated: {time.ctime()}\n\n")
    for title, key in (("Fonts", "fonts"), ("QuarkXPress", "qxd"), ("Images", "images")):
        f.write(f"## {title} ({len(groups[key])})\n" + "".join(f"- {x}\n" for x in groups[key]) + "\n")
    f.write("## Modernize checklist\n")
    f.write("- [ ] Fonts: see fonts.md" + ("" if fonts_done else " — re-run with --convert-fonts to unpack suitcases") + "\n")
    f.write("- [ ] QuarkXPress: open the copies in modern/qxd (install recovered fonts first)\n")
    f.write("- [ ] Review _review/ and trash _junk/ in Finder\n- [ ] The .iso remains the preservation master\n")
    if clone:
        f.write("- [ ] Full unmodified extract is in full-extract/\n")
print(f"loot-report.md/.json, keepers.manifest.json: {len(files)} files")
PY

# --- Archive (ditto keeps resource forks; zip -r drops them) ---
ZIP="$DEST/$NAME-keepers.zip"
if [[ ! -f "$ZIP" ]]; then
  if command -v ditto >/dev/null 2>&1; then
    (cd "$DEST" && ditto -c -k --sequesterRsrc --keepParent keepers "$NAME-keepers.zip") && echo "Zip: $ZIP" || echo "Zip skipped (error)"
  else
    echo "Zip skipped (ditto is macOS-only)"
  fi
else
  echo "Zip exists, skipped."
fi

printf '{"completed": %s, "status": "%s"}\n' "$(date +%s)" "$([[ $VERIFY_OK -eq 1 ]] && echo "done" || echo "check")" > "$DEST/state.json"
starmax_notify "Rescue of $NAME finished"

echo
echo "=== Done ==="
echo "Keepers: $KEEP"
[[ $CLONE -eq 1 ]] && echo "Full extract: $CLONE_DEST"
[[ $EXPORT_MODERN -eq 1 ]] && echo "Modern copies: $MODERN"
echo "Reports: loot-report.md, fonts.md, types.json, keepers.manifest.json, verification.json"
echo "Log: $LOG"
echo "Next: review _review/ and _junk/, then trash _junk/ yourself. The .iso stays the master."
[[ $VERIFY_OK -eq 1 ]] || exit 2
