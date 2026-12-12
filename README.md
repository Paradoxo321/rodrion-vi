# Rodrion VI 2.1 (`v1.2.8gb`)

> **No game files, assets, or copyrighted title code are included in this repository or release.** You must supply your own Xbox Series title files (`game_scarlett_master.exe`).

**Rodrion VI 2.1** builds on the 40+ hour crash-free 8 GB foundation of 2.0 and adds a **native rendered GUI Launcher (`Rodrion-Launcher.exe`)**, **hardware auto-scaling** (unlocked full budgets on 12–16 GB+ GPUs and 8+ core CPUs while keeping 8 GB GPUs 100% safe), **Ray Tracing VRAM optimization**, **Old-Version Shader Cache Importer**, and **RDNA 4 / RX 9000 crash fixes** — with **zero shader recompilation** from 2.0 (`v1.2.6gb`/`v1.2.7gb`).

---

## Highlights (What's New in 2.1)

- **Native Rendered GUI Launcher (`Rodrion-Launcher.exe`):**
  - Clean dark Vice City neon WPF interface (no console menu!), multilingual (**Português BR / English / Русский**).
  - **Easy F10 & Performance Mode Configurator:** Switch between **Normal / Vice City / Lite / Custom**, Resolution, FSR/DLSS Upscaler, Texture Detail, Stream Budget, Traffic/Crowd Density, and Analog Keyboard Triggers before launching.
  - **Old-Version Shader Importer:** Explains where compiled shaders live (`cache\` folder containing `shaders\`, `pipelines\`, `dstorage\`, `warm-manifest-v1.bin`) and lets you **link your old cache folder instantly (0 GB copied)** or **copy** it into `.\cache` with a progress bar (plus optional save import).
- **Hardware Auto-Scaling (8 GB Safe + High-VRAM Unlocked):**
  - Automatically detects GPU VRAM (64-bit registry check) and CPU logical thread count in both Launcher and `launch.ps1`.
  - **`< 10 GB` VRAM (e.g. RX 6600 8 GB):** `stream_budget = 3500`, `LARP_TEXHEAP_MB = 16`, mip-tier LRU eviction, compact alias pool, and `subrender_workers = 5` on `<= 12` thread CPUs.
  - **`>= 10 GB` VRAM (e.g. RX 9060 XT / 7800 XT / RTX 4070+):** Unlocks full `6236 MB` Series X `stream_budget`, `LARP_TEXHEAP_MB = 32`, and `8` `subrender_workers` on `> 12` thread CPUs.
- **Intel XeSS Frame Generation `2x` Active by Default (`xess_fg = 2`):**
  - Pre-bundled Intel XeSS SDK v3.0.2 DLLs in `bin\xess\`. Can be toggled `off` anytime in Launcher → System or `options.ini` to use FSR FG / DLSS FG in F10.
- **RX 9000 (RDNA 4) Stability Fix:**
  - `fsr_fg_version` defaults to **`3.1`** (`3.1.6`), preventing the 105ms `DEVICE_REMOVED` crash seen when enabling FSR FG `4.0.2` on Radeon RX 9060 XT / RDNA 4 drivers.
- **Ray Tracing VRAM Optimizer (`rt.rs`) — 0% Shader Recompile:**
  - Automatically enables `D3D12_RAYTRACING_ACCELERATION_STRUCTURE_BUILD_FLAG_MINIMIZE_MEMORY`, `2 MiB` prebuilt BLAS slabs (vs `4 MiB`), and `256 MiB` positions sparse pool on `< 9 GiB` GPUs (~150–300 MB RT VRAM saved). *(Keep `ray_tracing = off` recommended on 8 GB GPUs for Story Mode.)*
- **GPU & Capture Fixes Included:**
  - `DynamicSlots::find_free_run` wrap-around fix from `vodka-rdna` (`descriptor\host.rs`) so descriptor runs straddling the ring cursor are always reclaimed.
  - **F6 Screenshots** now capture the **F9 Performance Overlay** (from `v1.2.7gb`).

---

## Quick Start

1. Download and extract **`Rodrion-VI-2.1.zip`** into any folder (e.g. `D:\Rodrion-VI-2.1\`).
2. Double-click **`Rodrion-Launcher.exe`** *(or `Rodrion-Launcher.cmd`)*.
3. Pick your language (**PT / EN / RU**) at the top bar.
4. On **Play & Hardware**, click **Browse...** to select your game folder (`game_scarlett_master.exe`).
5. *(Coming from 2.0 or an older build?)* Open the **Old Shaders** tab, select your old `Rodrion-VI-2.0` (or `cache\`) folder, and click **Link Folder (Instant)** — **no shader recompilation needed!**
6. *(First time ever?)* Click **Pre-Compile Shaders** on the Dashboard (or launch directly).
7. Click **PLAY — Xbox Series X** (recommended) or **PLAY — Xbox Series S** (lighter).

---

## Performance Modes (Launcher → Graphics & F10, or F10 In-Game)

| Mode | Description |
| :--- | :--- |
| **Normal** | Keeps stock console settings untouched. |
| **Vice City** | Balanced preset for dense Vice City areas — keeps sky/clouds intact while optimizing shadows, ambient lighting, and LODs. |
| **Lite** | Maximum FPS and lowest VRAM — `3500 MB` stream budget, **50% Traffic & Crowd Density**, lightest LODs and volumetrics. |
| **Custom** | Automatically activated whenever you adjust individual options. |

---

## In-Game Hotkeys

| Key | Action |
| :--- | :--- |
| **F10** | Open Settings Menu |
| **F9** | Toggle Performance Overlay (FPS, frame time, VRAM, live `stream_budget`, RT status) |
| **F6** | Save PNG screenshot into `screenshots\` (includes F9 overlay when visible) |
| **F7** | Toggle First-Person view |
| **R / U** | Analog keyboard triggers (`R` = LT, `U` = RT with smooth slow-release decay) |

---

## License & Credits

GPL-3.0-or-later. Based on `larp`, `larp-amd`, `VODKA`, `vodka-rdna`, `VIKit`, `LarpCity`, and `ATLAS`.
