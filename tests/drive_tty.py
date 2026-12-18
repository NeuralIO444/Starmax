#!/usr/bin/env python3
"""Run a command in a pseudo-terminal, answering its prompts one line at a time.

  drive_tty.py "answer1|answer2|…" cmd args…

Each answer is sent when the program next waits for input (a prompt ending in ']', '?',
')' or ':'). Prints everything the program wrote. Exit status is the program's.
"""
import os, pty, select, sys, time

answers = sys.argv[1].split("|") if sys.argv[1] else []
pid, fd = pty.fork()
if pid == 0:
    os.execvp(sys.argv[2], sys.argv[2:])
out, buf, deadline = b"", b"", time.time() + 120
while time.time() < deadline:
    r, _, _ = select.select([fd], [], [], 0.3)
    if r:
        try:
            chunk = os.read(fd, 4096)
        except OSError:
            break
        if not chunk:
            break
        out += chunk; buf += chunk
        continue
    tail = buf.rstrip()[-1:]
    if answers and tail in (b"]", b"?", b")", b":"):
        os.write(fd, (answers.pop(0) + "\n").encode()); buf = b""
_, status = os.waitpid(pid, 0)
sys.stdout.write(out.decode("utf-8", "replace").replace("\r", ""))
sys.exit(os.waitstatus_to_exitcode(status))
