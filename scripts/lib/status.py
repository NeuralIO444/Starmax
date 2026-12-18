#!/usr/bin/env python3
"""One-screen summary of the archive: every disc image and every rescue.

  status.py IMAGES_DIR OUT_DIR
"""
import json, os, sys, time
from pathlib import Path

def load(p, default=None):
    try:
        return json.load(open(p))
    except (OSError, ValueError):
        return default

def mb(n):
    return f"{n / 1048576:.0f} MB"

def main(images, out):
    images, out = Path(images), Path(out)
    print(f"Images — {images}")
    isos = sorted(images.glob("*.iso")) if images.is_dir() else []
    if not isos:
        print("  (none)")
    attention = []
    for iso in isos:
        st = iso.with_name(iso.name + ".status")
        status = st.read_text().strip() if st.exists() else "no status (ripped before status files)"
        sha = "sha256 ✓" if iso.with_name(iso.name + ".sha256").exists() else "no sha256"
        print(f"  {iso.stem:<36} {mb(iso.stat().st_size):>8}  {sha:<9}  {status}")
        if status.startswith("incomplete"):
            attention.append(f'{iso.stem}: incomplete rip — starmax rip --resume-with /dev/diskN "{iso.stem}"')
    for w in sorted(images.glob(".work-*")) if images.is_dir() else []:
        age_h = (time.time() - w.stat().st_mtime) / 3600
        if age_h > 1:
            attention.append(f"{w}: leftover temp images from an interrupted rip ({age_h:.0f} h old) — safe to delete")

    print(f"\nRescues — {out}")
    rows = 0
    for d in sorted(p for p in out.iterdir() if p.is_dir()) if out.is_dir() else []:
        if not (d / "keepers").is_dir() and not (d / "state.json").exists():
            continue
        rows += 1
        keep_n = sum(len(f) for _, _, f in os.walk(d / "keepers"))
        fonts = load(d / "fonts.json", {}) or {}
        recovered = sum(1 for f in fonts.get("fonts", []) if f.get("recovered"))
        ver = load(d / "verification.json", {}) or {}
        state = load(d / "state.json", {}) or {}
        when = time.strftime("%Y-%m-%d", time.localtime(state["completed"])) if state.get("completed") else "-"
        ok = "✓" if ver.get("ok") else ("?" if not ver else "MISMATCH")
        modern = "modern" if (d / "modern").is_dir() else ""
        manifest = load(d / "keepers.manifest.json", {}) or {}
        old = "" if manifest.get("format", 1) >= 2 else "  (manifest v1)"
        print(f"  {d.name:<36} {keep_n:>6} keepers  fonts {recovered}/{fonts.get('count', 0)}  "
              f"verified {ok:<8} {modern:<6} {when}{old}")
        if ver and not ver.get("ok"):
            attention.append(f"{d.name}: file count mismatch, see {d / 'verification.json'}")
    if not rows:
        print("  (none)")
    if attention:
        print("\nNeeds attention:")
        for a in attention:
            print(f"  - {a}")
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1], sys.argv[2]))
