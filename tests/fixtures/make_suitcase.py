#!/usr/bin/env python3
"""Wrap a TrueType file in a classic Mac resource fork ('sfnt' + 'FOND' resources).

  make_suitcase.py FONT.ttf OUT.dfont [FAMILY]

The output is the bytes of a suitcase's resource fork. Used as-is it's a .dfont;
on macOS the tests also write it into a file's real resource fork.
"""
import struct, sys

def fond(family, font_id):
    # Minimal FOND: header + one font association entry (size 0 = outline, style 0)
    hdr = struct.pack(">HHHHHHHHH", 0, font_id, 0, 0, 0, 0, 0, 0, 0)  # flags,famID,first,last,ascent,descent,leading,widMax
    hdr += struct.pack(">IIIi", 0, 0, 0, 0)        # wTabOff, kernOff, styleOff (=0), and padding to properties
    hdr += b"\0" * (52 - len(hdr))                 # rest of the fixed 52-byte header
    assoc = struct.pack(">hHHh", 0, 0, 0, font_id)  # count-1, size, style, resource id
    return hdr + assoc

def resource_fork(resources):
    """resources: list of (type, id, name, data)"""
    data = b""
    refs = {}
    for typ, rid, name, payload in resources:
        refs.setdefault(typ, []).append((rid, name, len(data)))
        data += struct.pack(">I", len(payload)) + payload
    types = list(refs)
    type_list = struct.pack(">H", len(types) - 1)
    ref_lists = b""
    names = b""
    ref_off = 2 + 8 * len(types)
    entries = b""
    for typ in types:
        entries += typ.encode() + struct.pack(">HH", len(refs[typ]) - 1, ref_off + len(ref_lists))
        for rid, name, off in refs[typ]:
            name_off = 0xFFFF
            if name:
                name_off = len(names)
                names += bytes([len(name)]) + name.encode("mac_roman")
            ref_lists += struct.pack(">hHB", rid, name_off, 0) + off.to_bytes(3, "big") + b"\0\0\0\0"
    type_list += entries + ref_lists
    map_hdr_len = 16 + 4 + 2 + 2 + 2 + 2
    data_off = 256
    map_off = data_off + len(data)
    rmap = b"\0" * 16 + b"\0" * 4 + b"\0\0" + b"\0\0" + struct.pack(">HH", map_hdr_len, map_hdr_len + len(type_list))
    rmap += type_list + names
    header = struct.pack(">IIII", data_off, map_off, len(data), len(rmap))
    return header + b"\0" * (data_off - 16) + data + rmap

if __name__ == "__main__":
    ttf, out = sys.argv[1], sys.argv[2]
    family = sys.argv[3] if len(sys.argv) > 3 else "Starmax Test"
    font_id = 1024
    rf = resource_fork([("sfnt", font_id, family, open(ttf, "rb").read()),
                        ("FOND", font_id, family, fond(family, font_id))])
    open(out, "wb").write(rf)
