#!/usr/bin/env python3
"""Build modern/ — copies of keepers that today's apps can open.

  modern.py export KEEP MODERN [--sanitize] [--quick-view] [--strip-icons]

Everything here is a copy; keepers/ is never touched.
  modern/fonts   TrueType/OpenType/PostScript fonts, including anything fondu
                 recovered into keepers/fonts-converted/ (raw suitcases stay in keepers)
  modern/qxd     QuarkXPress documents
  modern/images  images
  modern/other   everything else
  modern/previews  (--quick-view) PNG of each PICT, a poster frame of each movie

Files without an extension get one from their Finder type (XDOC -> .qxd, PICT -> .pict).
--sanitize also makes names safe for any filesystem or cloud service.
Copies never carry classic custom icons; --strip-icons also clears any that remain.
Names never collide: a second "Logo.pict" becomes "Logo-2.pict".
"""
import json, os, re, shutil, subprocess, sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import macmeta  # noqa: E402

TYPE_EXT = {"XDOC": ".qxd", "XTMP": ".qxt", "XPRJ": ".qxp", "PICT": ".pict", "JPEG": ".jpg",
            "TIFF": ".tif", "GIFf": ".gif", "8BPS": ".psd", "EPSF": ".eps", "PNGf": ".png",
            "BMPf": ".bmp", "MooV": ".mov", "TEXT": ".txt", "PDF ": ".pdf", "sfnt": ".ttf",
            "LWFN": ".pfb"}
MOVIE_EXTS = {".mov", ".mp4", ".avi", ".mpg", ".mpeg"}
USABLE_FONT_EXTS = {".ttf", ".otf", ".pfb", ".dfont", ".bdf", ".afm"}
SKIP_NAMES = {".DS_Store", macmeta.ICON_FILE}

def safe_name(name, sanitize):
    if not sanitize:
        return name.replace("/", ":")  # HFS allowed '/', POSIX doesn't
    stem, ext = os.path.splitext(name)
    stem = re.sub(r"[^A-Za-z0-9._ -]", "_", stem).strip(" .") or "untitled"
    ext = re.sub(r"[^A-Za-z0-9.]", "", ext)
    return stem[:150] + ext[:10]

def unique(dest_dir, name):
    stem, ext = os.path.splitext(name)
    cand, n = name, 1
    while (dest_dir / cand).exists():
        n += 1
        cand = f"{stem}-{n}{ext}"
    return dest_dir / cand

def copy_one(src, dest_dir, name, sanitize):
    dest_dir.mkdir(parents=True, exist_ok=True)
    dest = unique(dest_dir, safe_name(name, sanitize))
    shutil.copy2(src, dest)
    return dest

def export(keep, modern, sanitize, quick_view, strip_icons):
    keep, modern = Path(keep), Path(modern)
    stats = {"fonts": 0, "qxd": 0, "images": 0, "other": 0, "previews": 0,
             "preview_failures": [], "skipped_suitcases": 0}
    converted = keep / "fonts-converted"
    for p in macmeta.walk_files(keep):
        if p.name in SKIP_NAMES:
            continue
        if converted in p.parents:
            copy_one(p, modern / "fonts", p.name, sanitize); stats["fonts"] += 1
            continue
        ftype, _ = macmeta.type_creator(p)
        cat = macmeta.category(p, ftype)
        name = p.name
        if not Path(name).suffix and ftype in TYPE_EXT:
            name += TYPE_EXT[ftype]
        if cat == "fonts" and (p.stat().st_size == 0 or Path(name).suffix.lower() not in USABLE_FONT_EXTS):
            stats["skipped_suitcases"] += 1          # resource-fork suitcase: use --convert-fonts
            continue
        dest = copy_one(p, modern / cat, name, sanitize)
        stats[cat] += 1
        if quick_view:
            preview(dest, modern / "previews", stats)
    if strip_icons:
        macmeta.strip_icons(modern)
    print(json.dumps(stats))
    if stats["skipped_suitcases"] and not converted.exists():
        print(f"{stats['skipped_suitcases']} font suitcases need --convert-fonts to appear in modern/fonts")
    return 0

def preview(path, out_dir, stats):
    ext = path.suffix.lower()
    out_dir.mkdir(parents=True, exist_ok=True)
    if ext in (".pict", ".pct"):
        out = unique(out_dir, path.stem + ".png")
        r = subprocess.run(["sips", "-s", "format", "png", str(path), "--out", str(out)],
                           capture_output=True, text=True)
        ok = r.returncode == 0 and out.exists() and out.stat().st_size > 0
    elif ext in MOVIE_EXTS:
        out = unique(out_dir, path.stem + ".jpg")
        if shutil.which("ffmpeg"):
            r = subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-ss", "1", "-i", str(path),
                                "-frames:v", "1", "-q:v", "2", str(out)], capture_output=True, text=True)
        elif shutil.which("qlmanage"):
            r = subprocess.run(["qlmanage", "-t", "-s", "512", "-o", str(out_dir), str(path)],
                               capture_output=True, text=True)
            ql = out_dir / (path.name + ".png")
            if ql.exists():
                out = out.with_suffix(".png"); ql.rename(out)
        else:
            stats["preview_failures"].append(f"{path.name}: no ffmpeg or qlmanage"); return
        ok = out.exists() and out.stat().st_size > 0
    else:
        return
    if ok:
        stats["previews"] += 1
    else:
        stats["preview_failures"].append(path.name)
        try:
            if out.exists() and out.stat().st_size == 0:
                out.unlink()
        except OSError:
            pass

if __name__ == "__main__":
    a = sys.argv[1:]
    if len(a) < 3 or a[0] != "export":
        print(__doc__, file=sys.stderr); sys.exit(1)
    sys.exit(export(a[1], a[2], "--sanitize" in a, "--quick-view" in a, "--strip-icons" in a))
