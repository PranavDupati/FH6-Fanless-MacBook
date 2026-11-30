#!/bin/bash
# Shared path resolution, runner lookup, process checks, and backup/restore helpers.

is_fh6_running() {
  /bin/ps -axo comm= | grep -qiE '(^|/|[\\])forzahorizon6\.exe$'
}

is_steam_running() {
  /bin/ps -axo comm= | grep -qE '(^|/)(Steam\.app/Contents/MacOS/steam|steam_osx)$'
}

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

resolve_fh6_runner() {
  local notproton_dir="$1"
  local pfx="$2"
  local build=""
  local record candidate

  RUNNER_DIR=""
  RUNNER_BUILD=""

  record="$(dirname "$pfx")/notproton-build"
  if [ -f "$record" ]; then
    IFS= read -r build < "$record" || true
    build="${build%%[[:space:]]*}"
    if [ -n "$build" ]; then
      candidate="$notproton_dir/runners/crossover-$build/CrossOver"
      if [ -x "$candidate/bin/wine" ]; then
        RUNNER_DIR="$candidate"
        RUNNER_BUILD="$build"
        return 0
      fi
    fi
  fi

  for build in 27.0.0.41073 27.0.0.41303; do
    candidate="$notproton_dir/runners/crossover-$build/CrossOver"
    if [ -x "$candidate/bin/wine" ]; then
      RUNNER_DIR="$candidate"
      RUNNER_BUILD="$build"
      return 0
    fi
  done
  return 1
}

resolve_physical_path() {
  local target="$1"
  local base dir resolved_dir link_target

  # Follow symlinks until reaching an existing file/dir or nearest existing ancestor
  while [ -L "$target" ]; do
    link_target="$(readlink "$target" 2>/dev/null || true)"
    [ -n "$link_target" ] || break
    case "$link_target" in
      /*) target="$link_target" ;;
      *)  target="$(dirname "$target")/$link_target" ;;
    esac
  done

  while [ ! -e "$target" ] && [ "$target" != "/" ]; do
    target="$(dirname "$target")"
  done

  if [ -d "$target" ]; then
    (cd -P "$target" 2>/dev/null && pwd -P) || printf '%s\n' "$target"
  else
    dir="$(dirname "$target")"
    base="$(basename "$target")"
    resolved_dir="$(cd -P "$dir" 2>/dev/null && pwd -P)" || resolved_dir="$dir"
    printf '%s/%s\n' "${resolved_dir%/}" "$base"
  fi
}

check_apfs_target() {
  local target="$1"
  local label="$2"
  local real_target dev

  real_target="$(resolve_physical_path "$target")"
  dev="$(stat -f %Sd "$real_target" 2>/dev/null || true)"
  [ -n "$dev" ] || return 0
  if ! mount | grep -qE "^/dev/${dev} on .* \(apfs[,)]"; then
    echo "    warning: $label ($target -> $real_target) is NOT on an APFS volume." >&2
    echo "             External drives formatted as exFAT/FAT/NTFS often break Wine symlinks, NotProton templates, or file locking." >&2
  fi
}

backup_and_install_file() {
  local src="$1"
  local dst="$2"
  local mode="${3:-644}"
  local bak="$dst.pre-fh6-fanless.bak"
  local absent="$dst.pre-fh6-fanless.absent"

  mkdir -p "$(dirname "$dst")"
  if [ -f "$dst" ]; then
    chflags nouchg "$dst" 2>/dev/null || true
  fi
  if [ ! -e "$bak" ] && [ ! -e "$absent" ]; then
    if [ -e "$dst" ]; then
      cp -p "$dst" "$bak"
    else
      : > "$absent"
    fi
  fi
  cp "$src" "$dst"
  chmod "$mode" "$dst"
}

restore_or_remove_file() {
  local dst="$1"
  local label="$2"
  local bak="$dst.pre-fh6-fanless.bak"
  local absent="$dst.pre-fh6-fanless.absent"

  if [ -f "$bak" ]; then
    chflags nouchg "$dst" 2>/dev/null || true
    mv -f "$bak" "$dst"
    echo "Restored $label backup."
  elif [ -f "$absent" ]; then
    chflags nouchg "$dst" 2>/dev/null || true
    rm -f "$dst" "$absent"
    echo "Removed $label (did not exist before install)."
  fi
}

advapi_override_ok() {
  local pfx="$1"
  [ -f "$pfx/user.reg" ] || return 1
  LC_ALL=C /usr/bin/perl -ne '
    BEGIN { $h = "[software\\\\wine\\\\appdefaults\\\\forzahorizon6.exe\\\\dlloverrides]"; }
    if (/^\[/) { $in = (lc(substr($_, 0, length $h)) eq $h && substr($_, length $h, 1) =~ /^[ \n]$/); next }
    if ($in && lc($_) =~ /^"advapi32"="native,builtin"\s*$/) { $ok = 1 }
    END { exit($ok ? 0 : 1) }
  ' "$pfx/user.reg"
}
