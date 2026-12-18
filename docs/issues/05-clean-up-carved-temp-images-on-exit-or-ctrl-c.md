---
title: "Clean up carved temp images on exit or Ctrl-C"
labels: bug,rip,hardening
---

## Problem
If a rip dies after carving, `~/cd-archive/.work-<timestamp>/` keeps up to one disc's worth of copied volumes.

## Proposal
`trap cleanup EXIT INT TERM` in `rip-old-mac-cd.sh` removes `$WORK`. `starmax status` lists any stale `.work-*` folders older than a day.

## Acceptance
Killing a rip during extraction leaves no `.work-*` folder.

## Tests
bats: stub impluse sleeps; send SIGINT; assert cleanup.
