#!/bin/bash
# Restores pre-install backups created by install.sh and removes MacGameFix FH6/Rosetta patches.
set -euo pipefail

APP_ID="2483190"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
STEAM_DIR="${FH6_STEAM_DIR:-$HOME/Library/Application Support/Steam}"
NOTPROTON_DIR="${FH6_NOTPROTON_DIR:-$HOME/Library/Application Support/notproton}"
MGF_RES="${FH6_MGF_RES:-/Applications/MacGameFix.app/Contents/Resources}"
GAME_DIR_OVERRIDE=""
PFX_OVERRIDE=""

# shellcheck source=common.sh
. "$REPO_DIR/common.sh"

usage() {
  cat <<'EOF'
Usage: ./uninstall.sh [options]

Options:
  --game-dir <path>   Path to ForzaHorizon6 folder (auto-detected from Steam libraryfolders.vdf by default)
  --pfx <path>        Path to Wine prefix .../compatdata/2483190/pfx (auto-detected by default)
  -h, --help          Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --game-dir) [ $# -ge 2 ] || { echo "Missing argument for --game-dir" >&2; exit 2; }; GAME_DIR_OVERRIDE="$2"; shift 2 ;;
    --game-dir=*) GAME_DIR_OVERRIDE="${1#--game-dir=}"; shift ;;
    --pfx) [ $# -ge 2 ] || { echo "Missing argument for --pfx" >&2; exit 2; }; PFX_OVERRIDE="$2"; shift 2 ;;
    --pfx=*) PFX_OVERRIDE="${1#--pfx=}"; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

fail() {
  echo "error: $*" >&2
  exit 1
}

resolve_fh6_paths "$APP_ID" "$STEAM_DIR" "$GAME_DIR_OVERRIDE" "$PFX_OVERRIDE"

if is_fh6_running; then
  fail "Close Forza Horizon 6 first."
fi

if { [ -f "$PFX/.fh6-fanless-launch-options.json" ] || [ -f "$PFX/.mgf-fh6-launch-options.json" ]; } && is_steam_running; then
  fail "Quit Steam completely before uninstalling Launch Options (Steam overwrites localconfig.vdf on exit)."
fi

resolve_fh6_runner "$NOTPROTON_DIR" "$PFX" || true
if [ -n "$RUNNER_DIR" ] && [ -x "$RUNNER_DIR/bin/wineserver" ] && [ -d "$PFX" ]; then
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -k >/dev/null 2>&1 || true
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -w >/dev/null 2>&1 || true
fi

CFG_FILE="$PFX/drive_c/users/crossover/AppData/Local/ForzaHorizon6/LocalStorage_Shared/ForzaUserConfigSelections/UserConfigSelections"
restore_or_remove_file "$CFG_FILE" "UserConfigSelections"
restore_or_remove_file "$NOTPROTON_DIR/defaults-rosetta" "NotProton defaults-rosetta"

# Restore repo launch-option edits BEFORE MacGameFix restores its launch-option journal.
if [ -f "$PFX/.fh6-fanless-launch-options.json" ]; then
  /usr/bin/perl "$REPO_DIR/configs/vdf-launch-options.pl" restore \
    "$STEAM_DIR" "$PFX" "$REPO_DIR/configs/launch-options.txt" 0
fi

SYS="$PFX/drive_c/windows/system32"
if [ -f "$SYS/advapi32.dll.mgf-fh6-original" ]; then
  mv -f "$SYS/advapi32.dll.mgf-fh6-original" "$SYS/advapi32.dll"
  if [ -f "$MGF_RES/bottles.sh" ]; then
    # shellcheck source=/dev/null
    . "$MGF_RES/bottles.sh"
    user_reg_edit "$PFX" delete 'Software\Wine\AppDefaults\forzahorizon6.exe\DllOverrides' 'advapi32'
  fi
  echo "Restored stock advapi32.dll."
fi

if [ -x "$MGF_RES/install-fh6-fix.sh" ] && [ -f "$GAME_DIR/forzahorizon6.exe" ] && [ -d "$PFX" ] && [ -f "$PFX/.mgf-fh6-managed" ]; then
  MGVF_BOTTLE="$PFX" "$MGF_RES/install-fh6-fix.sh" "$GAME_DIR" --restore
fi

if [ -x "$MGF_RES/engine-modules.sh" ] && [ -n "$RUNNER_DIR" ]; then
  "$MGF_RES/engine-modules.sh" "$RUNNER_DIR" --restore --part=rosetta
fi

echo "Done."
