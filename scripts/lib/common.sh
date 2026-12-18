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

# shellcheck disable=SC2034  # used by the scripts that source this file
STARMAX_LIB="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
STARMAX_VARS="STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT STARMAX_KEEP STARMAX_JUNK"

starmax_load_config() {
  local cfg="${STARMAX_CONFIG:-$HOME/.config/starmax/config}" v saved=""
  for v in $STARMAX_VARS; do
    if [[ -n "${!v+x}" ]]; then saved="$saved $v"; eval "_starmax_env_$v=\"\${$v}\""; fi
  done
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
  # Expand a leading ~ written in the config file
  for v in STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT; do
    eval "case \"\$$v\" in '~'/*) $v=\"\$HOME/\${$v#\\~/}\" ;; esac"
  done
  export STARMAX_IMAGES STARMAX_LOGS STARMAX_EXTRACT_ROOT STARMAX_OUT STARMAX_KEEP STARMAX_JUNK
}

starmax_show_config() {
  local v
  echo "config file: ${STARMAX_CONFIG:-$HOME/.config/starmax/config}"
  for v in $STARMAX_VARS; do printf '%-21s %s\n' "$v" "${!v}"; done
}

# impluse-hfs installs as `impluse`; some setups name it impluse-hfs.
starmax_find_impluse() {
  command -v impluse 2>/dev/null || command -v impluse-hfs 2>/dev/null || return 1
}

starmax_load_config
