# FH6-Fanless-MacBook
Note: This repository is focused towards trying to make Forza Horizon 6 (Steam Version) as playable as possible on Apple Silicon chips which are present in fanless laptops such as MacBook Air. While this repository still supports higher end Macs, the focus of this repository is for those who have a MacBook Air and want to play Forza Horizon 6 at playable framerates and digestable visual quality.

Config, launch setup, and install script for getting the **Steam version** of **Forza Horizon 6** (`AppID 2483190`) running on a fanless Apple Silicon MacBook using **NotProton**, **CrossOver Preview (Rosetta/X86)**, and **MacGameFix**.

> **Tested hardware:** MacBook Air M3 (16 GB unified memory / 512 GB SSD, 10-core GPU, fanless) running macOS 27.3.  
> **Expectations:** With the settings in this repo, the game is somewhat playable and sits around **27–30 FPS** (locked to 30 FPS). Being a 16 GB fanless machine running a game whose minimum spec is 16 GB RAM + 4 GB dedicated VRAM, memory is still tight—so close browsers and background apps before playing.  
> **x86 Rosetta + D3DMetal only:** This repo targets the **x86_64 Rosetta + D3DMetal 4** route (`CrossOver Preview 20261015-X86` via NotProton). It is **not** meant for **ARM64EC / FEX** builds, KosmicKrisp, or FEX-based launchers like MetalHorizon—`install.sh`, `defaults-rosetta`, and the Rosetta pacer/trap-boost flags are Rosetta-specific (only `configs/UserConfigSelections` is portable across other setups).

---

## Tested Stack

- **Game:** Forza Horizon 6 — Steam version (`AppID 2483190`, Build `483970`)
- **Steam Client:** Native macOS `Steam.app` *(do not use Windows Steam inside a CrossOver bottle—MacGameFix's full FH6 stack targets NotProton)*
- **Compatibility / Runner:** [NotProton](https://github.com/NotProtonNot/NotProton) (`v1.2.8`) + CrossOver Preview `20261015` (`27.0.0.41073`, X86 / Rosetta build)
- **Patches:** [MacGameFix](https://github.com/MathiasKowoll/MacGameFix) (`v1.6.7`) — Rosetta `ntdll` exception chain + `d3d12-fh6.dll` D3DMetal 4 proxy + `notproton-rosetta-trap-boost.dylib` + `advapi32-fh6-27.0.0.41073.dll`
- **Graphics Backend:** D3DMetal 4 (GPTK `4.0b3`)

---

## Demo Visuals

> **Note:** These are demo visuals captured on my own MacBook Air M3 (16 GB, 10-core GPU). Visuals, lighting, and framerate can vary across different Macs, macOS versions, and memory load.

| (`1710x1112`, ~29.9 FPS) | (`1710x1112`, ~26.5 FPS) |
|---|---|
| ![Dusk road demo](screenshots/demo-1-dusk-road.jpg) | ![Wet race demo](screenshots/demo-2-wet-race.jpg) |

|(`1710x1112`, ~27.6 FPS) | (`1920x1200`, ~29.8 FPS) |
|---|---|
| ![Night highway demo](screenshots/demo-3-night-highway.jpg) | ![Open highway 1200p demo](screenshots/demo-4-highway-1200p.jpg) |

| (`1710x1112`, ~28.1 FPS @ 77% race progress — steady frame-time graph even in races with long playthroughs) |
|---|
| ![Night race tuned demo](screenshots/demo-5-night-race-tuned.jpg) |

### What the New Update Improves

Compared to the earlier setup, this update clears out hidden background bottlenecks that were slowing down loading screens and causing mid-race stutters:

- **Strips out the hidden Steam Overlay middleman:** Even with Steam Overlay turned off in settings, Steam still attaches a helper that forces the game's Metal 4 frames through an extra buffer step. Clearing `STEAM_DYLD_INSERT_LIBRARIES=` turns that off completely so frames pass through without extra waiting.
- **Lets the game use all 8 CPU cores:** Raising `WINENCPU` from `6` to `8` gives loading screens and shader compilation full access to all 8 M3 cores, while the 30 FPS cap keeps heat down once you're actually driving.
- **Less background churn & no boot stall:** Lowering the Rosetta pacer duty (`40` instead of `50`) and turning off Wine's constant error logging cuts early translation churn by ~25% and got rid of the 60-second startup lock timeout.
- **Smoother frame times during races:** Keeping the lowered particle rate, deformable snow off, and reduced texture budgets makes a full race sit steadily around ~28 FPS at `1710x1112` with a noticeably flatter frame-time graph.

![Old baseline vs Tuned v2 log comparison](screenshots/comparison-old-vs-new.png)

---

## What This Setup Changes (and Why)

1. **Rosetta NotProton defaults (`configs/defaults-rosetta`)**
   - Forces `WINEMSYNC=1` and `D3DM_ENABLE_METALFX=1` alongside `CX_GRAPHICS_BACKEND=d3dmetal` and `ROSETTA_ADVERTISE_AVX=1`.
   - *Why:* On CrossOver `20261015-X86` + MacGameFix `v1.6.7`, launching with `WINEMSYNC=0` or disabling MetalFX (`D3DM_ENABLE_METALFX=0` / `D3DM_MTL4=0` from ARM FEX guides) throws an `FHE21` crash before reaching the menu.
2. **Steam Launch Options (`configs/launch-options.txt`)**
   - `STEAM_DYLD_INSERT_LIBRARIES=`: stops native Steam from injecting `gameoverlayrenderer.dylib` and NotProton from wrapping Metal 4 frames through `overlay-shim.dylib`'s Metal 3 compositing buffer (even when Steam's per-game overlay checkbox is off, Steam still stages the dylib unless cleared here).
   - `NOTPROTON_ENV_WINENCPU=8`: exposes all 8 M3 cores instead of capping to 6, speeding up asset decompression and loading screens while `D3DM_MAX_FPS=30` caps runtime output.
   - `NOTPROTON_ENV_WINEDEBUG=-all`: disables Wine's default `err+all` stderr logging during startup and play.
   - `D3DM_MAX_FPS=30`: enforces a clean 30 FPS ceiling in D3DMetal 4.
   - `MGF_FH6_ROSETTA_PACER=40`: keeps Rosetta's translation store trimmed with less loading-thread CPU contention and heat on a fanless MacBook Air (`40,4096` sweet spot from MacGameFix & MetalHorizon benchmarks).
   - `NOTPROTON_ENV_WINE_SOFTWARE_ALU_BRIDGE=1`, `NOTPROTON_ENV_WINE_SOFTWARE_BRIDGE_RESUME=0`, `NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_CHAIN=1`, `NOTPROTON_ROSETTA_TRAP_BOOST=1`, `NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_STATS=0`, `NOTPROTON_RAW_CONTROLLERS=0`: enables MacGameFix's anti-tamper exception handler without diagnostic log overhead.
3. **Xbox Sign-In Persistence (`advapi32-fh6`)**
   - MacGameFix ships `advapi32-fh6-27.0.0.41073.dll` (matching all 589 PE exports of CrossOver `27.0.0.41073`'s `advapi32.dll`), which fixes `CredEnumerateW("Xbl|DeviceKey*")` failing when the macOS keychain returns `STATUS_NOT_FOUND`.
   - MacGameFix's installer skips `20261015-X86` because only the ARM/FEX SHA-256 is in its check list, so `install.sh` verifies PE export parity and installs it per-app (`advapi32=native,builtin` for `forzahorizon6.exe`)—stopping the prompt that asks you to log into Xbox every launch.
4. **Graphics & Memory Config (`configs/UserConfigSelections`)**
   - **Resolution & Upscaling:** `1710x1112`, Fullscreen, DLSS/MetalFX **Performance** (`855x556` -> `1710x1112`), Sharpness `0.6`, Motion Blur `Long`, **30 FPS cap**, **VSync Off** (`PresentInterval=0`).
   - **Quality:** Very Low base preset, tweaked up where GPU headroom allows without blowing unified RAM: `CarLOD=Low`, `Environment Texture Quality=Low`, `Environment Geometry Quality=Low`, `Shadow Quality=Low`, `Shader Quality=Low`, `Lens Effects=Low`, `SSR=Off`.
   - **Hidden RAM/VFX reductions** (from `sliver-exes/fh6-mac-fix` + verified persistent `<settings>` flags): `ParticleRateScale=0.100000`, `MegaTextureLowSpeedBudget=0.001000`, `MegaTextureHighSpeedBudget=0.001000`, `ParticlesQuality=VeryLow`, and `DeformableSnowQuality Active="0"`.
   - **Boot reset fix:** Sets `<UseDynamicOptimization value="0"/>` inside `<settings>` (in addition to `<selections>`) and keeps `UserConfigSelections` **writable** (`0644`). Do **not** set `chmod 444` or `chflags uchg`—FH6 rejects read-only/locked `UserConfigSelections` on startup.

---

## Installation

### Prerequisites
1. Install **CrossOver Preview 20261015** (`27.0.0.41073` X86/Rosetta), **native macOS Steam** (`/Applications/Steam.app`), **[NotProton](https://github.com/NotProtonNot/NotProton)**, and **[MacGameFix](https://github.com/MathiasKowoll/MacGameFix)**.
2. Open NotProton once so it patches `Steam.app` and clones `crossover-27.0.0.41073`.
3. Install **Forza Horizon 6** in native macOS Steam (`~/Library/Application Support/Steam/steamapps/common/ForzaHorizon6`). *(If you already downloaded it in a CrossOver Windows Steam bottle, close both Steam clients and move `ForzaHorizon6`, `appmanifest_2483190.acf`, `Steamworks Shared`, and `appmanifest_228980.acf` into `~/Library/Application Support/Steam/steamapps/`.)*
4. In Steam -> **Forza Horizon 6 -> Properties -> Compatibility**, select **NotProton Preview 41073** and launch once until the prefix (`compatdata/2483190/pfx`) is created, then quit the game.

### Install
Clone this repo, make sure Forza Horizon 6 is closed, and run `install.sh`:

```bash
git clone https://github.com/PranavDupati/FH6-Fanless-MacBook.git
cd FH6-Fanless-MacBook
chmod +x install.sh uninstall.sh
./install.sh
```

Then copy the launch options line printed by `install.sh` (from `configs/launch-options.txt`) into **Steam -> Forza Horizon 6 -> Properties -> General -> Launch Options**:

```text
STEAM_DYLD_INSERT_LIBRARIES= NOTPROTON_ENV_WINENCPU=8 NOTPROTON_ENV_WINEDEBUG=-all D3DM_MAX_FPS=30 MGF_FH6_ROSETTA_PACER=40 NOTPROTON_RAW_CONTROLLERS=0 NOTPROTON_ENV_WINE_SOFTWARE_ALU_BRIDGE=1 NOTPROTON_ENV_WINE_SOFTWARE_BRIDGE_RESUME=0 NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_CHAIN=1 NOTPROTON_ROSETTA_TRAP_BOOST=1 NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_STATS=0 %command%
```

*(Or quit Steam completely and run `./install.sh --apply-launch-options` to merge these flags into `localconfig.vdf` while preserving your existing launch options. Add `--hud` if you want the Metal Performance HUD enabled.)*

### Uninstall / Revert
Close Forza Horizon 6 and run:

```bash
./uninstall.sh
```

*(If your game is on an external drive, both `./install.sh` and `./uninstall.sh` automatically scan Steam's `libraryfolders.vdf`, or you can pass `--game-dir` and `--pfx` manually—see below.)*

---

## External Drive Guide

Because FH6 is ~170 GB, lots of MacBook Air owners run it off an external SSD. The default internal path (`~/Library/Application Support/Steam/...`) won't match external libraries, so keep these rules in mind:

1. **Format the external SSD as APFS** *(important)*
   - Avoid **exFAT / FAT32 / NTFS**. NotProton stores its runner prefix template next to your Steam library (`notproton-template`) using APFS cloning, and Wine relies on POSIX symlinks and file locks inside `pfx/dosdevices` that commonly break or stall on exFAT.
   - Use a USB-C / Thunderbolt **SSD** rather than an SD card or thumb drive—NotProton intentionally skips drives reporting `RemovableMedia=true` when auto-mapping drive letters.
2. **Where Steam puts everything on an external library (`/Volumes/<YourDrive>/SteamLibrary`)**
   - **Game folder (`GAME_DIR`):** `/Volumes/<YourDrive>/SteamLibrary/steamapps/common/ForzaHorizon6`
   - **Wine prefix (`PFX`):** Usually `/Volumes/<YourDrive>/SteamLibrary/steamapps/compatdata/2483190/pfx` *(Steam Play creates `compatdata` inside whichever Steam Library holds the game, though occasionally an older prefix stays on the internal SSD at `~/Library/Application Support/Steam/steamapps/compatdata/2483190/pfx`)*.
   - **Always internal:** Steam `localconfig.vdf`, `~/Library/Application Support/notproton/defaults-rosetta`, and NotProton's CrossOver runner remain on your internal Mac SSD.
3. **Grant macOS Removable Volumes access if prompted**
   - When Steam, Terminal, or Wine accesses `/Volumes/<YourDrive>` the first time, allow **Removable Volumes** access in macOS privacy prompts (or **System Settings -> Privacy & Security -> Files & Folders**).
4. **Running the installer on an external drive**
   - **Automatic:** `./install.sh` and `./uninstall.sh` check `~/Library/Application Support/Steam/steamapps/libraryfolders.vdf` automatically and find the external `ForzaHorizon6` folder and `2483190/pfx` prefix (and warn you if the drive isn't APFS).
   - **Explicit path flags (if Steam hasn't registered the folder yet or you keep `pfx` internal):**
     ```bash
     ./install.sh \
       --game-dir "/Volumes/<YourDrive>/SteamLibrary/steamapps/common/ForzaHorizon6" \
       --pfx "/Volumes/<YourDrive>/SteamLibrary/steamapps/compatdata/2483190/pfx"
     ```
     Use the same `--game-dir` / `--pfx` flags with `./uninstall.sh` when reverting.
5. **If you run MacGameFix / config commands manually instead of `install.sh`**
   - Set variables pointing to your external drive before running anything:
     ```bash
     export GAME_DIR="/Volumes/<YourDrive>/SteamLibrary/steamapps/common/ForzaHorizon6"
     export PFX="/Volumes/<YourDrive>/SteamLibrary/steamapps/compatdata/2483190/pfx"
     ```
   - Then pass `"$PFX"` as `MGVF_BOTTLE` and `"$GAME_DIR"` to MacGameFix (`MGVF_BOTTLE="$PFX" /Applications/MacGameFix.app/Contents/Resources/install-fh6-fix.sh "$GAME_DIR"`), and copy `configs/UserConfigSelections` into `"$PFX/drive_c/users/crossover/AppData/Local/ForzaHorizon6/LocalStorage_Shared/ForzaUserConfigSelections/UserConfigSelections"`.

---

## AI Agent Setup Prompt (For Beginners)

If you don't want to run terminal commands yourself, open your coding agent (Antigravity, Claude Code, Cursor, Codex, etc.) and copy-paste the prompt below. It tells the agent to inspect your Mac first, make backups, check for common gotchas, and apply everything from this repo safely.

```text
Set up Forza Horizon 6 (Steam AppID 2483190) on my Apple Silicon Mac using https://github.com/PranavDupati/FH6-Fanless-MacBook.

Before making any changes:
1. Check my Mac hardware (chip, CPU/GPU core count, RAM, macOS version) and display resolution.
2. Make sure Forza Horizon 6 (forzahorizon6.exe), any wineserver for AppID 2483190, and any stale CrossOver bottle Wine processes (winedevice.exe / steamwebhelper.exe left running in background bottles) are stopped. If Forza Horizon 6 is running, ask me to close the game before touching prefix or config files.
3. Verify the required tools are installed:
   - Native macOS Steam (/Applications/Steam.app)
   - CrossOver Preview 20261015 (27.0.0.41073, X86/Rosetta build)
   - NotProton (v1.2.8+) at /Applications/NotProton.app and ~/Library/Application Support/notproton
   - MacGameFix (v1.6.7+) at /Applications/MacGameFix.app
   If anything is missing, tell me exact download/setup steps and stop rather than guessing.
4. Verify Forza Horizon 6 is installed in native macOS Steam by checking ~/Library/Application Support/Steam/steamapps/libraryfolders.vdf (internal ~/Library/Application Support/Steam/steamapps/common/ForzaHorizon6 OR an external SSD library such as /Volumes/<Drive>/SteamLibrary/steamapps/common/ForzaHorizon6). If it is on an external drive, verify the drive is formatted as APFS (not exFAT/FAT/NTFS) and connected. If it is currently inside a CrossOver Windows Steam bottle instead, tell me and offer to move ForzaHorizon6, appmanifest_2483190.acf, Steamworks Shared, and appmanifest_228980.acf into native Steam on an APFS library once both Steam clients are closed.
5. Check whether the Wine prefix (.../steamapps/compatdata/2483190/pfx — either in the external Steam library containing FH6 or in internal ~/Library/Application Support/Steam/steamapps/compatdata/2483190/pfx) exists. If not, guide me to set FH6's compatibility tool to NotProton Preview 41073 in Steam, launch once until the prefix is created, and quit.

Once prerequisites and prefix are ready:
6. Clone https://github.com/PranavDupati/FH6-Fanless-MacBook into a clean folder and run ./install.sh (which auto-detects external libraries via libraryfolders.vdf, or pass --game-dir and --pfx explicitly if needed; backing up any existing files first). Verify every step succeeds:
   - defaults-rosetta has CX_GRAPHICS_BACKEND=d3dmetal, ROSETTA_ADVERTISE_AVX=1, WINEMSYNC=1, and D3DM_ENABLE_METALFX=1 (do NOT set WINEMSYNC=0 or D3DM_ENABLE_METALFX=0 on CrossOver 20261015-X86, as that triggers an FHE21 startup crash).
   - MacGameFix Rosetta Wine modules (engine-modules.sh --part=rosetta) and FH6 proxy (install-fh6-fix.sh) report "installed".
   - If system32/advapi32.dll matches advapi32-fh6-27.0.0.41073.dll PE exports, install the Xbox sign-in persistence fix and verify advapi32=native,builtin is set under Software\Wine\AppDefaults\forzahorizon6.exe\DllOverrides in pfx/user.reg.
   - Install configs/UserConfigSelections (keep UseDynamicOptimization value="0" in both <settings> and <selections>, ParticlesQuality="VeryLow", DeformableSnowQuality Active="0", ParticleRateScale="0.100000", MegaTexture*Budget="0.001000", and keep the file WRITABLE 0644 — NEVER chmod 444 or chflags uchg, or FH6 rejects it on launch). Adjust ResolutionWidth/ResolutionHeight only if I ask or my screen differs significantly from 1710x1112; keep NOTPROTON_ENV_WINENCPU matching my physical core count (e.g., 8 on an 8-core M3; ask before deviating from the repo defaults).
7. Ask me to close Steam completely so you can run ./install.sh --apply-launch-options (or give me the exact line from configs/launch-options.txt to paste into Steam -> Forza Horizon 6 -> Properties -> General -> Launch Options), ensuring these performance/loading flags are included:
   - STEAM_DYLD_INSERT_LIBRARIES= (disables Steam/NotProton's overlay-shim Metal 4->Metal 3 frame hook cleanly)
   - NOTPROTON_ENV_WINENCPU=8 (matches 8-core Macs for faster startup/loading decompression)
   - NOTPROTON_ENV_WINEDEBUG=-all (drops Wine stderr spam)
   - MGF_FH6_ROSETTA_PACER=40 (lowers Rosetta pacer contention/heat; tunable via C:\mgf\pacer.txt)
   - D3DM_MAX_FPS=30 (caps output for steady frame pacing)
8. Summarize all changes made, backups created, how to revert (./uninstall.sh), and remind me to close heavy background apps (especially browsers on 16 GB Macs) and verify "overlay disabled" in notproton-run.log plus Xbox sign-in & graphics persistence across two launches.
```

---

## Practical Notes & Limitations

- **Memory pressure on 16 GB:** Close browsers and heavy background apps before launching. Keep Environment Texture Quality at `Low` (the minimum) and don't wipe D3DMetal/Metal shader caches.
- **Steam Overlay disabled at launch:** `STEAM_DYLD_INSERT_LIBRARIES=` ensures NotProton logs `client staged no overlay renderer, overlay disabled`, eliminating `overlay-shim`'s Metal 4 → Metal 3 buffer wait and extra memory overhead.
- **Metal HUD shows `Composited` instead of `Direct`:** Expected on notched Retina displays with D3D12 flip-model borderless windows under Wine.
- **First Xbox sign-in:** After applying the `advapi32-fh6` fix, sign in once if prompted—subsequent launches should remember the session automatically.

---

## Credits

This repo wouldn't exist without the work done in these projects:

- **[NotProton](https://github.com/NotProtonNot/NotProton)** (`NotProtonNot/NotProton`) — native macOS Steam Play integration and CrossOver runner management.
- **[MacGameFix](https://github.com/MathiasKowoll/MacGameFix)** (`MathiasKowoll/MacGameFix`) — Rosetta `ntdll` exception dispatcher, `d3d12-fh6` D3DMetal 4 proxy, `notproton-rosetta-trap-boost.dylib`, and the `advapi32-fh6` Xbox sign-in fix.
- **[fh6-mac-fix](https://github.com/sliver-exes/fh6-mac-fix)** (`sliver-exes/fh6-mac-fix`) — hidden `UserConfigSelections` tweaks (`ParticleRateScale`, `MegaTexture*Budget`) and CrossOver/Wine FH6 documentation (originally focused on FEX/KosmicKrisp & Rosetta routes, adapted here for `20261015-X86` + D3DMetal).
- **[MetalHorizon-FH6-Mac-Launcher](https://github.com/alexandreunitypro/MetalHorizon-FH6-Mac-Launcher)** (`alexandreunitypro/MetalHorizon-FH6-Mac-Launcher`) — inspiration for Steam/Rosetta performance refinements (`WINEDEBUG=-all`, `WINENCPU=8`, pacer `40` sweet-spot tuning, and stripping overlay renderer hooks).
- **CodeWeavers CrossOver Preview** & **Apple Game Porting Toolkit / D3DMetal 4**.
