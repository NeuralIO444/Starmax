#!/usr/bin/env python3
"""Classic Mac metadata: Finder type/creator codes, custom icons, resource forks.

OS 9 files rarely have extensions; the Finder type code says what they are
(XDOC = QuarkXPress document, FFIL = font suitcase, PICT, ...). This reads the
com.apple.FinderInfo extended attribute directly through libc (no subprocess per
file), so it stays fast on discs with thousands of files. On systems without it,
type codes are simply empty and extensions are used.

  macmeta.py counts DIR            JSON: qxd / fonts / images found under DIR
  macmeta.py types DIR OUT.json    type, creator, resource fork size per file
  macmeta.py strip-icons DIR       clear custom-icon flags and delete "Icon\\r"
                                   files under DIR (only ever run on modern/ copies)
"""
import ctypes, ctypes.util, json, os, sys
from pathlib import Path

QXD_TYPES = {"XDOC", "XTMP", "XPRJ", "XPRT"}
QXD_EXTS = {".qxd", ".qxt", ".qxp"}
FONT_TYPES = {"FFIL", "LWFN", "tfil", "sfnt", "FONT"}
FONT_EXTS = {".suit", ".dfont", ".bmap", ".ttf", ".otf", ".pfb", ".ffil"}
IMAGE_TYPES = {"PICT", "JPEG", "TIFF", "GIFf", "8BPS", "EPSF", "PNGf", "BMPf"}
IMAGE_EXTS = {".jpg", ".jpeg", ".gif", ".pict", ".pct", ".tif", ".tiff", ".png", ".psd", ".eps", ".bmp"}
CUSTOM_ICON = 0x0400            # kHasCustomIcon in the Finder flags (FinderInfo bytes 8-9)
ICON_FILE = "Icon\r"            # folder custom icons live in a file with this exact name

_libc = None
if sys.platform == "darwin":
    _libc = ctypes.CDLL(ctypes.util.find_library("c"), use_errno=True)
    _libc.getxattr.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p,
                               ctypes.c_size_t, ctypes.c_uint32, ctypes.c_int]
    _libc.getxattr.restype = ctypes.c_ssize_t
    _libc.setxattr.argtypes = [ctypes.c_char_p, ctypes.c_char_p, ctypes.c_void_p,
                               ctypes.c_size_t, ctypes.c_uint32, ctypes.c_int]
    _libc.setxattr.restype = ctypes.c_int
XATTR_NOFOLLOW = 0x0001
NAME = b"com.apple.FinderInfo"

def finder_info(path):
    """The 32-byte FinderInfo, or None."""
    p = os.fsencode(str(path))
    if _libc is not None:
        buf = ctypes.create_string_buffer(32)
        n = _libc.getxattr(p, NAME, buf, 32, 0, XATTR_NOFOLLOW)
        return buf.raw[:n] if n >= 8 else None
    try:  # Linux test hook: user.com.apple.FinderInfo
        v = os.getxattr(p, b"user." + NAME, follow_symlinks=False)
        return v if len(v) >= 8 else None
    except (OSError, AttributeError):
        return None

def set_finder_info(path, data):
    p = os.fsencode(str(path))
    if _libc is not None:
        return _libc.setxattr(p, NAME, data, len(data), 0, XATTR_NOFOLLOW) == 0
    try:
        os.setxattr(p, b"user." + NAME, data, follow_symlinks=False)
        return True
    except (OSError, AttributeError):
        return False

def type_creator(path):
    fi = finder_info(path)
    if not fi:
        return "", ""
    dec = lambda b: b.decode("mac_roman") if b.strip(b"\0") else ""
    return dec(fi[0:4]), dec(fi[4:8])

def rsrc_size(path):
    try:
        return os.path.getsize(str(path) + "/..namedfork/rsrc")
    except OSError:
        return 0

def category(path, ftype=None):
    """fonts | qxd | images | other — by type code first, then extension."""
    if ftype is None:
        ftype, _ = type_creator(path)
    ext = Path(path).suffix.lower()
    if ftype in FONT_TYPES or ext in FONT_EXTS:
        return "fonts"
    if ftype in QXD_TYPES or ext in QXD_EXTS:
        return "qxd"
    if ftype in IMAGE_TYPES or ext in IMAGE_EXTS:
        return "images"
    return "other"

def walk_files(root):
    root = Path(root)
    if root.is_file():
        yield root
        return
    for dirpath, dirs, files in os.walk(root):
        for fn in files:
            if fn.startswith("._") or fn == ".DS_Store":
                continue
            yield Path(dirpath) / fn

def counts(root):
    c = {"qxd": 0, "fonts": 0, "images": 0}
    for p in walk_files(root):
        cat = category(p)
        if cat in c:
            c[cat] += 1
    return c

def types(root, out):
    root = Path(root)
    rows = []
    for p in walk_files(root):
        t, cr = type_creator(p)
        fi = finder_info(p)
        flags = int.from_bytes(fi[8:10], "big") if fi and len(fi) >= 10 else 0
        rows.append({"path": str(p.relative_to(root)), "type": t, "creator": cr,
                     "category": category(p, t), "rsrc_size": rsrc_size(p),
                     "custom_icon": bool(flags & CUSTOM_ICON)})
    with open(out, "w") as f:
        json.dump({"files": rows}, f, indent=2)
    typed = sum(1 for r in rows if r["type"])
    print(f"types.json: {len(rows)} files, {typed} with Finder type codes")

def strip_icons(root):
    cleared = removed = 0
    for dirpath, dirs, files in os.walk(root):
        for name in dirs + files:
            p = Path(dirpath) / name
            if name == ICON_FILE and p.is_file():
                p.unlink(); removed += 1; continue
            fi = finder_info(p)
            if fi and len(fi) >= 10:
                flags = int.from_bytes(fi[8:10], "big")
                if flags & CUSTOM_ICON:
                    new = bytearray(fi); new[8:10] = (flags & ~CUSTOM_ICON).to_bytes(2, "big")
                    if set_finder_info(p, bytes(new)):
                        cleared += 1
    print(f"strip-icons: {cleared} custom-icon flags cleared, {removed} Icon files removed")

if __name__ == "__main__":
    cmd = sys.argv[1] if len(sys.argv) > 1 else ""
    if cmd == "counts":
        print(json.dumps(counts(sys.argv[2])))
    elif cmd == "types":
        types(sys.argv[2], sys.argv[3])
    elif cmd == "strip-icons":
        strip_icons(sys.argv[2])
    else:
        print(__doc__, file=sys.stderr); sys.exit(1)
