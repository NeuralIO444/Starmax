---
title: "Record type, creator and original dates in the manifest"
labels: enhancement,manifest
---

## Proposal
Manifest format 2 adds per file: `type`, `creator`, `created`, `modified` (HFS dates as extracted), `custom_icon`, and a top-level `format: 2`. `starmax index` groups by content but shows types and dates.

## Acceptance
Manifest entries for typed files carry their codes; dates survive a refresh.

Depends on #01 (type codes) and #03 (refresh).
