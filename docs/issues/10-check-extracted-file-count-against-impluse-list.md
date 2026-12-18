---
title: "Check extracted file count against impluse list"
labels: hardening,rip
---

## Problem
Extraction reports a file count but never compares it to what the volume holds, so partial extracts look fine.

## Proposal
Count files from a recursive listing of each volume and compare with files written. Record both in `.status` and print `extract: 1,204/1,210 files (6 missing, see <err>.json)`.

## Acceptance
A stub volume where one item fails shows the shortfall and the missing names.
