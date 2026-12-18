---
title: "Test --convert-pict and --extract-sit against real files"
labels: testing,rescue
---

## Problem
The test suite replaces `sips` with a stub and never runs `unar`. Recent macOS may have dropped PICT decoding from `sips`, so `--convert-pict` could be failing silently on your Mac.

## Proposal
- Commit a small real PICT fixture (v2, 32x32) and a small `.sit` fixture made on a classic Mac or with an emulator.
- macOS CI runs real `sips`; if `sips` can't read PICT, fall back to another converter (e.g. ImageMagick with a PICT delegate, or `qlmanage -t`) and report which one was used.
- Log a clear "PICT not supported by sips on this macOS" instead of a silent failure.

## Acceptance
- On macos-latest a real PICT produces a PNG, or the run says exactly why not.
- A real `.sit` extracts with `unar` in CI.

## Tests
New bats cases using the fixtures; no stubs for these two tools on macOS.
