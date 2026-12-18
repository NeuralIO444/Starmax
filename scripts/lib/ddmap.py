#!/usr/bin/env python3
"""Summarise a GNU ddrescue map file.

  ddmap.py MAPFILE [IMAGE_SIZE]   prints: complete|incomplete <unreadable_bytes> <total_bytes>

Everything not marked '+' (finished) counts as unreadable: '-' bad sector,
'*' non-trimmed, '/' non-scraped, '?' never tried. With IMAGE_SIZE, bytes the map doesn't cover also count:
ddrescue trims the map to the source's size, so a second drive that reports a
shorter disc would otherwise make an unfinished tail look complete.
"""
import sys

def summarise(path):
    bad = total = 0
    seen_status = False
    with open(path) as f:
        for line in f:
            line = line.strip()
            if not line or line.startswith("#"):
                continue
            parts = line.split()
            if not seen_status:          # first data line is the current-position line
                seen_status = True
                continue
            pos, size, status = int(parts[0], 0), int(parts[1], 0), parts[2]
            total += size
            if status != "+":
                bad += size
    return bad, total

if __name__ == "__main__":
    bad, total = summarise(sys.argv[1])
    if len(sys.argv) > 2 and int(sys.argv[2]) > total:
        bad += int(sys.argv[2]) - total
        total = int(sys.argv[2])
    print(f"{'complete' if bad == 0 else 'incomplete'} {bad} {total}")
