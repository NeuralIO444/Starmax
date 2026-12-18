---
title: "Pre-flight free-space check and archive lock"
labels: hardening,rip,rescue
---

## Problem
A rip needs about twice the disc size (master + carved volume). Two rips into the same archive can collide on names and maps.

## Proposal
- Before imaging: require free space of at least 2 x disc size (from `diskutil info`), else stop with the numbers.
- Lock with `mkdir "$STARMAX_IMAGES/.lock"` (atomic, bash 3.2 safe) holding the PID; stale locks (dead PID) are cleared.

## Acceptance
Low-space and concurrent runs stop with a clear message; a stale lock is recovered.

## Tests
bats with a fake `df`/`diskutil info` and a pre-made lock.
