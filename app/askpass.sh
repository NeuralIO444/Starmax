#!/bin/bash
# askpass.sh — sudo -A calls this to get the password through a macOS dialog.
# Prints the password on stdout (that's how sudo's askpass works); cancelling exits non-zero.
exec osascript \
  -e 'set prompt to "Starmax needs your Mac password to read the disc. It only reads; nothing on the disc is changed."' \
  -e 'text returned of (display dialog prompt default answer "" with hidden answer with title "Starmax" with icon note buttons {"Cancel", "OK"} default button "OK")'
