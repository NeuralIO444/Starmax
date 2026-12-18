#!/usr/bin/env python3
"""Find and carve HFS volumes inside a whole-disc image.

impluse can't read a whole-CD image, only a raw image of one HFS volume, so the
whole-disc master gets each Apple_HFS partition copied out to its own image.

  apm.py list IMAGE               one line per HFS volume: INDEX<TAB>NAME<TAB>OFFSET<TAB>LENGTH
  apm.py carve IMAGE INDEX OUT    copy that volume to OUT

A bare volume (no partition map) is listed as index 0 covering the whole image.
CD partition maps disagree on block units (the map header usually says 2048, but
some discs space entries at 512), so both are tried and a volume is accepted only
where an HFS ('BD') or HFS+ ('H+') signature sits at volume offset 1024.
Exit 3 means no HFS volume was found.
"""
import struct, sys

SIGS = (b"BD", b"H+", b"HX")

def has_sig(f, off):
    f.seek(off + 1024)
    return f.read(2) in SIGS

def entries(f, spacing):
    f.seek(spacing)
    e = f.read(512)
    if e[:2] != b"PM":
        return None
    count = struct.unpack_from(">I", e, 4)[0]
    out = []
    for i in range(1, min(count, 256) + 1):
        f.seek(i * spacing)
        e = f.read(512)
        if e[:2] != b"PM":
            break
        start, length = struct.unpack_from(">II", e, 8)
        name = e[16:48].split(b"\0")[0].decode("mac_roman", "replace")
        typ = e[48:80].split(b"\0")[0].decode("ascii", "replace")
        out.append((name, typ, start, length))
    return out

def volumes(path):
    with open(path, "rb") as f:
        head = f.read(4)
        if head[:2] != b"ER":
            return [("", 0, None)] if has_sig(f, 0) else []
        blk = struct.unpack_from(">H", head, 2)[0] or 512
        for spacing in dict.fromkeys((blk, 512, 2048)):
            ents = entries(f, spacing)
            if not ents:
                continue
            found = []
            for name, typ, start, length in ents:
                if not typ.startswith("Apple_HFS"):
                    continue
                for unit in dict.fromkeys((spacing, blk, 512)):
                    if has_sig(f, start * unit):
                        found.append((name, start * unit, length * unit)); break
            if found:
                return found
    return []

def main(a):
    cmd, img = a[0], a[1]
    vols = volumes(img)
    if not vols:
        print(f"No HFS volume found in {img}", file=sys.stderr); return 3
    if cmd == "list":
        for i, (name, off, length) in enumerate(vols):
            print(f"{i}\t{name}\t{off}\t{'' if length is None else length}")
        return 0
    if cmd == "carve":
        name, off, length = vols[int(a[2])]
        with open(img, "rb") as src, open(a[3], "wb") as dst:
            src.seek(off)
            left = length
            while left is None or left > 0:
                chunk = src.read(1 << 20 if left is None else min(1 << 20, left))
                if not chunk:
                    break
                dst.write(chunk)
                if left is not None:
                    left -= len(chunk)
        return 0
    print(__doc__, file=sys.stderr); return 1

if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
