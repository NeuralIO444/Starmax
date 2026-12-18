---
title: "Warn about cloud sync stripping resource forks"
labels: docs,safety
---

## Problem
Syncing a raw `keepers/` folder to Dropbox or Google Drive drops resource forks; suitcases and many classic files become empty.

## Proposal
- Rescue prints a one-line warning when `keepers/` sits inside a known sync folder (Dropbox, Google Drive, iCloud Drive paths).
- README: back up the `-keepers.zip` (ditto, keeps forks) or the `.iso`, not the folder.

## Acceptance
Rescue into `~/Dropbox/...` prints the warning; zip restores forks (covered by the existing macOS test).
