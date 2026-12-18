# To do

Specs: `docs/SPEC-hardening.md`. Issue drafts: `docs/issues/` (file them with `docs/issues/file-all.sh`).

## Next
- [ ] First real rip and rescue with the new pipeline on the GP60NB60; check extraction, `.status`, `modern/`
- [ ] Build Starmax.app (`app/build-app.sh`, needs Platypus's command line tool) and try it with a disc and with a dropped folder
- [ ] #02 Real PICT and StuffIt fixtures; PICT fallback when `sips` can't read it
- [ ] #03 `starmax manifest --refresh` for Starmax.CD.22, Starmax 4.Back-up, Starmax 1

## Archive integrity
- [ ] #12 `starmax verify` (re-hash images, list incomplete rips; schedulable)
- [ ] #13 Original HFS dates and custom-icon flag in the manifest (type/creator done)
- [ ] #11 Shared chunked-hash helper for index and verify; `--jobs N` (manifest done)

## Safe operation
- [ ] #05 Clean up `.work-*` on exit or Ctrl-C
- [ ] #08 Free-space check and archive lock
- [ ] #10 Compare extracted file count with the volume listing
- [ ] #09 `STARMAX_DEBUG=1` command trace

## Docs and warnings
- [ ] #04 Record image layout (slice / whole-disc) in a sidecar; show in `starmax status`
- [ ] #06 Update Shortcuts / Automator examples to pass `--src`
- [ ] #07 Warn when `keepers/` sits in a cloud-sync folder
- [ ] Refresh the wiki for the `starmax` CLI and wizard

## App
- [x] Starmax.app via Platypus (double-click or drop folders; progress bar, password dialog, notification)
- [ ] #14 Native SwiftUI app later: rebase `mac-app-skeleton`; call `bin/starmax` only, via a `--json` output mode

## Housekeeping
- [ ] Delete merged branches (needs to be run from your Mac):
  `git push origin --delete harden-audit harden-phase1 harden-all eng-1-9 engineering-pass tui-wizard features-next fold/engineering-tui docs-audit prefer-gp60`
