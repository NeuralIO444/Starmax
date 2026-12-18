#!/usr/bin/env python3
"""Convert classic Mac font suitcases in a keepers folder with fondu.

  fonts.py KEEPERS_DIR      writes KEEPERS_DIR/fonts-converted/<suitcase path>/...

A classic suitcase keeps its fonts in the resource fork, so for each candidate the
resource fork is copied to a temporary .dfont (a resource fork stored as a plain
file) and fondu unpacks that. Originals are never touched.

Candidates:
  * .dfont files (already a plain-file resource fork)
  * files with a resource fork whose Finder type is a font type (FFIL suitcase,
    LWFN PostScript outline, tfil, sfnt) or whose name ends .suit/.bmap/.ffil

Prints one line per suitcase and a JSON summary on the last line.
"""
import json, os, shutil, subprocess, sys, tempfile
from pathlib import Path

FONT_TYPES = {"FFIL", "LWFN", "tfil", "sfnt"}
FONT_EXTS = {".suit", ".bmap", ".ffil"}
OUT_NAME = "fonts-converted"

def resource_fork(p):
    try:
        return Path(str(p) + "/..namedfork/rsrc").read_bytes()
    except OSError:
        return b""

def finder_type(p):
    """Finder type code from the FinderInfo xattr (macOS); '' when unavailable."""
    try:
        r = subprocess.run(["xattr", "-px", "com.apple.FinderInfo", str(p)],
                           capture_output=True, text=True)
        if r.returncode == 0:
            return bytes.fromhex(r.stdout.replace(" ", "").replace("\n", ""))[:4].decode("mac_roman")
    except (OSError, ValueError):
        pass
    return ""

def candidates(keep):
    for root, dirs, files in os.walk(keep):
        dirs[:] = [d for d in dirs if d != OUT_NAME]
        for fn in files:
            p = Path(root) / fn
            ext = p.suffix.lower()
            if ext == ".dfont":
                yield p, p.read_bytes()
                continue
            rsrc = resource_fork(p)
            if rsrc and (ext in FONT_EXTS or finder_type(p) in FONT_TYPES):
                yield p, rsrc

def main(keep):
    keep = Path(keep)
    fondu = shutil.which("fondu")
    if not fondu:
        print("  fondu not found (scripts/install-fondu.sh builds it). Skipping font conversion.")
        print(json.dumps({"suitcases": 0, "outputs": 0, "skipped": "no fondu"}))
        return 0
    n_suit = n_out = 0
    failed = []
    for p, data in candidates(keep):
        n_suit += 1
        rel = p.relative_to(keep)
        out = keep / OUT_NAME / rel
        if out.exists():
            print(f"  skip (exists): {rel}")
            continue
        out.mkdir(parents=True)
        with tempfile.TemporaryDirectory() as td:
            src = Path(td) / "suitcase.dfont"
            src.write_bytes(data)
            r = subprocess.run([fondu, "-force", str(src)], cwd=out, capture_output=True, text=True)
        made = sorted(x.name for x in out.iterdir())
        if made:
            n_out += len(made)
            print(f"  converted: {rel} -> {', '.join(made)}")
        else:
            out.rmdir()
            failed.append(str(rel))
            print(f"  no fonts recovered: {rel} {r.stderr.strip()[:200]}")
    print(json.dumps({"suitcases": n_suit, "outputs": n_out, "failed": failed}))
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
