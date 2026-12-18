---
title: "Record type, creator and original dates in the manifest"
labels: enhancement,manifest
---

## Status
Done: `format: 2`, `type` and `creator` per file (rescue now writes them).
Left: original HFS `created`/`modified` dates and `custom_icon`.

## Proposal
Manifest format 2 adds per file: `type`, `creator`, `created`, `modified` (HFS dates as extracted), `custom_icon`, and a top-level `format: 2`. `starmax index` groups by content but shows types and dates.

## Acceptance
Manifest entries for typed files carry their codes; dates survive a refresh.

Depends on #03 (refresh).
