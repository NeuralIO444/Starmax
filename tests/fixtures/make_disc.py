#!/usr/bin/env python3
"""Build test disc images for Starmax.

A volume is a 2048-byte fake HFS header ('BD' at offset 1024, like a real HFS
MDB signature) followed by a tar of the volume tree. The test impluse stub reads that.

  make_disc.py bare OUT DIR             single bare volume (no partition map)
  make_disc.py apm OUT DIR [DIR ...]    Apple partition map, one Apple_HFS per DIR
      --entry-spacing 512|2048          where map entries sit (default 2048, like
                                        the Linux kernel's reading of CD maps)
Each DIR's basename becomes the volume name.
"""
import io, os, struct, sys, tarfile

def volume(d):
    buf = io.BytesIO()
    with tarfile.open(fileobj=buf, mode="w", format=tarfile.GNU_FORMAT) as t:
        t.add(d, arcname=os.path.basename(os.path.normpath(d)))
    hdr = bytearray(2048); hdr[1024:1026] = b"BD"
    data = bytes(hdr) + buf.getvalue()
    return data + b"\0" * (-len(data) % 2048)

def apm(vols, spacing):
    B = 2048
    entries = [("Apple", "Apple_partition_map", None)] + [
        (os.path.basename(os.path.normpath(d)), "Apple_HFS", volume(d)) for d in vols]
    n = len(entries)
    map_bytes = (1 + n) * spacing
    cursor = -(-map_bytes // B) * B          # first data byte, block aligned
    unit = spacing
    layout = []
    for name, typ, data in entries:
        if data is None:
            layout.append((name, typ, 1, n)); continue
        layout.append((name, typ, cursor // unit, len(data) // unit))
        cursor += len(data)
    img = bytearray(cursor)
    struct.pack_into(">2sHI", img, 0, b"ER", B, cursor // B)
    for i, (name, typ, start, count) in enumerate(layout, 1):
        off = i * spacing
        struct.pack_into(">2sHIII32s32s", img, off, b"PM", 0, n, start, count,
                         name.encode(), typ.encode())
    for (name, typ, start, count), (_, _, data) in zip(layout, entries):
        if data is not None:
            img[start * unit:start * unit + len(data)] = data
    return bytes(img)

def main(a):
    spacing = 2048
    if "--entry-spacing" in a:
        i = a.index("--entry-spacing"); spacing = int(a[i + 1]); del a[i:i + 2]
    kind, out, dirs = a[0], a[1], a[2:]
    data = volume(dirs[0]) if kind == "bare" else apm(dirs, spacing)
    with open(out, "wb") as f: f.write(data)

if __name__ == "__main__":
    main(sys.argv[1:])
