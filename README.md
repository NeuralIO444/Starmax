# Starmax

Rescue OS 9-era HFS CDs on a modern Mac (personal archive tool).

Full walkthroughs, format guides, and every failure mode hit so far:
**[Starmax wiki](https://github.com/NeuralIO444/Starmax/wiki)**.

## Setup
```bash
brew install ddrescue unar          # ddrescue: bad-sector tracking + resume; unar: StuffIt
# impluse-hfs: https://github.com/boredzo/impluse-hfs (installs as `impluse`)
scripts/install-fondu.sh            # font suitcase converter (not in Homebrew)
ln -s "$PWD/bin/starmax" /usr/local/bin/starmax
starmax config init                 # optional: writes ~/.config/starmax/config
```
Scripts run under the stock macOS `/bin/bash` (3.2); nothing else to install.

## Workflow
```bash
starmax rip "Starmax 1"                       # image whole disc, extract every HFS volume
starmax rip --resume-with /dev/disk5 "Starmax 1"   # re-read only the bad sectors on the other drive
starmax rescue --src ~/Desktop/"Starmax 1" --go --clone --convert-pict --extract-sit --convert-fonts
starmax batch --only 'Starmax*' --clone --convert-fonts ~/Desktop/
starmax index                                 # duplicate report across all rescued discs
```
`starmax help <command>` shows every option. The `scripts/*.sh` files still work on their own.

### Rip
- Images the **whole disc** from the raw device (`/dev/rdiskN`) as the preservation master,
  so every HFS slice and the partition map live in one `.iso`. `--device /dev/disk4s1s2` is
  widened to the whole disc; add `--slice-only` for the old one-slice behaviour.
- Each HFS volume is copied out for impluse (it can't read whole-disc images) and extracted to
  `~/Desktop/<name>/` — one subfolder per volume when the disc has several.
- Auto-detect only considers optical discs and refuses when two are inserted. Confirm media
  with `drutil -drive 1 status`; pass `--device /dev/diskN` when unsure.
- Writes `<name>.iso`, `.sha256`, `.ddrescue.map` and `.status` to `~/cd-archive/`.
  `.status` says `complete` or `incomplete <bytes unreadable>`; when incomplete, the rip
  prints the `--resume-with` command. ddrescue keeps the map, so the second drive reads only
  what the first couldn't.

### Rescue
- Sorts an extract into `keepers/`, `_junk/`, `_review/` under `~/Desktop/CD-Archive/<name>/`.
  Dry-run by default; `--go` to act. `--src` is required.
- `--clone` keeps an untouched copy in `full-extract/`.
- `--convert-fonts` unpacks font suitcases (resource fork) with fondu into
  `keepers/fonts-converted/`; `--convert-pict` and `--extract-sit` work side-by-side too.
- Reports: `loot-report.md/.json`, `keepers.manifest.json` (sha256 of data **and** resource
  fork), and `<name>-keepers.zip` made with `ditto`, so resource forks survive.

**Nothing is deleted.** Trash `_junk/` in Finder after review.

### Index
`starmax index` reads every `keepers.manifest.json` and writes `archive-index.json` and
`archive-duplicates.md` to `~/Desktop/CD-Archive/`: files present on several discs, biggest
redundancy first. Both forks must match.

## Settings
Environment variables override `~/.config/starmax/config`, which overrides the defaults.
`starmax config` shows what's active.

| Variable | Default | Holds |
|---|---|---|
| `STARMAX_IMAGES` | `~/cd-archive` | disc images, checksums, maps, status |
| `STARMAX_LOGS` | `$STARMAX_IMAGES/logs` | rip logs |
| `STARMAX_EXTRACT_ROOT` | `~/Desktop` | raw extracts from rip |
| `STARMAX_OUT` | `~/Desktop/CD-Archive` | rescue output, batch summaries, index |
| `STARMAX_KEEP` / `STARMAX_JUNK` | — | extra comma-separated names for sorting |

## Hardware notes
- **Preferred drive:** HL-DT-ST DVDRAM GP60NB60 (rev LI02) — more reliable on aged 1990s CDs.
- Secondary: LG HL-DT-ST BD-RE WH16NS40 — use it for `--resume-with` passes.
- Image names must be unique; the `.iso` is the preservation master.

## Tests
```bash
brew install bats-core shellcheck
bats tests/ && shellcheck -x bin/starmax scripts/*.sh scripts/lib/common.sh
```
macOS tools are stubbed (`tests/stubs/`); fixture discs have real Apple partition maps, and
ddrescue and fondu run for real. CI runs the suite on Ubuntu and on macOS under `/bin/bash` 3.2.

## Status
- [x] Phase 1–3: hardened rip, rescue, batch, clone mode
- [x] Whole-disc imaging, two-drive resume, completeness status
- [x] Font suitcase conversion (fondu)
- [x] `starmax` CLI, shared config, cross-disc duplicate index
- [x] Test suite + CI (Ubuntu + macOS)
- [ ] One-button Mac app (skeleton on `mac-app-skeleton`)

Prototype discs (Oct 2026): Starmax.CD.22 done; Starmax 4.Back-up fully processed;
Starmax 1 both slices imaged with GP60NB60, extracted, sorted.

## License
MIT.
