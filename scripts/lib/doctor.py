#!/usr/bin/env python3
"""starmax doctor — check that everything Starmax uses is installed, and say how to fix what isn't.

  doctor.py            print the checklist; exit 1 if something needed for ripping is missing
"""
import os, shutil, subprocess, sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
WIKI = "https://github.com/NeuralIO444/Starmax/wiki/How-to-Rip-a-CD"

# (name, how to find it, needed for, how to fix, required?)
def checks():
    impluse = shutil.which("impluse") or shutil.which("impluse-hfs")
    rich = True
    try:
        import rich  # noqa: F401
    except ImportError:
        rich = False
    yield ("impluse-hfs", impluse, "reading HFS discs",
           f"build it once — steps at {WIKI}", True)
    yield ("ddrescue", shutil.which("ddrescue"), "tracking and re-reading bad sectors",
           "brew install ddrescue", False)
    yield ("fondu", shutil.which("fondu"), "converting font suitcases",
           f"{REPO}/scripts/install-fondu.sh", False)
    yield ("unar", shutil.which("unar"), "unpacking StuffIt archives",
           "brew install unar", False)
    yield ("rich", rich, "the full-colour wizard",
           "pip3 install rich", False)
    yield ("ffmpeg", shutil.which("ffmpeg") or shutil.which("qlmanage"), "movie previews",
           "brew install ffmpeg", False)

def results():
    out = []
    for name, found, purpose, fix, required in checks():
        out.append({"name": name, "ok": bool(found), "purpose": purpose, "fix": fix, "required": required})
    return out

def report(rows, stream=sys.stdout):
    for r in rows:
        if r["ok"]:
            print(f"  ✓ {r['name']:<12} {r['purpose']}", file=stream)
        else:
            mark = "✗" if r["required"] else "·"
            need = "needed for" if r["required"] else "optional, for"
            print(f"  {mark} {r['name']:<12} not found ({need} {r['purpose']})", file=stream)
            print(f"    {'':<12} to add it: {r['fix']}", file=stream)

def main():
    print("Checking what Starmax uses…\n")
    rows = results()
    report(rows)
    missing = [r for r in rows if r["required"] and not r["ok"]]
    optional = [r for r in rows if not r["required"] and not r["ok"]]
    print()
    if missing:
        print("Ripping needs the item marked ✗. Everything else works without it.")
        return 1
    if optional:
        print("You're ready to go. The items marked · are optional extras.")
    else:
        print("Everything's in place. You're ready to go.")
    return 0

if __name__ == "__main__":
    sys.exit(main())
