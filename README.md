# FH6-Fanless-MacBook
Note: This repository is focused towards trying to make Forza Horizon 6 (Steam Version) as playable as possible on Apple Silicon chips which are present in fanless laptops such as MacBook Air. While this repository still supports higher end Macs, the focus of this repository is for those who have a MacBook Air and want to play Forza Horizon 6 at playable framerates and digestable visual quality.

Config, launch setup, and install script for getting the **Steam version** of **Forza Horizon 6** (`AppID 2483190`) running on a fanless Apple Silicon MacBook using **NotProton**, **CrossOver Preview (Rosetta/X86)**, and **MacGameFix**.

> **Tested hardware:** MacBook Air M3 (16 GB unified memory / 512 GB SSD, 10-core GPU, fanless) running macOS 27.3.  
> **Expectations:** With the settings in this repo, the game is somewhat playable and sits around **27–30 FPS** (locked to 30 FPS). Being a 16 GB fanless machine running a game whose minimum spec is 16 GB RAM + 4 GB dedicated VRAM, memory is still tight—so close browsers and background apps before playing.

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

| Dusk Road (`1710x1112`, ~29.9 FPS) | Wet Dirt Race (`1710x1112`, ~26.5 FPS) |
|---|---|
| ![Dusk road demo](screenshots/demo-1-dusk-road.jpg) | ![Wet race demo](screenshots/demo-2-wet-race.jpg) |

| Night Highway (`1710x1112`, ~27.6 FPS) | Open Highway (`1920x1200`, ~29.8 FPS) |
|---|---|
| ![Night highway demo](screenshots/demo-3-night-highway.jpg) | ![Open highway 1200p demo](screenshots/demo-4-highway-1200p.jpg) |

---

## What This Setup Changes (and Why)

1. **Rosetta NotProton defaults (`configs/defaults-rosetta`)**
   - Forces `WINEMSYNC=1` and `D3DM_ENABLE_METALFX=1` alongside `CX_GRAPHICS_BACKEND=d3dmetal` and `ROSETTA_ADVERTISE_AVX=1`.
   - *Why:* On CrossOver `20261015-X86` + MacGameFix `v1.6.7`, launching with `WINEMSYNC=0` or disabling MetalFX (`D3DM_ENABLE_METALFX=0` / `D3DM_MTL4=0` from ARM FEX guides) throws an `FHE21` crash before reaching the menu.
2. **Steam Launch Options (`configs/launch-options.txt`)**
   - `NOTPROTON_ENV_WINENCPU=6`: limits reported worker threads to ease CPU/thermal load on a fanless MacBook Air.
   - `D3DM_MAX_FPS=30`: enforces a clean 30 FPS ceiling in D3DMetal 4.
   - `MGF_FH6_ROSETTA_PACER=50`: keeps Rosetta's translation store trimmed so it doesn't stall every ~10 seconds.
   - `NOTPROTON_ENV_WINE_SOFTWARE_ALU_BRIDGE=1`, `NOTPROTON_ENV_WINE_SOFTWARE_BRIDGE_RESUME=0`, `NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_CHAIN=1`, `NOTPROTON_ROSETTA_TRAP_BOOST=1`, `NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_STATS=0`, `NOTPROTON_RAW_CONTROLLERS=0`: enables MacGameFix's anti-tamper exception handler without diagnostic log overhead.
3. **Xbox Sign-In Persistence (`advapi32-fh6`)**
   - MacGameFix ships `advapi32-fh6-27.0.0.41073.dll` (matching all 589 PE exports of CrossOver `27.0.0.41073`'s `advapi32.dll`), which fixes `CredEnumerateW("Xbl|DeviceKey*")` failing when the macOS keychain returns `STATUS_NOT_FOUND`.
   - MacGameFix's installer skips `20261015-X86` because only the ARM/FEX SHA-256 is in its check list, so `install.sh` verifies PE export parity and installs it per-app (`advapi32=native,builtin` for `forzahorizon6.exe`)—stopping the prompt that asks you to log into Xbox every launch.
4. **Graphics & Memory Config (`configs/UserConfigSelections`)**
   - **Resolution & Upscaling:** `1710x1112`, Fullscreen, DLSS/MetalFX **Performance** (`855x556` -> `1710x1112`), Sharpness `0.6`, Motion Blur `Long`, **30 FPS cap**, **VSync Off** (`PresentInterval=0`).
   - **Quality:** Very Low base preset, tweaked up where GPU headroom allows without blowing unified RAM: `CarLOD=Low`, `Environment Texture Quality=Low`, `Environment Geometry Quality=Low`, `Shadow Quality=Low`, `Shader Quality=Low`, `Lens Effects=Low`, `SSR=Off`.
   - **Hidden RAM/VFX reductions** (from `sliver-exes/fh6-mac-fix`): `ParticleRateScale=0.100000`, `MegaTextureLowSpeedBudget=0.001000`, `MegaTextureHighSpeedBudget=0.001000`.
   - **Boot reset fix:** Sets `<UseDynamicOptimization value="0"/>` inside `<settings>` (in addition to `<selections>`) and keeps `UserConfigSelections` **writable** (`0644`). Do **not** set `chmod 444` or `chflags uchg`—FH6 rejects read-only/locked `UserConfigSelections` on startup.

---

## Easy Installation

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
NOTPROTON_ENV_WINENCPU=6 D3DM_MAX_FPS=30 MGF_FH6_ROSETTA_PACER=50 NOTPROTON_RAW_CONTROLLERS=0 NOTPROTON_ENV_WINE_SOFTWARE_ALU_BRIDGE=1 NOTPROTON_ENV_WINE_SOFTWARE_BRIDGE_RESUME=0 NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_CHAIN=1 NOTPROTON_ROSETTA_TRAP_BOOST=1 NOTPROTON_ENV_WINE_SOFTWARE_EXCEPTION_STATS=0 %command%
```

*(Or quit Steam completely and run `./install.sh --apply-launch-options` to write it directly into `localconfig.vdf`. Add `--hud` if you want the Metal Performance HUD enabled.)*

### Uninstall / Revert
Close Forza Horizon 6 and run:

```bash
./uninstall.sh
```

---

## Practical Notes & Limitations

- **Memory pressure on 16 GB:** Close browsers and heavy background apps before launching. Keep Environment Texture Quality at `Low` (the minimum) and don't wipe D3DMetal/Metal shader caches.
- **Steam Overlay:** Disabling Steam In-Game Overlay for FH6 frees memory and avoids extra overlay hooks.
- **Metal HUD shows `Composited` instead of `Direct`:** Expected on notched Retina displays with D3D12 flip-model borderless windows under Wine; compositing overhead on M3 is minimal compared to the GPU cost of pushing native `2560x1664`.
- **First Xbox sign-in:** After applying the `advapi32-fh6` fix, sign in once if prompted—subsequent launches should remember the session automatically.

---

## Credits

This repo wouldn't exist without the work done in these projects:

- **[NotProton](https://github.com/NotProtonNot/NotProton)** (`NotProtonNot/NotProton`) — native macOS Steam Play integration and CrossOver runner management.
- **[MacGameFix](https://github.com/MathiasKowoll/MacGameFix)** (`MathiasKowoll/MacGameFix`) — Rosetta `ntdll` exception dispatcher, `d3d12-fh6` D3DMetal 4 proxy, `notproton-rosetta-trap-boost.dylib`, and the `advapi32-fh6` Xbox sign-in fix.
- **[fh6-mac-fix](https://github.com/sliver-exes/fh6-mac-fix)** (`sliver-exes/fh6-mac-fix`) — hidden `UserConfigSelections` tweaks (`ParticleRateScale`, `MegaTexture*Budget`), `WINENCPU`/pacer guidance, and CrossOver/Wine FH6 documentation (originally focused on FEX/KosmicKrisp & Rosetta routes, adapted here for `20261015-X86` + D3DMetal).
- **CodeWeavers CrossOver Preview** & **Apple Game Porting Toolkit / D3DMetal 4**.
