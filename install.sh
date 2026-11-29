#!/bin/bash
# FH6-Fanless-MacBook installer
# Sets up Forza Horizon 6 (Steam, AppID 2483190) on Apple Silicon fanless MacBooks
# using native macOS Steam + NotProton + CrossOver Preview 20261015 (X86/Rosetta) + MacGameFix.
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
  --apply-launch-options   Write Steam Launch Options directly into localconfig.vdf (Steam must be closed)
  --hud                    Include MTL_HUD_ENABLED=1 when applying/printing launch options
  --skip-signin            Skip installing the advapi32 Xbox sign-in persistence fix
  --keep-config            Keep your existing UserConfigSelections instead of installing the repo preset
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
if pgrep -fl "forzahorizon6" >/dev/null 2>&1; then
  fail "Forza Horizon 6 is running. Close the game first and retry."
fi

RUNNER_DIR="$(find "$NOTPROTON_DIR/runners" -maxdepth 2 -type d -name 'CrossOver' -path '*/crossover-27.0.0.41073/*' 2>/dev/null | head -n1 || true)"
if [ -n "$RUNNER_DIR" ] && [ -x "$RUNNER_DIR/bin/wineserver" ] && [ -d "$PFX" ]; then
  # Stop idle wineserver cleanly if it holds the prefix open
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -k >/dev/null 2>&1 || true
  WINEPREFIX="$PFX" "$RUNNER_DIR/bin/wineserver" -w >/dev/null 2>&1 || true
fi

echo "==> Checking prerequisites"
echo "    game dir: $GAME_DIR"
echo "    prefix:   $PFX"
[ -d "/Applications/Steam.app" ] || fail "Native macOS /Applications/Steam.app not found."
[ -d "/Applications/NotProton.app" ] || fail "/Applications/NotProton.app not found. Install NotProton first and launch Steam through it."
[ -d "$MGF_RES" ] || fail "/Applications/MacGameFix.app not found. Install MacGameFix v1.6.7+ first."
[ -d "$GAME_DIR" ] || fail "Forza Horizon 6 not found at $GAME_DIR (pass --game-dir /Volumes/<Drive>/.../ForzaHorizon6 if on an external drive)."
[ -n "$RUNNER_DIR" ] || fail "NotProton CrossOver 27.0.0.41073 (Rosetta) runner not found under $NOTPROTON_DIR/runners/. Open Steam via NotProton with CrossOver Preview 20261015 installed."
[ -d "$PFX" ] && [ -f "$PFX/user.reg" ] || fail "Wine prefix not initialized yet ($PFX). Set FH6 compatibility to NotProton Preview 41073 in Steam and launch once until the prefix is created, then close and rerun (or pass --pfx)."
check_apfs_target "$GAME_DIR" "Game folder"
check_apfs_target "$PFX" "Wine prefix"

echo "==> Installing NotProton Rosetta defaults ($NOTPROTON_DIR/defaults-rosetta)"
mkdir -p "$NOTPROTON_DIR"
if [ -f "$NOTPROTON_DIR/defaults-rosetta" ] && [ ! -f "$NOTPROTON_DIR/defaults-rosetta.pre-fh6-fanless.bak" ]; then
  cp -p "$NOTPROTON_DIR/defaults-rosetta" "$NOTPROTON_DIR/defaults-rosetta.pre-fh6-fanless.bak"
fi
cp "$REPO_DIR/configs/defaults-rosetta" "$NOTPROTON_DIR/defaults-rosetta"

echo "==> Installing MacGameFix Rosetta Wine modules (ntdll.so / ntdll.dll)"
"$MGF_RES/engine-modules.sh" "$RUNNER_DIR" --part=rosetta

echo "==> Installing MacGameFix FH6 D3DMetal 4 proxy and Rosetta trap boost"
MGVF_BOTTLE="$PFX" "$MGF_RES/install-fh6-fix.sh" "$GAME_DIR"

if [ "$SKIP_SIGNIN" -eq 0 ]; then
  echo "==> Checking Xbox sign-in persistence fix (advapi32-fh6)"
  SYS="$PFX/drive_c/windows/system32"
  LIVE_ADV="$SYS/advapi32.dll"
  KEPT_ADV="$LIVE_ADV.mgf-fh6-original"
  SRC_ADV="$MGF_RES/advapi32-fh6-27.0.0.41073.dll"

  if [ -f "$SRC_ADV" ] && [ -f "$LIVE_ADV" ]; then
    if cmp -s "$LIVE_ADV" "$SRC_ADV"; then
      echo "    advapi32-fh6 already installed."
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
        # shellcheck source=/dev/null
        . "$MGF_RES/bottles.sh"
        user_reg_edit "$PFX" set 'Software\Wine\AppDefaults\forzahorizon6.exe\DllOverrides' 'advapi32' 'native,builtin'
        echo "    installed advapi32-fh6-27.0.0.41073.dll + per-app native,builtin override."
      else
        echo "    warning: PE exports of system32/advapi32.dll differ from advapi32-fh6-27.0.0.41073.dll; skipping sign-in patch."
      fi
      rm -f "$TMP_A" "$TMP_B"
      trap - EXIT
    fi
  else
    echo "    warning: advapi32-fh6-27.0.0.41073.dll not found in MacGameFix.app; skipping sign-in patch."
  fi
fi

echo "==> Installing FH6 graphics & hidden memory config (UserConfigSelections)"
CFG_DIR="$PFX/drive_c/users/crossover/AppData/Local/ForzaHorizon6/LocalStorage_Shared/ForzaUserConfigSelections"
CFG_FILE="$CFG_DIR/UserConfigSelections"
mkdir -p "$CFG_DIR"
if [ -f "$CFG_FILE" ]; then
  chflags nouchg "$CFG_FILE" 2>/dev/null || true
  if [ ! -f "$CFG_FILE.pre-fh6-fanless.bak" ]; then
    cp -p "$CFG_FILE" "$CFG_FILE.pre-fh6-fanless.bak"
  fi
fi
if [ "$KEEP_CONFIG" -eq 1 ] && [ -f "$CFG_FILE" ]; then
  echo "    keeping existing UserConfigSelections (--keep-config)."
else
  cp "$REPO_DIR/configs/UserConfigSelections" "$CFG_FILE"
  chmod 644 "$CFG_FILE"
  echo "    installed UserConfigSelections (kept writable; do not lock read-only/uchg)."
fi

LAUNCH_STR="$(cat "$REPO_DIR/configs/launch-options.txt")"
if [ "$ENABLE_HUD" -eq 1 ]; then
  LAUNCH_STR="MTL_HUD_ENABLED=1 $LAUNCH_STR"
fi

if [ "$APPLY_LAUNCH_OPTIONS" -eq 1 ]; then
  if pgrep -xi "steam_osx" >/dev/null 2>&1 || pgrep -f "/Steam\.app/Contents/MacOS/steam" >/dev/null 2>&1; then
    fail "Quit Steam completely before using --apply-launch-options (Steam overwrites localconfig.vdf on exit)."
  fi
  echo "==> Writing Steam Launch Options to localconfig.vdf"
  VDF_UPDATED=0
  for vdf in "$STEAM_DIR"/userdata/*/config/localconfig.vdf; do
    [ -f "$vdf" ] || continue
    [ -f "$vdf.pre-fh6-fanless.bak" ] || cp -p "$vdf" "$vdf.pre-fh6-fanless.bak"
    LAUNCH_VAL="$LAUNCH_STR" /usr/bin/perl -0777 -i -pe '
      my $val = $ENV{LAUNCH_VAL};
      $val =~ s/\\/\\\\/g;
      $val =~ s/"/\\"/g;
      if (m/("2483190"\s*\{[^}]*?"LaunchOptions"\s*)"[^"]*"/s) {
        s/("2483190"\s*\{[^}]*?"LaunchOptions"\s*)"[^"]*"/$1"$val"/s;
      } else {
        s/("2483190"\s*\{)/$1\n\t\t\t\t\t\t"LaunchOptions"\t\t"$val"/s;
      }
    ' "$vdf"
    VDF_UPDATED=1
    echo "    updated $vdf"
  done
  [ "$VDF_UPDATED" -eq 1 ] || echo "    warning: no localconfig.vdf found under $STEAM_DIR/userdata/."
else
  echo ""
  echo "==> Steam Launch Options (paste into Steam -> Forza Horizon 6 -> Properties -> General -> Launch Options):"
  echo ""
  echo "    $LAUNCH_STR"
  echo ""
  echo "(Or close Steam completely and rerun: ./install.sh --apply-launch-options)"
fi

echo "==> Done."
