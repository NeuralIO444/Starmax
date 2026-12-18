---
title: "Document mixed slice and whole-disc images"
labels: docs
---

## Problem
Images ripped before whole-disc imaging are single HFS slices; new rips are whole discs. Their checksums aren't comparable, and re-ripping an old disc gives a different hash.

## Proposal
- `.status` and a new `<name>.iso.json` sidecar record `layout: slice|whole-disc`, device, drive model and starmax version.
- `starmax status` shows the layout column.
- README: keep both images; never replace a slice master with a whole-disc rip without keeping the slice.

## Acceptance
Every new rip writes the sidecar; old images show `layout: slice (inferred)`.
