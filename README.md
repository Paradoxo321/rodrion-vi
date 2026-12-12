# Rodrion VI 2.0 (v1.2.6gb — 8 GB VRAM Stable Edition)

> **No game files, assets, or copyrighted title code are included in this repository or release.** You must supply your own Xbox Series title files (`game_scarlett_master.exe`).

**Rodrion VI 2.0** is a heavily tuned, **fully playable and beatable** Windows D3D12 compatibility build (based on `larp` / `larp-amd`, GPL-3.0-or-later) engineered specifically for **8 GB VRAM GPUs** and **6-core / 12-thread CPUs** — tested for **40+ hours** (including continuous 8h30m+ sessions with **0 crashes** and **0 VRAM overflows**) on an **AMD Ryzen 5 4500 + Radeon RX 6600 (8 GB VRAM) + 16 GB RAM**.

---

## Highlights (What's New in 2.0)

- **Zero VRAM Overflow Guarantee on 8 GB GPUs:**
  - Smart **Mip-Tier LRU Eviction** (evicts fine mips before coarse base mips) + dynamic headroom scaling (`192–640 MiB`) + over-budget idle pool reclaim.
  - Alias-pool overlap limit automatically disabled on `< 9 GiB` DXGI-budget (8 GB) GPUs to keep the shared alias pool at **`~596 MB`** instead of `1284 MB` (**~688 MB VRAM saved**), while keeping `Priority::Critical` residency.
  - Includes **`clear-vram.cmd`** to safely free background VRAM before playing.
- **Smooth High-Speed Driving & Fast Texture Streaming:**
  - DirectStorage unlocked: **Overlapped I/O** enabled by default, **NORMAL** worker priority, **48 MiB** staging, and **6 decompression workers** on `<= 16 GB` RAM systems.
  - **2 Foreground PSO workers** after `drawn` hold to eliminate 0.5–1s driving hitches, plus **Heat-Haze pass skipped** by default (`LARP_HEAT_HAZE=1` restores).
- **CPU Hot-Path Optimizations (VIKit v0.2.0 + VODKA Sprint 2):**
  - Tight carry run in `State::stand()` (`LARP_FAST_STAND=0` opt-out), thread-local barrier coalescing scratch, single-lock empty `texevents::take()`, cache-line padded `heapfeed` shards, deferred multi-threaded command lists (`thin.rs`), and `x86-64-v3` + fat LTO compilation.
- **Near-Instant Warm Startup (~10–15s):**
  - **Warm Pipeline Manifest (`warm-manifest-v1.bin`)** skips ~97% of already-cached graphics pipelines on disk after the first run, paired with physical RAM + pagefile compile headroom throttling (`#239` / PR `#209`).
- **Pre-bundled Upscaling & Frame Generation:**
  - **Intel XeSS Frame Generation v3.0.2** (pre-bundled in `bin\xess\`, `2x` enabled by default for smooth ~40–50 FPS on RX 6600), **AMD FSR 3.1/4.1**, and **NVIDIA DLSS** support.
- **Simple Multilingual Launcher (`Rodrion-Launcher.cmd`):**
  - Built-in **Português (BR)**, **English**, and **Русский** console launcher to configure the game folder, pre-compile shaders, toggle Ray Tracing / Frame Gen / FPS / Stream Budget, clear VRAM, and view all modes & controls.

---

## Quick Start

1. Download and extract **`Rodrion-VI-2.0.zip`** from the [Releases](https://github.com/Paradoxo321/rodrion-vi/releases) page into any folder (e.g. `D:\Rodrion-VI-2.0\`).
2. Double-click **`Rodrion-Launcher.cmd`**.
3. Choose your language (**Português / English / Русский**).
4. Select **`[3]` Configure Game Folder** and point to the folder containing `game_scarlett_master.exe`.
5. *(Recommended on first run)* Select **`[4]` Pre-compile Shaders** (or just launch directly).
6. *(Recommended for 8 GB GPUs)* Select **`[7]` Clear VRAM**, then **`[1]` Play — Xbox Series S**.

---

## Ray Tracing (ON vs OFF) on 8 GB GPUs

- You can toggle **Ray Tracing (`ray_tracing = off / on`)** anytime from **`Rodrion-Launcher.cmd` → `[5]` Configure Options** or in `options.ini` *(no shader recompile required!)*.
- **Recommendation for 8 GB VRAM GPUs:** Keep **`ray_tracing = off`** if you plan to play through **Story Mode**. Turning RT OFF frees **~800–1000 MB of VRAM**, avoids RDNA 2 `0x887A0006` device-hung crashes in long sessions, and activates the lightweight RT-off indirect lighting & reflection stand-in.

---

## Performance Modes (F10 Menu → Performance → Mode)

| Mode | Description |
| :--- | :--- |
| **Normal** | Keeps your current settings untouched. |
| **Vice City** | Balanced preset tuned for dense Vice City areas — keeps high stream budget and sky/clouds quality while optimizing shadows, water, and LODs. |
| **Lite** | Maximum FPS and lowest VRAM usage — sets `stream_budget` to `3500 MB`, reduces **Traffic & Crowd Density to 50%**, and uses the lightest tested LOD/volumetric settings. |
| **Custom** | Automatically activated whenever you tweak any individual slider inside F10. |

---

## In-Game Hotkeys & Controls

| Key | Action |
| :--- | :--- |
| **F10** | Open Settings Menu (FSR/DLSS Upscaler, Performance Modes, live `stream_budget`, Traffic/Crowd Density sliders, EV Exposure, 20/30/40/60 FPS cap). |
| **F9** | Toggle Performance Overlay (FPS, frame time, VRAM, live `stream_budget`, RT status). |
| **F6** | Save PNG screenshot into `screenshots\`. |
| **F7** | Toggle First-Person view. |
| **R / U** | Analog keyboard triggers (`R` = LT, `U` = RT with smooth slow-release decay — great for controllers without analog triggers). |

---

## Verified Build Info

- **Binary:** `bin\larp.exe` (`14,538,240 bytes`, Windows x64 MSVC, `-C target-cpu=x86-64-v3`, fat LTO)
- **SHA-256:** `07C37BCB3ECC7C5F71BAFF9553C05944ED022B8A1DFCBFA303016666E5A8190A`
- **Workspace Tests:** `510 passed, 0 failed, 22 ignored`
- **License:** GPL-3.0-or-later (see `LICENSE` / upstream `larp`, `larp-amd`, `VODKA`, `VIKit`, `LarpCity`, `ATLAS` credits).
