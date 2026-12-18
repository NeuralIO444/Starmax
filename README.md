# Starmax

Rescue OS 9-era HFS CDs on a modern Mac (personal archive tool).

Full walkthroughs, format guides, and every failure mode hit so far:
**[Starmax wiki](https://github.com/NeuralIO444/Starmax/wiki)**.

## Setup
```bash
brew install ddrescue unar          # ddrescue: bad-sector tracking + resume; unar: StuffIt
# impluse-hfs: https://github.com/boredzo/impluse-hfs (installs as `impluse`)
scripts/install-fondu.sh            # font suitcase converter (not in Homebrew)
pip3 install rich                   # optional: full-colour wizard
starmax doctor                      # checks everything above
ln -s "$PWD/bin/starmax" /usr/local/bin/starmax
starmax config init                 # optional: writes ~/.config/starmax/config
```
Scripts run under the stock macOS `/bin/bash` (3.2); nothing else to install.

## Workflow
The easy way: `starmax wizard` finds the inserted disc, checks your tools, asks a few questions
(remembered for next time), rips it and rescues every volume. `starmax wizard --yes` skips the
questions; `STARMAX_PLAIN=1` keeps it plain text. `starmax doctor` checks what's installed.

### Mac app
`app/build-app.sh` makes **Starmax.app** with [Platypus](https://sveinbjorn.org/platypus)
(install Platypus, then its command line tool from Platypus → Settings). Open the app with a disc
inserted to rip and rescue it with your saved wizard choices, or drop extracted folders on it.
It shows a progress bar, asks for your password in a normal macOS dialog, and notifies you when
it's done. Re-run the build after pulling updates; the app carries its own copy of the code.

Step by step:
```bash
starmax rip "Starmax 1"                       # image whole disc, extract every HFS volume
starmax rip --resume-with /dev/disk5 "Starmax 1"   # re-read only the bad sectors on the other drive
starmax rescue --src ~/Desktop/"Starmax 1" --plan        # plan.json: what goes where, and why
starmax rescue --src ~/Desktop/"Starmax 1" --go --convert-fonts --sanitize --quick-view
starmax batch --only 'Starmax*' --skip-processed --convert-fonts ~/Desktop/
starmax status                                # images, rescues, anything that needs attention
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
  Dry-run by default; `--go` to act; `--plan` writes `plan.json`. `--src` is required.
- Recognises files by **Finder type code** (`XDOC` Quark, `FFIL` suitcase, `PICT`…) as well as
  extension, so extensionless OS 9 files sort correctly. A folder becomes a keeper when it matches
  `STARMAX_KEEP_PATTERNS` or holds ≥1 Quark file, ≥2 fonts or ≥5 images (configurable).
- Keeps an untouched copy in `full-extract/` (default; `--no-clone` to skip).
- Every run writes `verification.json` and exits 2 if any source file is unaccounted for.
- `--export-modern` makes copies in `modern/{fonts,qxd,images,other}` for today's apps, adding
  extensions from type codes; `--sanitize` gives those copies safe names, `--quick-view` adds
  previews, `--strip-icons` clears classic custom icons on them. Keepers are never changed.
- `--convert-fonts` unpacks font suitcases (resource fork) with fondu into
  `keepers/fonts-converted/`; `--convert-pict` and `--extract-sit` work side-by-side too.
- Reports: `loot-report.md/.json`, `fonts.md/.json`, `types.json` (type/creator per file),
  `keepers.manifest.json` (sha256 of data **and** resource fork, plus type codes), and
  `<name>-keepers.zip` made with `ditto`, so resource forks survive.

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
| `STARMAX_KEEP_PATTERNS` | — | globs that always go to keepers (`Club*,Flyer*`) |
| `STARMAX_QXD/FONT/IMAGE_THRESHOLD` | 1 / 2 / 5 | how many make a folder a keeper |
| `STARMAX_DEVICE` | — | default `--device` for rip |
| `STARMAX_NOTIFY` | 0 | 1 = macOS notification when jobs finish |

The older `~/.starmax.toml` (`preferred_device`, `keep_patterns`, `junk_names`, `*_threshold`,
`notify`) is still read, below the config file.

## Hardware notes
- **Preferred drive:** HL-DT-ST DVDRAM GP60NB60 (rev LI02) — more reliable on aged 1990s CDs.
- Secondary: LG HL-DT-ST BD-RE WH16NS40 — use it for `--resume-with` passes.
- Image names must be unique; the `.iso` is the preservation master.

## Tests
```bash
brew install bats-core shellcheck
bats tests/ && shellcheck -x bin/starmax scripts/*.sh scripts/lib/common.sh
```
56 tests. macOS tools are stubbed (`tests/stubs/`); fixture discs have real Apple partition maps, and
ddrescue and fondu run for real. CI runs the suite on Ubuntu and on macOS under `/bin/bash` 3.2.

## Status
Rip, rescue, batch, wizard, status, index, doctor and the Mac app are done and tested
(56 tests, Ubuntu + macOS CI).
Not yet run on real hardware since the December rewrite.

- What changed: [CHANGELOG.md](CHANGELOG.md)
- Known issues: [BUGS.md](BUGS.md)
- What's next: [TODO.md](TODO.md), [spec](docs/SPEC-hardening.md), [issue drafts](docs/issues/)

Prototype discs (Oct 2026): Starmax.CD.22 done; Starmax 4.Back-up fully processed;
Starmax 1 both slices imaged with GP60NB60, extracted, sorted.

## License
MIT.
