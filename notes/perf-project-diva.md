# Performance: Project Diva Extend (PSP), 2026-12-13/14

**Result:** use an ISO, 2x, Force Real Clock Sync on. The CHD copy caused a ~45 ms hitch every 3.5 s. The ISO does not.

## Setup
- Kernel `7.4.0-rc6-rp4-m5` (branch rp4-m4u-7.4), Valkyrie `1105ab52cdbf` (sha256 prefix; upstream 10be7e574 + our 2 patches).
- RetroArch, `libretro-ppsspp` 20261001.194250.g604333e99827-1, Vulkan, vsync on, in gamescope on the panel (1334x750, 60 Hz).
- Same song each time, played by hand, one run per configuration. Numbers cover only the song window (about 195 s).

## Results (song only)
| | 1x CHD | 2x CHD | 2x CHD + sync | 2x ISO + sync |
|---|---|---|---|---|
| Average fps | 59.69 | 59.65 | 59.40 | **59.89** |
| 1% low fps | 29.5 | 28.8 | 30.8 | **50.7** |
| 0.1% low fps | 19.1 | 18.9 | 18.6 | **37.8** |
| p99 frame time (ms) | 22.4 | 22.8 | 19.0 | 18.8 |
| Worst frame (ms) | 57.9 | 59.3 | 59.7 | 36.8 |
| Frames over 25 ms | 60 | 72 | 56 | **5** |
| Regular 3.5 s hitches | 56 | 56 | 56 | **0** |
| GPU clock avg (MHz, max 836) | 384 | 468 | 467 | 500 |
| Time at max GPU clock | 7% | 19% | 22% | 28% |
| Busiest CPU core | 24% | 32% | 26% | 31% |
| Max GPU temperature (C) | 45 | 45 | 47 | 43 |
| Battery current avg (mA) | -1019 | -1076 | -1104 | +804 (charging) |

"Sync" = Force Real Clock Sync (`ppsspp_force_lag_sync`).

## Findings
- The game reads a chunk of its file every ~3.5 s during a song. With the CHD (LZMA, 2 KB hunks) each read stalled a frame.
  The data was already in RAM (no SD reads during the song), so the cost is decompression, not the card. With the ISO the
  same 56 reads happen and no frame stalls.
- Resolution is not the cause: 1x and 2x hitch identically.
- Real clock sync makes frame pacing steadier (spread between hitches about 0.9 ms instead of 2.2 ms). With the CHD the game
  then ran about 0.9% slow (194.8 s against 193.1 s for the same stretch); with the ISO it does not.
- Higher scales (3x to 8x) and GPU clock lag: `perf-gpu-scaling-and-clock-lag.md`.

## Limits
- One run each, played by hand. The ISO run was on charger, the others on battery at 3.5-3.6 V, so do not compare its battery
  and temperature values with the rest.
- Not tested: the other CHD games (Project Diva, Project Diva 2nd, Toradora). They may have the same hitch.

## Changes on the device
- ISO made from the CHD with `chdman extractdvd` (SHA1 matches the CHD's data SHA1), now named `Project Diva Extend (ISO).iso`.
  Both files are in ~/ROMs/psp.
- PPSSPP defaults set to 2x + sync in `~/.config/retroarch/config/PPSSPP/PPSSPP.opt` (previous file: `PPSSPP.opt.bak`).
  They apply to every PSP game. A rebuilt card keeps them: PPSSPP.opt is in build/rootfs-card-alarm (2026-12-20).
- `/usr/local/bin/rp4-bench` and `rp4-iolog` (recorders), runs in /home/alarm/bench.

## Method and raw data
- `rp4build/bench/` (laptop, not in git): `start.sh` starts a run, `analyze.py RUN_DIR` prints a timeline,
  `summary.py` rebuilds `results/summary.csv`. Per run: MangoHud frame log, 1 Hz clocks/load/temperatures, settings, logs;
  `io.csv` (20 Hz file reads) for all but the first 2x run.
- MangoHud does not log with `no_display`; use `fps_only`.
- Do not use `gamescopectl screenshot`: it crashed gamescope (SIGSEGV in Valkyrie's panvk_AllocateMemory).
