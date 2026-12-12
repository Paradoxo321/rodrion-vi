Rodrion VI 2.1 (v1.2.8gb)
===========================

1. Double-click Rodrion-Launcher.exe (or Rodrion-Launcher.cmd) to open the GUI Launcher
   (English / Portugues BR / Russian).
2. Set your game folder containing game_scarlett_master.exe (saves to game-dir.txt).
3. Coming from v2.0 or an older build?
   Open the "Old Shaders" tab in the Launcher, select your old folder (or its cache\ subfolder),
   and click "Link Folder (Instant)" or "Copy Shaders" — zero recompilation needed!
4. Click "PLAY - Xbox Series X" (or "Xbox Series S" for lighter resource usage).
   (series-x.cmd, series-s.cmd, configure.cmd, and clear-vram.cmd also work standalone.)

Defaults in 2.1:
- Intel XeSS Frame Generation 2x ON by default (xess_fg = 2 in options.ini).
- FSR FG version pinned to 3.1 (fixes RX 9000 / RDNA 4 105ms driver crash if using FSR FG).
- Ray Tracing OFF by default + v2.1 RT VRAM Optimizer when ON (MINIMIZE_MEMORY + 2 MB slabs +
  256 MB sparse pool on <9 GiB GPUs).
- Hardware auto-scaling (stream_budget = auto, texheap_mb = auto, subrender_workers = auto):
  * <10 GB VRAM: 3500 MB stream budget, 16 MB TexHeap pools.
  * >=10 GB VRAM: Full 6236 MB stream budget, 32 MB TexHeap pools.
  * <=12 CPU threads: 5 subrender workers; >12 CPU threads: 8 subrender workers.

In-game hotkeys:
- F10: Settings menu (Modes: Normal / Vice City / Lite / Custom, FSR/DLSS, densities, FPS cap)
- F9: Performance overlay (FPS, frametime, VRAM, live stream_budget, RT status)
- F6: PNG screenshot to screenshots\ (captures F9 overlay as well)
- F7: Toggle First-Person view
- R / U: Smooth analog keyboard triggers (R = LT, U = RT)

License: GPL-3.0-or-later.
