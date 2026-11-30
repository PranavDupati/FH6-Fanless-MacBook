#!/bin/bash
# FH6-Fanless-MacBook installer
# Sets up Forza Horizon 6 (Steam, AppID 2483190) on Apple Silicon fanless MacBooks
# using native macOS Steam + NotProton + CrossOver Preview (X86/Rosetta) + MacGameFix.
set -euo pipefail

APP_ID="2483190"
REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
STEAM_DIR="${FH6_STEAM_DIR:-$HOME/Library/Application Support/Steam}"
NOTPROTON_DIR="${FH6_NOTPROTON_DIR:-$HOME/Library/Application Support/notproton}"
MGF_RES="${FH6_MGF_RES:-/Applications/MacGameFix.app/Contents/Resources}"
STEAM_APP="${FH6_STEAM_APP:-/Applications/Steam.app}"
NOTPROTON_APP="${FH6_NOTPROTON_APP:-/Applications/NotProton.app}"

GAME_DIR_OVERRIDE=""
PFX_OVERRIDE=""

# shellcheck source=common.sh
. "$REPO_DIR/common.sh"

APPLY_LAUNCH_OPTIONS=0
ENABLE_HUD=0
SKIP_SIGNIN=0
KEEP_CONFIG=0

usage() {
  cat <<'EOF'
Usage: ./install.sh [options]

Options:
  --game-dir <path>        Path to ForzaHorizon6 folder (auto-detected from Steam libraryfolders.vdf by default)
  --pfx <path>             Path to Wine prefix .../compatdata/2483190/pfx (auto-detected by default)
  --apply-launch-options   Write Steam Launch Options safely into localconfig.vdf (Steam must be closed)
  --hud                    Include MTL_HUD_ENABLED=1 when applying/printing launch options
  --skip-signin            Skip installing the advapi32 Xbox sign-in persistence fix
  --keep-config            Keep your existing UserConfigSelections without touching or backing it up
  -h, --help               Show this help
EOF
}

while [ $# -gt 0 ]; do
  case "$1" in
    --game-dir) [ $# -ge 2 ] || { echo "Missing argument for --game-dir" >&2; exit 2; }; GAME_DIR_OVERRIDE="$2"; shift 2 ;;
    --game-dir=*) GAME_DIR_OVERRIDE="${1#--game-dir=}"; shift ;;
    --pfx) [ $# -ge 2 ] || { echo "Missing argument for --pfx" >&2; exit 2; }; PFX_OVERRIDE="$2"; shift 2 ;;
    --pfx=*) PFX_OVERRIDE="${1#--pfx=}"; shift ;;
    --apply-launch-options) APPLY_LAUNCH_OPTIONS=1; shift ;;
    --hud) ENABLE_HUD=1; shift ;;
    --skip-signin) SKIP_SIGNIN=1; shift ;;
    --keep-config) KEEP_CONFIG=1; shift ;;
    -h|--help) usage; exit 0 ;;
    *) echo "Unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
done

fail() {
  echo "error: $*" >&2
  exit 1
}

resolve_fh6_paths "$APP_ID" "$STEAM_DIR" "$GAME_DIR_OVERRIDE" "$PFX_OVERRIDE"

echo "==> Checking running processes"
if is_fh6_running; then
  fail "Forza Horizon 6 is running. Close the game first and retry."
fi
if [ "$APPLY_LAUNCH_OPTIONS" -eq 1 ] && is_steam_running; then
  fail "Quit Steam completely before using --apply-launch-options (Steam overwrites localconfig.vdf on exit). Nothing was changed."
fi

resolve_fh6_runner "$NOTPROTON_DIR" "$PFX" || true
if [ -n "$RUNNER_DIR" ] && [ -x "$RUNNER_DIR/bin/wineserver" ] && [ -d "$PFX" ]; then
  # Stop idle wineserver cleanly if it holds the prefix open
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -k >/dev/null 2>&1 || true
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -w >/dev/null 2>&1 || true
fi

echo "==> Checking prerequisites"
echo "    game dir: $GAME_DIR"
echo "    prefix:   $PFX"
[ -d "$STEAM_APP" ] || fail "Native macOS $STEAM_APP not found."
[ -d "$NOTPROTON_APP" ] || fail "$NOTPROTON_APP not found. Install NotProton first and launch Steam through it."
[ -d "$MGF_RES" ] || fail "$MGF_RES not found. Install MacGameFix v1.6.7+ first."
[ -f "$GAME_DIR/forzahorizon6.exe" ] || fail "forzahorizon6.exe not found at $GAME_DIR (pass --game-dir /Volumes/<Drive>/.../ForzaHorizon6 if on an external drive)."
[ -n "$RUNNER_DIR" ] || fail "NotProton CrossOver Rosetta runner (27.0.0.41073 or 27.0.0.41303) not found under $NOTPROTON_DIR/runners/."
echo "    runner:   $RUNNER_BUILD ($RUNNER_DIR)"
[ -d "$PFX" ] && [ -f "$PFX/user.reg" ] || fail "Wine prefix not initialized yet ($PFX). Set FH6 compatibility to NotProton Preview in Steam and launch once until the prefix is created, then close and rerun (or pass --pfx)."
check_apfs_target "$GAME_DIR" "Game folder"
check_apfs_target "$PFX" "Wine prefix"

echo "==> Installing NotProton Rosetta defaults ($NOTPROTON_DIR/defaults-rosetta)"
backup_and_install_file "$REPO_DIR/configs/defaults-rosetta" "$NOTPROTON_DIR/defaults-rosetta" 644

echo "==> Installing MacGameFix Rosetta Wine modules (ntdll.so / ntdll.dll)"
"$MGF_RES/engine-modules.sh" "$RUNNER_DIR" --part=rosetta

echo "==> Installing MacGameFix FH6 D3DMetal 4 proxy and Rosetta trap boost"
MGVF_BOTTLE="$PFX" "$MGF_RES/install-fh6-fix.sh" "$GAME_DIR"

if [ "$SKIP_SIGNIN" -eq 0 ]; then
  echo "==> Checking Xbox sign-in persistence fix (advapi32-fh6)"
  SYS="$PFX/drive_c/windows/system32"
  LIVE_ADV="$SYS/advapi32.dll"
  KEPT_ADV="$LIVE_ADV.mgf-fh6-original"
  SRC_ADV="$MGF_RES/advapi32-fh6-${RUNNER_BUILD}.dll"

  if [ -f "$SRC_ADV" ] && [ -f "$LIVE_ADV" ]; then
    dll_ready=0
    if cmp -s "$LIVE_ADV" "$SRC_ADV"; then
      dll_ready=1
    else
      # Verify PE export parity before swapping advapi32.dll
      TMP_A="$(mktemp)"
      TMP_B="$(mktemp)"
      trap 'rm -f "$TMP_A" "$TMP_B"' EXIT
      perl "$MGF_RES/pe.pl" exports "$LIVE_ADV" > "$TMP_A"
      perl "$MGF_RES/pe.pl" exports "$SRC_ADV" > "$TMP_B"
      if diff -q "$TMP_A" "$TMP_B" >/dev/null 2>&1; then
        [ -e "$KEPT_ADV" ] || cp -p "$LIVE_ADV" "$KEPT_ADV"
        cp -p "$SRC_ADV" "$LIVE_ADV.tmp"
        mv -f "$LIVE_ADV.tmp" "$LIVE_ADV"
        dll_ready=1
        echo "    installed advapi32-fh6-${RUNNER_BUILD}.dll"
      else
        echo "    warning: PE exports of system32/advapi32.dll differ from advapi32-fh6-${RUNNER_BUILD}.dll; skipping sign-in patch."
      fi
      rm -f "$TMP_A" "$TMP_B"
      trap - EXIT
    fi

    if [ "$dll_ready" -eq 1 ]; then
      if advapi_override_ok "$PFX"; then
        echo "    advapi32-fh6 DLL and registry override already in place."
      else
        # shellcheck source=/dev/null
        . "$MGF_RES/bottles.sh"
        user_reg_edit "$PFX" set 'Software\Wine\AppDefaults\forzahorizon6.exe\DllOverrides' 'advapi32' 'native,builtin' \
          || fail "advapi32 DLL is in place, but writing per-app override to $PFX/user.reg failed."
        advapi_override_ok "$PFX" \
          || fail "advapi32 override write did not verify in $PFX/user.reg."
        echo "    verified per-app advapi32=native,builtin override in user.reg."
      fi
    fi
  else
    echo "    warning: advapi32-fh6-${RUNNER_BUILD}.dll or system32/advapi32.dll not found; skipping sign-in patch."
  fi
fi

echo "==> Installing FH6 graphics & hidden memory config (UserConfigSelections)"
CFG_DIR="$PFX/drive_c/users/crossover/AppData/Local/ForzaHorizon6/LocalStorage_Shared/ForzaUserConfigSelections"
CFG_FILE="$CFG_DIR/UserConfigSelections"
if [ "$KEEP_CONFIG" -eq 1 ] && [ -f "$CFG_FILE" ]; then
  echo "    keeping existing UserConfigSelections untouched (--keep-config)."
else
  backup_and_install_file "$REPO_DIR/configs/UserConfigSelections" "$CFG_FILE" 644
  echo "    installed UserConfigSelections (kept writable; do not lock read-only/uchg)."
fi

LAUNCH_STR="$(cat "$REPO_DIR/configs/launch-options.txt")"
if [ "$ENABLE_HUD" -eq 1 ]; then
  LAUNCH_STR="MTL_HUD_ENABLED=1 $LAUNCH_STR"
fi

if [ "$APPLY_LAUNCH_OPTIONS" -eq 1 ]; then
  echo "==> Merging Steam Launch Options into localconfig.vdf"
  /usr/bin/perl "$REPO_DIR/configs/vdf-launch-options.pl" apply \
    "$STEAM_DIR" "$PFX" "$REPO_DIR/configs/launch-options.txt" "$ENABLE_HUD"
else
  echo ""
  echo "==> Steam Launch Options (paste into Steam -> Forza Horizon 6 -> Properties -> General -> Launch Options):"
  echo ""
  echo "    $LAUNCH_STR"
  echo ""
  echo "(Or close Steam completely and rerun: ./install.sh --apply-launch-options)"
fi

echo "==> Done."
