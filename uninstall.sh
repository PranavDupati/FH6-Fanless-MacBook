#!/bin/bash
# Restores pre-install backups created by install.sh and optionally removes MacGameFix patches.
set -euo pipefail

APP_ID="2483190"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
STEAM_DIR="$HOME/Library/Application Support/Steam"
GAME_DIR_OVERRIDE=""
PFX_OVERRIDE=""
NOTPROTON_DIR="$HOME/Library/Application Support/notproton"
MGF_RES="/Applications/MacGameFix.app/Contents/Resources"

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

resolve_fh6_paths "$APP_ID" "$STEAM_DIR" "$GAME_DIR_OVERRIDE" "$PFX_OVERRIDE"

if pgrep -fl "forzahorizon6" >/dev/null 2>&1; then
  echo "error: close Forza Horizon 6 first." >&2
  exit 1
fi

RUNNER_DIR="$(find "$NOTPROTON_DIR/runners" -maxdepth 2 -type d -name 'CrossOver' -path '*/crossover-27.0.0.41073/*' 2>/dev/null | head -n1 || true)"
if [ -n "$RUNNER_DIR" ] && [ -x "$RUNNER_DIR/bin/wineserver" ] && [ -d "$PFX" ]; then
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -k >/dev/null 2>&1 || true
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -w >/dev/null 2>&1 || true
fi

CFG_FILE="$PFX/drive_c/users/crossover/AppData/Local/ForzaHorizon6/LocalStorage_Shared/ForzaUserConfigSelections/UserConfigSelections"
if [ -f "$CFG_FILE.pre-fh6-fanless.bak" ]; then
  chflags nouchg "$CFG_FILE" 2>/dev/null || true
  mv -f "$CFG_FILE.pre-fh6-fanless.bak" "$CFG_FILE"
  echo "Restored UserConfigSelections backup."
fi

if [ -f "$NOTPROTON_DIR/defaults-rosetta.pre-fh6-fanless.bak" ]; then
  mv -f "$NOTPROTON_DIR/defaults-rosetta.pre-fh6-fanless.bak" "$NOTPROTON_DIR/defaults-rosetta"
  echo "Restored NotProton defaults-rosetta backup."
fi

SYS="$PFX/drive_c/windows/system32"
if [ -f "$SYS/advapi32.dll.mgf-fh6-original" ]; then
  mv -f "$SYS/advapi32.dll.mgf-fh6-original" "$SYS/advapi32.dll"
  if [ -f "$MGF_RES/bottles.sh" ]; then
    # shellcheck source=/dev/null
    . "$MGF_RES/bottles.sh"
    user_reg_edit "$PFX" delete 'Software\Wine\AppDefaults\forzahorizon6.exe\DllOverrides' 'advapi32' || true
  fi
  echo "Restored stock advapi32.dll."
fi

if [ -x "$MGF_RES/install-fh6-fix.sh" ] && [ -d "$GAME_DIR" ] && [ -d "$PFX" ]; then
  MGVF_BOTTLE="$PFX" "$MGF_RES/install-fh6-fix.sh" "$GAME_DIR" --restore || true
fi

if [ -x "$MGF_RES/engine-modules.sh" ] && [ -n "$RUNNER_DIR" ]; then
  "$MGF_RES/engine-modules.sh" "$RUNNER_DIR" --restore --part=rosetta || true
fi

echo "Done. If you used --apply-launch-options, clear Launch Options in Steam (or restore localconfig.vdf.pre-fh6-fanless.bak with Steam closed)."
