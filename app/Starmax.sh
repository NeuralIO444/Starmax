#!/bin/bash
# Starmax.app launcher. app/build-app.sh wraps this script into an app with Platypus.
#
#   Open Starmax          rescue the inserted disc with your saved wizard choices
#   Drop folders on it    rescue each extracted folder
#
# The Starmax code travels inside the app as starmax-payload.tar and is unpacked once per
# version into ~/Library/Application Support/Starmax/<version>/.
# Platypus apps can't take typed input, so the wizard runs with --yes and sudo asks for the
# password through a normal macOS dialog (askpass.sh).

set -uo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"            # the app's Contents/Resources
VERSION="$(cat "$HERE/starmax-version" 2>/dev/null || echo dev)"
SUPPORT="$HOME/Library/Application Support/Starmax"
CODE="$SUPPORT/$VERSION"

# Apps start with a bare PATH; add the usual Homebrew and user tool locations.
export PATH="/opt/homebrew/bin:/usr/local/bin:$HOME/.local/bin:${PATH:-}:/usr/bin:/bin:/usr/sbin:/sbin"
export STARMAX_APP=1
echo "DETAILS:SHOW"

if [[ ! -x "$CODE/bin/starmax" ]]; then
  # Unpack beside, then move into place, so an interrupted unpack never looks finished
  TMP="$SUPPORT/.unpacking-$$"
  if ! { rm -rf "$TMP" && mkdir -p "$TMP" && tar -xf "$HERE/starmax-payload.tar" -C "$TMP" && rm -rf "$CODE" && mv "$TMP" "$CODE"; }; then
    rm -rf "$TMP"
    echo "ALERT:Starmax couldn't finish setting up|It couldn't unpack into $SUPPORT. Please check there's free space and open Starmax again."
    exit 1
  fi
fi
export SUDO_ASKPASS="$CODE/app/askpass.sh"
STARMAX="$CODE/bin/starmax"

if [[ ! -f "$HOME/.config/starmax/wizard.json" ]]; then
  echo "Using the recommended settings. To change them, run 'starmax wizard' once in Terminal."
  echo
fi

status=0
if [[ $# -eq 0 ]]; then
  "$STARMAX" wizard --yes 2>&1 || status=$?
else
  for item in "$@"; do
    if [[ -d "$item" ]]; then
      "$STARMAX" wizard --yes --src "$item" 2>&1 || status=$?
    else
      echo "Skipping \"$(basename "$item")\": drop a folder of extracted files, or open Starmax with a disc inserted."
    fi
  done
fi
exit "$status"
