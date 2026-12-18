#!/usr/bin/env python3
"""starmax wizard — a guided rescue of one old Mac disc.

  starmax wizard [--yes] [--dry-run] [--device /dev/diskN] [--name NAME] [--src DIR]

  --yes       no questions: use your saved choices (or the recommended ones)
  --dry-run   show what would run, run nothing
  --device    the disc to rip (normally found for you)
  --name      the archive name (normally the disc's own name)
  --src DIR   skip ripping and rescue a folder that's already been extracted

Your choices are saved in ~/.config/starmax/wizard.json and offered next time.
`pip3 install rich` for the full-colour version; it works fine without.
STARMAX_PLAIN=1 keeps it plain text (handy with a screen reader).
"""
import argparse, json, os, re, shlex, subprocess, sys
from pathlib import Path

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import doctor  # noqa: E402

APP = os.environ.get("STARMAX_APP") == "1"        # running inside Starmax.app (Platypus)
try:
    from rich.align import Align
    from rich.console import Console
    from rich.panel import Panel
    from rich.prompt import Confirm, Prompt
    RICH = sys.stdout.isatty() and not APP and os.environ.get("STARMAX_PLAIN") != "1"
except ImportError:
    RICH = False

ROOT = Path(__file__).resolve().parents[2]
STARMAX = str(ROOT / "bin" / "starmax")
CONFIG_DIR = Path.home() / ".config" / "starmax"   # same place as the config file (common.sh)
ANSWERS = CONFIG_DIR / "wizard.json"
LEGACY_ANSWERS = Path.home() / ".starmax-wizard.json"
IMAGES = Path(os.environ.get("STARMAX_IMAGES", Path.home() / "cd-archive"))
OUT = Path(os.environ.get("STARMAX_OUT", Path.home() / "Desktop" / "CD-Archive"))
LOGS = Path(os.environ.get("STARMAX_LOGS", IMAGES / "logs"))
EXTRACT_ROOT = Path(os.environ.get("STARMAX_EXTRACT_ROOT", Path.home() / "Desktop"))
console = Console(highlight=False) if RICH else None

BANNER = r"""
  ____ _____  _    ____  __  __    _    __  __
 / ___|_   _|/ \  |  _ \|  \/  |  / \   \ \/ /
 \___ \ | | / _ \ | |_) | |\/| | / _ \   \  /
  ___) || |/ ___ \|  _ <| |  | |/ ___ \  /  \
 |____/ |_/_/   \_\_| \_\_|  |_/_/   \_\/_/\_\
"""

# key, short label, plain explanation, recommended, rescue flag
OPTIONS = [
    ("modern",   "Modern copies",        "copies your current apps can open, sorted into fonts, Quark, images and other", True,  "--export-modern"),
    ("sanitize", "Tidy file names",      "on those copies only; your originals keep their names",                        True,  "--sanitize"),
    ("fonts",    "Convert fonts",        "turns classic font suitcases into fonts today's Macs can use",                 True,  "--convert-fonts"),
    ("quick",    "Previews",             "a picture of each old PICT image and movie, for quick browsing",               True,  "--quick-view"),
    ("strip",    "Plain icons",          "removes 90s custom icons from the copies (originals untouched)",               False, "--strip-icons"),
    ("pict",     "PNG beside each PICT", "keeps a PNG next to every PICT in the originals",                              False, "--convert-pict"),
    ("sit",      "Unpack StuffIt",       "opens .sit archives so you can see what's inside",                             True,  "--extract-sit"),
    ("notify",   "Notify me",            "a macOS notification when it's finished",                                      True,  "--notify"),
]

# ---------------------------------------------------------------- output helpers

def say(msg="", style=""):
    if RICH:
        console.print(f"[{style}]{msg}[/]" if style and msg else msg)
    else:
        print(msg, flush=True)

def step(n, total, title):
    say()
    say(f"Step {n} of {total} · {title}", "bold cyan")

def progress(pct):
    if APP:
        print(f"PROGRESS:{pct}", flush=True)

def alert(title, text):
    if APP:
        print(f"ALERT:{title}|{text}", flush=True)

def notify(title, text):
    if APP:
        print(f"NOTIFICATION:{title}|{text}", flush=True)

def ask_bool(question, default, auto):
    if auto:
        return default
    if RICH:
        return Confirm.ask(question, default=default)
    a = input(f"{question} [{'Y/n' if default else 'y/N'}] ").strip().lower()
    return default if not a else a.startswith("y")

def ask_text(question, default, auto):
    if auto:
        return default
    if RICH:
        return Prompt.ask(question, default=default)
    return input(f"{question} [{default}] ").strip() or default

# ---------------------------------------------------------------- state

def remembered():
    for p in (ANSWERS, LEGACY_ANSWERS):
        try:
            return json.loads(p.read_text()), True
        except (OSError, ValueError):
            continue
    return {}, False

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
    return re.sub(r"[^A-Za-z0-9 ._-]", "", name).strip() or "Starmax Rescue"

def free_name(name):
    """name, or 'name 2', 'name 3'… if a rip by that name already exists."""
    cand, n = name, 1
    while (IMAGES / f"{cand}.iso").exists():
        n += 1
        cand = f"{name} {n}"
    return cand

def run(cmd, dry):
    say("  $ " + " ".join(shlex.quote(c) for c in cmd), "dim")
    if dry:
        return 0
    return subprocess.run(cmd).returncode

def human_status(raw):
    parts = raw.split()
    if raw.startswith("complete"):
        return "complete, every sector was read"
    if raw.startswith("incomplete") and len(parts) >= 3:
        return f"incomplete, {int(parts[1]):,} of {int(parts[2]):,} bytes unreadable"
    return raw

def latest(pattern):
    files = sorted(LOGS.glob(pattern), key=lambda p: p.stat().st_mtime) if LOGS.is_dir() else []
    return files[-1] if files else None

# ---------------------------------------------------------------- the wizard

def find_disc(auto):
    while True:
        discs = optical_discs()
        if len(discs) == 1:
            return discs[0]
        if len(discs) > 1:
            if auto:
                say("There's more than one old Mac disc inserted, so I'll let you choose which one.", "yellow")
                say("Eject all but one, or pass the disc with --device /dev/diskN.")
                alert("Starmax", "More than one old Mac disc is inserted. Please eject all but one and try again.")
                return None
            say("I can see more than one old Mac disc:")
            for i, (d, v) in enumerate(discs, 1):
                say(f"  {i}) {', '.join(v)}  ({d})")
            pick = ask_text("Which one should I rescue?", "1", False)
            try:
                return discs[max(1, min(int(pick), len(discs))) - 1]
            except ValueError:
                return discs[0]
        say("I don't see an old Mac disc yet.", "yellow")
        say("  1. Put the disc in the drive.")
        say("  2. If macOS offers to initialize it, choose Ignore (never Initialize).")
        if auto:
            alert("Starmax", "No old Mac disc found. Insert the disc, choose Ignore if macOS asks to initialize it, then open Starmax again.")
            return None
        again = input("  3. Press Return to look again, or type q to stop. ").strip().lower()
        if again.startswith("q"):
            return None

def choose_options(last, has_saved, auto):
    chosen = {k: last.get(k, rec) for k, _, _, rec, _ in OPTIONS}
    if auto:
        return chosen
    say("Here's what I'll do with the files:" if has_saved else "Here's what I recommend doing with the files:")
    for k, label, why, _, _ in OPTIONS:
        say(f"  {'✓' if chosen[k] else '·'} {label}: {why}")
    if ask_bool("Use your saved choices?" if has_saved else "Use these recommended settings?", True, False):
        return chosen
    say("No problem, let's go through them one at a time.")
    return {k: ask_bool(f"  {label}? ({why})", chosen[k], False) for k, label, why, _, _ in OPTIONS}

def main(argv):
    ap = argparse.ArgumentParser(prog="starmax wizard", description="A guided rescue of one old Mac disc.")
    ap.add_argument("--yes", action="store_true", help="no questions: use saved or recommended choices")
    ap.add_argument("--dry-run", action="store_true", help="show what would run, run nothing")
    ap.add_argument("--device", help="the disc to rip (normally found for you)")
    ap.add_argument("--name", help="the archive name (normally the disc's own name)")
    ap.add_argument("--src", help="rescue an already-extracted folder instead of ripping")
    a = ap.parse_args(argv)
    auto = a.yes or APP or not sys.stdin.isatty()
    last, has_saved = remembered()
    total = 3 if a.src else 4

    if RICH:
        console.print(Panel(Align.center(BANNER.strip("\n")), title="[bold cyan]Starmax[/]",
                            border_style="cyan", subtitle="Insert disc. Rescue the past.", padding=(1, 2)))
    elif not APP:
        print(BANNER)
    say("Welcome! I'll help you rescue an old Mac disc: make a safe copy of it, pull out its files, "
        "and sort them so the good stuff is easy to find. The disc is never changed, and nothing is deleted.")
    progress(2)

    # 1. tools
    step(1, total, "Checking your tools")
    rows = doctor.results()
    needed = [r for r in rows if r["required"] and not r["ok"]]
    if needed and not a.src and not a.dry_run:
        doctor.report(needed)
        say("Starmax needs impluse-hfs to read old Mac discs, and it isn't installed yet.", "yellow")
        say(f"The setup steps are here: {doctor.WIKI}")
        alert("Starmax needs one more tool", "impluse-hfs isn't installed yet. Run `starmax doctor` in Terminal for the setup steps.")
        return 1
    extras = [r["name"] for r in rows if not r["ok"] and not r["required"]]
    say("Everything needed is in place." +
        (f" Optional extras not installed: {', '.join(extras)} (`starmax doctor` explains)." if extras else ""))

    # 2. disc / source
    device, vol_guess = a.device, None
    if a.src:
        step(2, total, "Your folder")
        if not Path(a.src).is_dir():
            say(f"I can't find the folder {a.src}. Could you check the path?", "yellow")
            alert("Starmax", f"Couldn't find the folder {a.src}.")
            return 1
        vol_guess = Path(a.src).name
        say(f"I'll sort {a.src}.")
    else:
        step(2, total, "Finding the disc")
        if not device:
            found = find_disc(auto)
            if not found:
                say("Stopped for now. Run the wizard again whenever the disc is ready.")
                return 1
            device, vols = found
            vol_guess = vols[0]
            say(f"Disc: {device}  ({', '.join(vols)})", "green")
        else:
            say(f"Disc: {device}", "green")
    progress(8)

    # 3. choices
    step(3, total, "A few choices")
    base = safe(a.name or vol_guess or last.get("name", "Starmax Rescue"))
    suggested = base if a.src else free_name(base)
    if suggested != base:
        say(f"You already have a rip called \"{base}\", so I'll suggest \"{suggested}\" to keep both.")
    name = safe(ask_text("What should I call this archive?", suggested, auto))
    if not a.src and (IMAGES / f"{name}.iso").exists():
        name = free_name(name)
        say(f"That name is taken, so I'll use \"{name}\" instead.")
    say(f"Archive name: {name}")
    ans = {"name": name, **choose_options(last, has_saved, auto)}
    if not a.dry_run:
        remember(ans)
    flags = [flag for key, _, _, _, flag in OPTIONS if ans[key]]

    say()
    say("Here's the plan:", "bold")
    if not a.src:
        say(f"  • Make a safe copy of the disc: {IMAGES / (name + '.iso')}")
        say(f"  • Pull out every file to {EXTRACT_ROOT / name}")
    say(f"  • Sort them into keepers, review and junk in {OUT}")
    for k, label, _, _, _ in OPTIONS:
        if ans[k]:
            say(f"  • {label}")
    if not a.src:
        say("Reading a disc needs administrator access, so your Mac may ask for your password.", "dim")
    if not ask_bool("Ready to start?", True, auto):
        say("All right, nothing was changed. Run the wizard again whenever you like.")
        return 0

    # 4. run
    ok = True
    problems = []        # (what failed, where the details are)
    step(total, total, "Rescuing")
    if not a.src:
        say("Making a safe copy of the disc. Old CDs can be slow, so this may take a while.")
        progress(10)
        if run([STARMAX, "rip", "--device", device, name], a.dry_run) != 0:
            ok = False
            problems.append(("Copying the disc", latest("rip-*.log")))
        progress(60)
        extracts = IMAGES / f"{name}.extracts"
        if a.dry_run:
            sources = [f"<each volume listed in {extracts}>"]
        else:
            sources = [l for l in extracts.read_text().splitlines() if l.strip()] if extracts.exists() else []
            if not sources:
                log = latest("rip-*.log")
                say("The copy didn't produce any files to sort, so I've stopped here.", "yellow")
                say(f"The details are in {log}" if log else "The rip log has the details.")
                alert("Starmax", "The disc copy didn't produce any files. The rip log has the details.")
                return 1
    else:
        sources = [a.src]

    start = 60 if not a.src else 10
    rescued = []
    for i, src in enumerate(sources):
        rname = name if len(sources) == 1 else f"{name} - {Path(src).name}"
        rescued.append(rname)
        say(f"Sorting {Path(src).name}…")
        if run([STARMAX, "rescue", "--src", src, "--name", rname, "--go"] + flags, a.dry_run) != 0:
            ok = False
            problems.append((f"Sorting {rname}", OUT / rname / "rescue.log"))
        progress(start + int((98 - start) * (i + 1) / len(sources)))

    if a.dry_run:
        say()
        say("That's the plan. Nothing was run because of --dry-run.")
        return 0

    # summary
    lines, attention = [], []
    if not a.src:
        st = IMAGES / f"{name}.iso.status"
        status = st.read_text().strip() if st.exists() else "unknown"
        lines.append(f"Disc copy: {human_status(status)}.")
        if not status.startswith("complete"):
            if status.startswith("incomplete"):
                attention.append("A few parts of the disc couldn't be read. Trying the other drive often helps:\n"
                                 f"    starmax rip --resume-with /dev/diskN \"{name}\"")
    for rname in rescued:
        d = OUT / rname
        keep_n = sum(len(f) for _, _, f in os.walk(d / "keepers"))
        try:
            verified = json.loads((d / "verification.json").read_text()).get("ok")
        except (OSError, ValueError):
            verified = None
        check = {True: "every file accounted for", False: "please check verification.json"}.get(verified, "not verified")
        lines.append(f"{rname}: {keep_n} files kept, {check}")
        if verified is False:
            attention.append(f"Some files in {rname} weren't accounted for. Nothing was deleted; verification.json has the counts.")
    for what, where in problems:
        attention.append(f"{what} didn't finish cleanly. The details are in {where}." if where
                         else f"{what} didn't finish cleanly; the logs have the details.")
    lines.append(f"Everything is in {OUT}")
    nxt = ["Look through _review/ for anything worth keeping.",
           "Move _junk/ to the Trash once you're happy.",
           "Keep the .iso: it's your master copy of the disc."]

    progress(100)
    title = "All done" if ok and not attention else "Done, with a couple of things to look at"
    body = "\n".join(lines + ([""] + attention if attention else []) + ["", "Next:"] + [f"  • {n}" for n in nxt])
    if RICH:
        good = ok and not attention
        console.print(Panel(body, title=f"[bold {'green' if good else 'yellow'}]{title}[/]",
                            border_style="green" if good else "yellow"))
    else:
        print(f"\n{title}\n\n{body}", flush=True)
    notify("Starmax", f"{name}: {title.lower()}")
    if not auto and sys.platform == "darwin" and rescued and ask_bool("Open the archive folder in Finder?", True, False):
        subprocess.run(["open", str(OUT / rescued[0]) if len(rescued) == 1 else str(OUT)])
    say("Thanks for rescuing a little piece of the past.")
    return 0 if ok else 1

if __name__ == "__main__":
    try:
        sys.exit(main(sys.argv[1:]))
    except KeyboardInterrupt:
        print("\nStopped. Nothing was deleted, and you can run the wizard again any time.")
        sys.exit(130)
    except EOFError:
        print("\nStopped (no more input). Nothing was deleted.")
        sys.exit(1)
