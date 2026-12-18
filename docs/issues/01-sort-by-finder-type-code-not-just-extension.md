---
title: "Sort by Finder type code, not just extension"
labels: enhancement,rescue,priority:high
---

## Problem
Rescue's heuristics and reports match file extensions (`.qxd`, `.suit`). OS 9 files rarely have extensions, so QuarkXPress documents (type `XDOC`) and font suitcases (`FFIL`) without them land in `_review/` instead of `keepers/`.

## Proposal
- Read the 32-byte `com.apple.FinderInfo` xattr through libc (no subprocess per file).
- Classify by type code first, extension second: Quark `XDOC/XTMP/XPRJ`, fonts `FFIL/LWFN/tfil/sfnt/FONT`, images `PICT/JPEG/TIFF/GIFf/8BPS/EPSF`.
- Use it for rescue heuristics, `--convert-fonts` candidates, the loot report and `--export-modern` categories.

## Acceptance
- An extensionless file with type `XDOC` puts its folder in `keepers/`.
- An extensionless `FFIL` file with a resource fork is converted by `--convert-fonts`.
- Classification of a 10k-file extract takes under 5 s.

## Tests
macOS CI: create files with `xattr -wx com.apple.FinderInfo` and no extension; assert sorting and conversion.

Status: in progress on `fold/engineering-tui` (`scripts/lib/macmeta.py`).
