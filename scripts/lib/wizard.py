#!/usr/bin/env python3
"""starmax wizard — guided rip + rescue of one disc.

  starmax wizard [--yes] [--dry-run] [--device /dev/diskN] [--name NAME] [--src DIR]

  --yes       no questions: use the remembered answers (or the defaults)
  --dry-run   show the commands, run nothing
  --device    disc to rip (otherwise the inserted HFS disc is found for you)
  --src DIR   skip ripping and rescue an extract that already exists

Answers are remembered in ~/.config/starmax/wizard.json. `pip install rich` for the
full-colour version; without it the wizard uses plain prompts.
"""
import argparse, json, os, re, shlex, subprocess, sys
from pathlib import Path

try:
    from rich.console import Console
    from rich.panel import Panel
    from rich.prompt import Confirm, Prompt
    from rich.table import Table
    RICH = sys.stdout.isatty()
except ImportError:
    RICH = False

ROOT = Path(__file__).resolve().parents[2]
STARMAX = str(ROOT / "bin" / "starmax")
CONFIG_DIR = Path.home() / ".config" / "starmax"   # same place as the config file (common.sh)
ANSWERS = CONFIG_DIR / "wizard.json"
LEGACY_ANSWERS = Path.home() / ".starmax-wizard.json"
console = Console() if RICH else None

BANNER = r"""
  ____ _____  _    ____  __  __    _    __  __
 / ___|_   _|/ \  |  _ \|  \/  |  / \   \ \/ /
 \___ \ | | / _ \ | |_) | |\/| | / _ \   \  /
  ___) || |/ ___ \|  _ <| |  | |/ ___ \  /  \
 |____/ |_/_/   \_\_| \_\_|  |_/_/   \_\/_/\_\
"""

# (key, question, explanation, default, rescue flag)
OPTIONS = [
    ("modern", "Make modern copies?", "copies in modern/fonts, qxd, images, other, with extensions added from Mac type codes", True, "--export-modern"),
    ("sanitize", "Safe file names on the copies?", "replaces characters that break on other systems; originals keep their names", True, "--sanitize"),
    ("fonts", "Convert font suitcases?", "unpacks classic suitcases into TTF/PFB with fondu", True, "--convert-fonts"),
    ("quick", "Quick-view previews?", "PNG of each PICT and a poster frame of each movie in modern/previews", True, "--quick-view"),
    ("strip", "Clear custom icons on the copies?", "copies show standard Finder icons; keepers are never changed", False, "--strip-icons"),
    ("pict", "PNG next to each PICT in keepers?", "side-by-side PNGs; the PICT originals stay", False, "--convert-pict"),
    ("sit", "Unpack StuffIt archives?", "needs unar (brew install unar)", True, "--extract-sit"),
    ("notify", "Notify when done?", "macOS notification", True, "--notify"),
]

def say(msg, style=""):
    if RICH:
        console.print(f"[{style}]{msg}[/]" if style else msg)
    else:
        print(msg)

def ask_bool(q, why, default, auto):
    if auto:
        return default
    if RICH:
        return Confirm.ask(f"{q} [dim]({why})[/]", default=default)
    a = input(f"{q} ({why}) [{'Y/n' if default else 'y/N'}]: ").strip().lower()
    return default if not a else a.startswith("y")

def ask_text(q, default, auto):
    if auto:
        return default
    if RICH:
        return Prompt.ask(q, default=default)
    return input(f"{q} [{default}]: ").strip() or default

def remembered():
    for p in (ANSWERS, LEGACY_ANSWERS):
        try:
            return json.loads(p.read_text())
        except (OSError, ValueError):
            continue
    return {}

def remember(ans):
    try:
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        ANSWERS.write_text(json.dumps(ans, indent=2))
    except OSError:
        pass

def optical_discs():
    """[(disk, [volume names])] for optical discs holding Apple_HFS volumes."""
    try:
        out = subprocess.run(["diskutil", "list"], capture_output=True, text=True).stdout
    except OSError:
        return []
    discs, disk, optical, vols = [], None, False, []
    def flush():
        if disk and optical and vols:
            discs.append((disk, vols[:]))
    for line in out.splitlines():
        m = re.match(r"^(/dev/disk\d+)", line)
        if m:
            flush(); disk, optical, vols = m.group(1), False, []; continue
        if re.search(r"(CD|DVD|BD)_partition_scheme", line):
            optical = True
        m = re.search(r"Apple_HFS\s+(.*?)\s{2,}[\d.]+\s+[KMGT]?B", line)
        if m:
            vols.append(m.group(1).strip())
    flush()
    return discs

def safe(name):
    return re.sub(r"[^A-Za-z0-9 ._-]", "", name).strip() or "Starmax-Rescue"

def run(cmd, dry):
    say("$ " + " ".join(shlex.quote(c) for c in cmd), "cyan")
    if dry:
        return 0
    return subprocess.run(cmd).returncode

def main(argv):
    ap = argparse.ArgumentParser(prog="starmax wizard", description=__doc__.split("\n")[0])
    ap.add_argument("--yes", action="store_true")
    ap.add_argument("--dry-run", action="store_true")
    ap.add_argument("--device")
    ap.add_argument("--name")
    ap.add_argument("--src")
    a = ap.parse_args(argv)
    auto = a.yes or not sys.stdin.isatty()
    last = remembered()

    if RICH:
        console.print(Panel(BANNER, title="[bold cyan]Starmax Rescue Wizard[/]", border_style="cyan",
                            subtitle="Insert disc. Rescue the past."))
    else:
        print(BANNER)

    device, vol_guess = a.device, None
    if not a.src and not device:
        discs = optical_discs()
        if not discs:
            say("No HFS disc found. Insert the disc, click Ignore if macOS asks, then run the wizard again.", "red")
            say("Or pass --device /dev/diskN, or --src FOLDER to rescue an existing extract.")
            return 1
        if len(discs) > 1 and auto:
            say("More than one HFS disc is inserted; pass --device.", "red")
            return 1
        if len(discs) == 1:
            device, vols = discs[0]
        else:
            for i, (d, v) in enumerate(discs, 1):
                say(f"  {i}) {d}  {', '.join(v)}")
            pick = int(ask_text("Which disc?", "1", False))
            device, vols = discs[max(1, min(pick, len(discs))) - 1]
        vol_guess = vols[0]
        say(f"Disc: {device}  ({', '.join(vols)})", "green")

    name = safe(a.name or ask_text("Archive name", vol_guess or last.get("name", "Starmax-Rescue"), auto))
    ans = {"name": name}
    do_rip = not a.src
    for key, q, why, default, _ in OPTIONS:
        ans[key] = ask_bool(q, why, last.get(key, default), auto)
    remember(ans)

    flags = [flag for key, _, _, _, flag in OPTIONS if ans[key]]
    ok = True
    images = Path(os.environ.get("STARMAX_IMAGES", Path.home() / "cd-archive"))
    if do_rip:
        if run([STARMAX, "rip", "--device", device, name], a.dry_run) != 0:
            ok = False
        extracts_file = images / f"{name}.extracts"
        if a.dry_run:
            sources = [f"<each volume listed in {extracts_file}>"]
        else:
            sources = [l for l in extracts_file.read_text().splitlines() if l.strip()] if extracts_file.exists() else []
            if not sources:
                say("The rip produced no extract folders; nothing to rescue.", "red")
                return 1
    else:
        sources = [a.src]

    out = Path(os.environ.get("STARMAX_OUT", Path.home() / "Desktop" / "CD-Archive"))
    rescued = []
    for src in sources:
        rname = name if len(sources) == 1 else f"{name} - {Path(src).name}"
        rescued.append(rname)
        if run([STARMAX, "rescue", "--src", src, "--name", rname, "--go"] + flags, a.dry_run) not in (0,):
            ok = False

    if a.dry_run:
        return 0
    lines = []
    if do_rip:
        st = images / f"{name}.iso.status"
        lines.append(f"Rip: {st.read_text().strip() if st.exists() else 'see log'}")
    for rname in rescued:
        d = out / rname
        keep_n = sum(len(f) for _, _, f in os.walk(d / "keepers"))
        try:
            ver = json.loads((d / "verification.json").read_text())
            verified = "verified" if ver.get("ok") else "COUNT MISMATCH"
        except (OSError, ValueError):
            verified = "not verified"
        lines.append(f"{rname}: {keep_n} keepers, {verified}, {d}")
    title = "Done" if ok else "Finished with errors"
    if RICH:
        console.print(Panel("\n".join(lines), title=f"[bold {'green' if ok else 'red'}]{title}[/]",
                            border_style="green" if ok else "red"))
    else:
        print(f"\n{title}\n" + "\n".join(lines))
    return 0 if ok else 1

if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        print("\nInterrupted.")
        sys.exit(130)
