---
title: "starmax verify: re-check images and catch bit rot"
labels: enhancement,priority:high
---

## Proposal
`starmax verify [NAME|--all]`:
- re-hashes each `.iso` against its `.sha256`
- lists rips whose `.status` is incomplete, with the `--resume-with` command
- optionally (`--keepers`) re-hashes keepers against the manifest
- writes `verify-<date>.txt` and exits non-zero on any mismatch, so it can run as a scheduled job

## Acceptance
Flipping one byte in an image makes verify fail and name the image.
