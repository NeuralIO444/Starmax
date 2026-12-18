# Known issues and limitations

## Open
- **Not yet run on real hardware since the December rewrite.** Tests use fixture discs and a stub `impluse` that copies the output format the original parser expected. The first real rip is the real check; if extraction looks wrong, capture `impluse list` on that image.
- **PICT conversion may not work on recent macOS.** `sips` may no longer read PICT; tests use a stub on Linux, and on macOS only check that failures are reported. (#02)
- **StuffIt extraction is untested** against a real `.sit`. (#02)
- **Older rescues can't be fully indexed.** Manifests from before December have no resource-fork hashes, so their font suitcases are skipped by `starmax index`. Needs `starmax manifest --refresh`. (#03)
- **Mixed image layouts.** Images from before December are single slices; new rips are whole discs. Checksums aren't comparable — keep both. (#04)
- **Interrupted rips leave temp images** in `~/cd-archive/.work-*`. `starmax status` flags them; they're safe to delete. (#05)
- **Raw `keepers/` folders lose resource forks in cloud sync.** Back up the `-keepers.zip` (made with `ditto`) or the `.iso`. (#07)
- **No free-space check or lock** before ripping. (#08)
- **Extracted file count isn't compared** with the volume listing. (#10)
- **Mac app** on `mac-app-skeleton` isn't a buildable one-button app yet. (#14)
- **CI:** GitHub's macOS arm64 runners are sometimes unavailable and the job is cancelled; re-run it.

## Fixed
- Device auto-detect: optical discs only, whole-disc imaging, refuses ambiguity (Dec 2026).
- Special characters in names: `--sanitize` gives safe names to `modern/` copies; originals keep theirs (Dec 2026).
- Narrow heuristics: type codes, image threshold, keep patterns (Dec 2026).
- Scripts not executable in git (Dec 2026).
- Manifest reading whole files into memory: hashing is chunked (Dec 2026).
- Font conversion was detection-only: fondu conversion (Dec 2026).
- Batch stopping after one disc; bash 3.2 failures; dead emoji matching; wrong `.sha256` name; resource forks dropped from zip/manifest (Dec 2026).
- Empty-keepers abort, batch cloning its own output, unique image names, dry-run heuristics (Oct 2026).
