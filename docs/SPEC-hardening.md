# Starmax hardening and features spec

Covers the issue drafts in `docs/issues/`. File them with `docs/issues/file-all.sh` (needs `gh auth login`).

## Goals
1. Nothing classic is lost: resource forks, type codes, dates and every sector survive into the archive.
2. Failures are loud: partial rips, partial extracts and lost files show up in `.status`, `starmax status` and exit codes.
3. One entry point: everything runs through `bin/starmax`; the Mac app and Shortcuts only call it.

## Order of work

| Milestone | Issues | Why first |
|---|---|---|
| M1 Correct sorting | ~~#01 type codes~~ (done), #02 real PICT/StuffIt tests | Extensionless Quark files and suitcases are being missed today |
| M2 Trustworthy archive | #03 manifest refresh, #13 manifest v2, #12 verify, #11 chunked hashing | Old discs can't be indexed; no bit-rot check exists |
| M3 Safe operation | #05 temp cleanup, #08 free space + lock, #10 extract count check, #09 debug trace | Failure modes that leave junk or hide partial results |
| M4 Communication | #04 mixed layouts, #06 automations, #07 cloud-sync warning | Docs and warnings for changes already shipped |
| M5 App | #14 thin Mac app | Needs `--json` output from M2/M3 work |

## Shared design decisions

**Manifest format 2** (#03, #13). `keepers.manifest.json` gains `"format": 2`. Each file entry:

```json
{"path": "Fonts/Helvetica", "size": 0, "sha256": "…", "rsrc_size": 48213, "rsrc_sha256": "…",
 "type": "FFIL", "creator": "DMOV", "created": "1997-03-02T10:14:00", "modified": "1998-11-20T16:40:00",
 "custom_icon": false}
```
Readers treat a missing `format` as v1. `starmax manifest --refresh` upgrades v1 in place, keeping `keepers.manifest.v1.json`.

**Image sidecar** (#04, #10, #12). `<name>.iso.json` replaces the one-line `.status`, which stays for compatibility:

```json
{"format": 1, "layout": "whole-disc", "device": "/dev/rdisk4", "drive": "HL-DT-ST DVDRAM GP60NB60",
 "sha256": "…", "rip": {"status": "incomplete", "unreadable_bytes": 4096},
 "volumes": [{"name": "Starmax 1", "files_listed": 1210, "files_extracted": 1204, "extract": "~/Desktop/Starmax 1/Starmax 1"}],
 "starmax": "<git describe>"}
```

**Machine output** (#14). `starmax rip|rescue|status|verify --json` print one JSON object per line: `{"event": "progress"|"result"|"error", …}`. Human output is unchanged without the flag.

**Locks and cleanup** (#05, #08). One `trap` per script that removes temp dirs and the lock. Lock is `mkdir $STARMAX_IMAGES/.lock` with a `pid` file inside; a lock whose PID is dead is removed with a log line.

**Hashing** (#11). One `scripts/lib/hashing.py` with `sha256_file()` (1 MiB chunks) used by manifest, index and verify.

## Constraints
- Every script stays bash 3.2 compatible; CI runs macOS `/bin/bash`.
- Nothing in `keepers/`, `full-extract/` or an `.iso` is ever modified or deleted by a command; derived output goes beside it.
- Every issue lands with bats tests, and macOS-only behaviour is tested on the macOS runner, not stubbed.

## Out of scope
QuarkXPress conversion, OCR, and cloud upload.
