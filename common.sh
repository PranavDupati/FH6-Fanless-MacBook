#!/bin/bash
# Shared Steam library and prefix resolution for internal or external drive installs.

resolve_fh6_paths() {
  local app_id="$1"
  local steam_dir="$2"
  local game_override="${3:-}"
  local pfx_override="${4:-}"

  local libs=()
  local vdf="$steam_dir/steamapps/libraryfolders.vdf"

  libs+=("$steam_dir")
  if [ -f "$vdf" ]; then
    while IFS= read -r lib_path; do
      [ -n "$lib_path" ] || continue
      [ -d "$lib_path" ] || continue
      if [ "$lib_path" != "$steam_dir" ]; then
        libs+=("$lib_path")
      fi
    done < <(/usr/bin/perl -ne 'if (/"path"\s+"([^"]+)"/) { my $p=$1; $p =~ s/\\\\/\\/g; print "$p\n"; }' "$vdf")
  fi

  if [ -n "$game_override" ]; then
    GAME_DIR="${game_override%/}"
  else
    GAME_DIR="$steam_dir/steamapps/common/ForzaHorizon6"
    for lib in "${libs[@]}"; do
      if [ -f "$lib/steamapps/common/ForzaHorizon6/forzahorizon6.exe" ]; then
        GAME_DIR="$lib/steamapps/common/ForzaHorizon6"
        break
      fi
    done
    if [ ! -f "$GAME_DIR/forzahorizon6.exe" ]; then
      for lib in "${libs[@]}"; do
        if [ -d "$lib/steamapps/common/ForzaHorizon6" ]; then
          GAME_DIR="$lib/steamapps/common/ForzaHorizon6"
          break
        fi
      done
    fi
  fi

  if [ -n "$pfx_override" ]; then
    PFX="${pfx_override%/}"
  else
    PFX="$steam_dir/steamapps/compatdata/$app_id/pfx"
    local game_lib="${GAME_DIR%/steamapps/common/ForzaHorizon6}"
    if [ -f "$game_lib/steamapps/compatdata/$app_id/pfx/user.reg" ]; then
      PFX="$game_lib/steamapps/compatdata/$app_id/pfx"
    else
      for lib in "${libs[@]}"; do
        if [ -f "$lib/steamapps/compatdata/$app_id/pfx/user.reg" ]; then
          PFX="$lib/steamapps/compatdata/$app_id/pfx"
          break
        fi
      done
    fi
  fi
}

check_apfs_target() {
  local target="$1"
  local label="$2"
  local probe="$target"
  while [ ! -e "$probe" ] && [ "$probe" != "/" ]; do
    probe="$(dirname "$probe")"
  done
  local dev
  dev="$(stat -f %Sd "$probe" 2>/dev/null || true)"
  [ -n "$dev" ] || return 0
  if ! mount | grep -qE "^/dev/${dev} on .* \(apfs[,)]"; then
    echo "    warning: $label ($target) is NOT on an APFS volume." >&2
    echo "             External drives formatted as exFAT/FAT/NTFS often break Wine symlinks, NotProton templates, or file locking." >&2
  fi
}
