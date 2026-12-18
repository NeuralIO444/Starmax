# shellcheck shell=bash
# Shared settings for every Starmax script. Must stay bash 3.2 compatible (macOS /bin/bash).
#
# Settings come from, highest priority first:
#   1. environment variables
#   2. the config file: $STARMAX_CONFIG, else ~/.config/starmax/config (KEY=VALUE lines)
#   3. the defaults below
#
#   STARMAX_IMAGES        disc images (.iso masters, .sha256, .status, ddrescue maps)  ~/cd-archive
#   STARMAX_LOGS          rip logs                                                     $STARMAX_IMAGES/logs
#   STARMAX_EXTRACT_ROOT  raw extracts from rip (one folder per disc)                  ~/Desktop
#   STARMAX_OUT           rescue output (keepers, reports, batch summaries, index)     ~/Desktop/CD-Archive
#   STARMAX_KEEP / STARMAX_JUNK   extra comma-separated names for rescue classification
#   STARMAX_KEEP_PATTERNS comma-separated globs that always go to keepers (e.g. Club*,Flyer*)
#   STARMAX_QXD_THRESHOLD / STARMAX_FONT_THRESHOLD / STARMAX_IMAGE_THRESHOLD   (1 / 2 / 5)
#                         a folder holding at least this many goes to keepers
#   STARMAX_DEVICE        default --device for rip
#   STARMAX_NOTIFY        1 = macOS notification when rip/rescue finish
#
# The older ~/.starmax.toml / ~/.starmax.conf (preferred_device, keep_patterns, junk_names,
# *_threshold, notify) is still read, below the config file.

STARMAX_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
export STARMAX_LIB
STARMAX_VARS="STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT STARMAX_KEEP STARMAX_JUNK STARMAX_KEEP_PATTERNS STARMAX_QXD_THRESHOLD STARMAX_FONT_THRESHOLD STARMAX_IMAGE_THRESHOLD STARMAX_DEVICE STARMAX_NOTIFY"

# Older key=value file from the engineering-pass branch
starmax_load_legacy() {
  local f key value
  for f in "$HOME/.starmax.conf" "$HOME/.starmax.toml"; do
    [[ -f "$f" ]] || continue
    while IFS='=' read -r key value || [[ -n "$key" ]]; do
      key=$(printf '%s' "$key" | tr -d '[:space:]')
      [[ -z "$key" || "$key" == \#* ]] && continue
      value=$(printf '%s' "$value" | sed 's/^[[:space:]]*//; s/[[:space:]]*$//; s/^"//; s/"$//')
      case "$key" in
        preferred_device) STARMAX_DEVICE="$value" ;;
        keep_patterns)    STARMAX_KEEP_PATTERNS="$value" ;;
        junk_names)       STARMAX_JUNK="$value" ;;
        qxd_threshold)    STARMAX_QXD_THRESHOLD="$value" ;;
        font_threshold)   STARMAX_FONT_THRESHOLD="$value" ;;
        image_threshold)  STARMAX_IMAGE_THRESHOLD="$value" ;;
        notify)           STARMAX_NOTIFY="$value" ;;
      esac
    done < "$f"
    return 0
  done
}

starmax_load_config() {
  local cfg="${STARMAX_CONFIG:-$HOME/.config/starmax/config}" v saved=""
  for v in $STARMAX_VARS; do
    if [[ -n "${!v+x}" ]]; then saved="$saved $v"; eval "_starmax_env_$v=\"\${$v}\""; fi
  done
  starmax_load_legacy
  if [[ -f "$cfg" ]]; then
    # shellcheck disable=SC1090
    . "$cfg"
  fi
  for v in $saved; do eval "$v=\"\${_starmax_env_$v}\""; done
  : "${STARMAX_IMAGES:=$HOME/cd-archive}"
  : "${STARMAX_LOGS:=$STARMAX_IMAGES/logs}"
  : "${STARMAX_EXTRACT_ROOT:=$HOME/Desktop}"
  : "${STARMAX_OUT:=$HOME/Desktop/CD-Archive}"
  : "${STARMAX_KEEP:=}"
  : "${STARMAX_JUNK:=}"
  : "${STARMAX_KEEP_PATTERNS:=}"
  : "${STARMAX_DEVICE:=}"
  : "${STARMAX_NOTIFY:=0}"
  : "${STARMAX_QXD_THRESHOLD:=1}" "${STARMAX_FONT_THRESHOLD:=2}" "${STARMAX_IMAGE_THRESHOLD:=5}"
  local t
  for t in STARMAX_QXD_THRESHOLD STARMAX_FONT_THRESHOLD STARMAX_IMAGE_THRESHOLD; do
    [[ "${!t}" =~ ^[0-9]+$ ]] || { echo "Ignoring non-numeric $t=${!t}" >&2; eval "$t=''"; }
  done
  : "${STARMAX_QXD_THRESHOLD:=1}" "${STARMAX_FONT_THRESHOLD:=2}" "${STARMAX_IMAGE_THRESHOLD:=5}"
  # Expand a leading ~ written in the config file
  for v in STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT; do
    eval "case \"\$$v\" in '~'/*) $v=\"\$HOME/\${$v#\\~/}\" ;; esac"
  done
  export STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT STARMAX_KEEP STARMAX_JUNK \
    STARMAX_KEEP_PATTERNS STARMAX_QXD_THRESHOLD STARMAX_FONT_THRESHOLD STARMAX_IMAGE_THRESHOLD \
    STARMAX_DEVICE STARMAX_NOTIFY
}

starmax_show_config() {
  local v
  echo "config file: ${STARMAX_CONFIG:-$HOME/.config/starmax/config}"
  for v in $STARMAX_VARS; do printf '%-21s %s\n' "$v" "${!v}"; done
}

# impluse-hfs installs as `impluse`; some setups name it impluse-hfs.
starmax_notify() {
  [[ "${STARMAX_NOTIFY:-0}" == 1 ]] || return 0
  osascript -e "display notification \"$1\" with title \"Starmax\"" >/dev/null 2>&1 || true
}

starmax_find_impluse() {
  command -v impluse 2>/dev/null || command -v impluse-hfs 2>/dev/null || return 1
}

starmax_load_config
