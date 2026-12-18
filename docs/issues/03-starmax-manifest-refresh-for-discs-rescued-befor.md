---
title: "starmax manifest --refresh for discs rescued before resource-fork hashing"
labels: enhancement,index,priority:high
---

## Problem
Manifests for Starmax.CD.22, Starmax 4.Back-up and Starmax 1 were written before resource-fork hashing. Their font suitcases have an empty data fork, so `starmax index` skips them and can't match old files to new rescues.

## Proposal
`starmax manifest --refresh [NAME|--all]` rebuilds `keepers.manifest.json` from `keepers/` using the current format (data + resource fork sha256, type/creator). The old manifest is kept as `keepers.manifest.v1.json`.
`starmax index` warns when it reads a manifest without the `format` field.

## Acceptance
- After refresh, suitcases in old discs appear in the index with `rsrc_sha256`.
- Running refresh twice changes nothing.

## Tests
Fixture with a v1 manifest; refresh; index matches it against a new rescue of the same files.
