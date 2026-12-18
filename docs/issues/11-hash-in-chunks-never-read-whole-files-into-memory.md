---
title: "Hash in chunks, never read whole files into memory"
labels: hardening,performance
---

## Problem
`keepers.manifest.json` hashing reads each file whole (`read_bytes`). Fine for CDs, wasteful for DVD-sized items and slow on big archives.

## Status
Done for the keepers manifest (1 MiB chunks). Left: a shared helper for index refresh and verify, and `--jobs N`.

## Proposal
Shared `sha256_file(path)` helper in `scripts/lib/` reading 1 MiB chunks, used by the manifest, index refresh and verify. Optional `--jobs N` for parallel hashing.

## Acceptance
Peak memory stays flat when hashing a 2 GB file.
