# Changelog

## 2026-12-18 — Starmax.app and a kinder wizard
- **Starmax.app** via Platypus (`app/build-app.sh`): open it with a disc inserted, or drop extracted folders on it. Progress bar with details, password through a macOS dialog (`sudo -A` + `app/askpass.sh`), notification when done, original disc-and-star icon. The code is unpacked once per version into `~/Library/Application Support/Starmax/`.
- **`starmax doctor`**: checks impluse-hfs, ddrescue, fondu, unar, rich and ffmpeg, and says how to add anything missing.
- **Wizard rewritten** to be friendly: four labelled steps, a tools check, waits for you to insert the disc, suggests a fresh name instead of failing on an existing one, "use the recommended settings?" instead of eight questions, a plain-words plan before anything runs, a summary with next steps, offers to open the folder in Finder, and kind messages on Ctrl-C. `STARMAX_PLAIN=1` for plain text.
- **Every error message** in rip, rescue, batch and `starmax` now says what happened and what to do next.
- Rip status is printed in plain words ("incomplete, 2,048 of 12,288 bytes unreadable"); `.status` keeps the machine-readable line.
- Fixed: a rescue of an extract with nothing to junk or review stopped right after sorting, without reports, manifest or zip.

## 2026-12-18 — Fold engineering-pass + TUI wizard
- **Sorting by Finder type code** (`XDOC`, `FFIL`, `PICT`…) as well as extension, so extensionless OS 9 files sort correctly. `types.json` and the keepers manifest (format 2) record type and creator.
- `--plan` writes `plan.json`: every top-level item, where it goes and why. Moves nothing.
- Keep patterns (`STARMAX_KEEP_PATTERNS`, `~/.starmax-keep`) and Quark/font/image thresholds (1 / 2 / 5).
- `full-extract/` clone is now the default (`--no-clone` to skip).
- Every rescue writes `verification.json` and exits 2 if any source file is unaccounted for.
- `--export-modern`, `--sanitize`, `--quick-view`, `--strip-icons` work on copies in `modern/` only. Extensions are added from type codes; names never collide. Keepers are never changed.
- Font inventory `fonts.md` / `fonts.json`, including what fondu recovered.
- `--notify` / `STARMAX_NOTIFY`. The older `~/.starmax.toml` keys are still read.
- Batch `--dry-run` and `--skip-processed`.
- `starmax status`: images, rescues, incomplete rips, leftover temp folders, unverified rescues.
- `starmax wizard`: finds the HFS disc, rips it, rescues every volume, remembers answers; `--yes`, `--dry-run`; `rich` optional.
- Rip writes `<name>.extracts` and accepts a default device (`STARMAX_DEVICE` / `preferred_device`).
- Changed from the branch versions: `--sanitize` no longer renames the extract in place; `--strip-icons` no longer strips resource forks from keepers (that emptied font suitcases); the wizard no longer passes drutil's list number as a disk number (drive 1 meant `/dev/disk1`, usually the internal drive).
- Help text prints the whole header; manifest hashing is chunked.

## 2026-12-18 — starmax CLI, whole-disc rips, tests
- `bin/starmax` entry point: `rip`, `rescue`, `batch`, `index`, `config`, `help`.
- Shared settings: environment > `~/.config/starmax/config` > defaults (`starmax config init`).
- **Whole-disc imaging** from `/dev/rdiskN`; every Apple_HFS volume is carved out and extracted (impluse can't read whole-disc images). `--slice-only` keeps the old behaviour.
- **Two-drive resume**: `--resume-with DEV` re-reads only the unreadable sectors using the same ddrescue map.
- `.status` per image: `complete` or `incomplete <bytes>`, including any tail the map doesn't cover.
- Auto-detect only considers optical discs and refuses two at once (it could pick an external hard drive before).
- `--convert-fonts` unpacks suitcases with fondu; `scripts/install-fondu.sh` builds it (Homebrew has none; the MacPorts build fails on recent macOS).
- `starmax index`: duplicate report across all rescued discs, matching data and resource forks.
- `rescue` requires `--src` (the `~/Desktop` default could sort the whole Desktop).
- Scripts are executable in git; no `chmod` step.
- 41 bats tests with stubbed macOS tools and real ddrescue/fondu; CI on Ubuntu and macOS (`/bin/bash` 3.2).

## 2026-12-18 — Silent-failure fixes
- Batch stopped after the first disc (`((count++))` under `set -e`).
- Auto-detect never ran on stock macOS (`mapfile` needs bash 4); empty flag arrays broke under bash 3.2.
- Emoji matching never matched impluse's output, so auto-naming and the extract fallback were dead.
- `.sha256` named the pre-rename file.
- The keepers zip and manifest dropped resource forks; now `ditto` and fork hashing.

## 2026-10-11 — Harden audit + docs
- Prefer GP60NB60 in rip script tips and diagnostics (`drutil -drive 1 status`).
- Heuristics evaluated in dry-run so the plan is accurate.
- Batch summary files are timestamped.

## 2026-10-11 — Phase 3
- `--clone` mode: full unmodified copy into `full-extract/` before sorting.
- Empty-keepers path no longer aborts the script.
- `batch-rescue.sh` with `--only` glob filter and automatic skip of the CD-Archive output directory.
- Mac app skeleton started on `mac-app-skeleton`.

## 2026-10-11 — Phase 2
- PICT/PCT → PNG side-by-side (`sips`), Markdown + JSON inventory, StuffIt extract via `unar`.
- Recursive heuristics on by default; keepers SHA-256 manifest; unique image names.

## 2026-10-11 — Phase 1
- Hardened rip and rescue scripts (logging, unique names, ddrescue preference, extract fallback).
