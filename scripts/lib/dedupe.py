#!/usr/bin/env python3
"""Index every rescued disc and report files that appear more than once.

  dedupe.py OUT_DIR

Reads OUT_DIR/*/keepers.manifest.json (written by rescue-cd.sh --go) and writes:
  OUT_DIR/archive-index.json       every distinct file -> where it appears
  OUT_DIR/archive-duplicates.md    duplicate groups, biggest redundancy first

Two files are the same only when both forks match (data sha256 and resource fork
sha256), so classic files that differ only in their resource fork stay apart.
Empty files (no data, no resource fork) are left out. Nothing is moved or deleted.
"""
import json, sys, time
from pathlib import Path

def human(n):
    for unit in ("B", "KB", "MB", "GB"):
        if n < 1024 or unit == "GB":
            return f"{n:.0f} {unit}" if unit == "B" else f"{n:.1f} {unit}"
        n /= 1024

def main(out):
    out = Path(out)
    manifests = sorted(out.glob("*/keepers.manifest.json"))
    groups = {}
    files = 0
    for m in manifests:
        disc = m.parent.name
        for e in json.load(open(m))["files"]:
            size = e.get("size", 0) + e.get("rsrc_size", 0)
            if size == 0:
                continue
            files += 1
            key = f'{e["sha256"]}:{e.get("rsrc_sha256", "")}'
            g = groups.setdefault(key, {"size": size, "copies": []})
            g["copies"].append({"disc": disc, "path": e["path"]})

    dups = [g for g in groups.values() if len(g["copies"]) > 1]
    dups.sort(key=lambda g: g["size"] * (len(g["copies"]) - 1), reverse=True)
    redundant = sum(g["size"] * (len(g["copies"]) - 1) for g in dups)

    index = {"generated": int(time.time()), "discs": [m.parent.name for m in manifests],
             "files": files, "unique": len(groups), "duplicate_groups": len(dups),
             "redundant_bytes": redundant, "entries": groups}
    with open(out / "archive-index.json", "w") as f:
        json.dump(index, f, indent=2)

    lines = [f"# Duplicate report — {len(manifests)} discs", "",
             f"{files} files, {len(groups)} unique, {len(dups)} duplicated, "
             f"{human(redundant)} redundant.", "",
             "Same data fork and same resource fork. Nothing has been moved or deleted.", ""]
    for g in dups:
        discs = sorted({c["disc"] for c in g["copies"]})
        where = "across discs" if len(discs) > 1 else "within one disc"
        lines.append(f"## {Path(g['copies'][0]['path']).name} — {human(g['size'])} × {len(g['copies'])} ({where})")
        lines += [f"- {c['disc']}: {c['path']}" for c in g["copies"]]
        lines.append("")
    with open(out / "archive-duplicates.md", "w") as f:
        f.write("\n".join(lines))

    print(f"{len(manifests)} discs, {files} files, {len(groups)} unique, "
          f"{len(dups)} duplicated, {human(redundant)} redundant")
    print(f"Index: {out / 'archive-index.json'}")
    print(f"Report: {out / 'archive-duplicates.md'}")
    return 0

if __name__ == "__main__":
    sys.exit(main(sys.argv[1]))
