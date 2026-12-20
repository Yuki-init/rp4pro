# GPU scaling test and GPU clock lag (2026-12-14)

**Result:** the Mali-G77 runs Project Diva Extend (PSP) at 8x, 3840x2176, at 60 fps, also with the stock automatic clock control.
One played run at 8x on automatic stuttered and the next one with the GPU locked did not, but automated replays (3 of each) showed
**no difference between automatic and locked**. Checking the load every 16 ms instead of 50 ms makes it **much worse**.
**Keep the stock settings. There is nothing to send upstream.**

## Results
Song only (about 195 s), same song, played by hand, one run each. ISO, Force Real Clock Sync on, vsync on (60 fps cap).

| | 2x | 3x | 6x | 8x | 8x, GPU locked |
|---|---|---|---|---|---|
| Resolution | 960x544 | 1440x816 | 2880x1632 | 3840x2176 | 3840x2176 |
| Pixels, relative to 2x | 1 | 2.25 | 9 | 16 | 16 |
| Average fps | 59.89 | 59.89 | 59.90 | 59.76 | **59.90** |
| 1% low fps | 50.7 | 50.2 | 51.2 | 42.7 | **50.8** |
| 0.1% low fps | 37.8 | 35.6 | 41.4 | 28.4 | **38.3** |
| p99 frame time (ms) | 18.8 | 18.8 | 18.8 | 19.1 | 18.7 |
| Worst frame (ms) | 36.8 | 36.4 | 39.5 | 36.2 | 34.2 |
| Frames over 25 ms | 5 | 6 | 3 | **31** | **5** |
| GPU clock, average (MHz) | 471 | 509 | 664 | 799 | 836 |
| Time at 836 MHz | 22% | 24% | 26% | 65% | 100% |
| GPU temperature, start -> max (C) | 40 -> 43 | 44 -> 46 | 46 -> 50 | 50 -> 57 | 53 -> 58 |
| Busiest CPU core, average | 31% | 33% | 30% | 27% | 29% |

Setup: kernel `7.4.0-rc6-rp4-m5`, Valkyrie `1105ab52cdbf`, libretro-ppsspp 20261001 (Vulkan), gamescope on the panel, on charger.
The CHD and 1x runs are in `perf-project-diva.md`.

The table is one played run per column. Do not read the 8x automatic / locked difference as an effect: see below.

## GPU clock lag: tested, not confirmed
**The idea.** Automatic clock control reacts too late after a light moment, so heavy frames miss their slot.

**The test.** Same save state, 8x, no input, 75 s of the song (it covers 0:49 to 1:00, where the played run stuttered). 3 runs per
setting in mixed order. The first 10 s after loading the state are left out. Each value is one run.

| Setting | Slow frames (over 25 ms) | Average fps | 1% low fps | Clock changes per second |
|---|---|---|---|---|
| Automatic (stock: 350 MHz minimum, 50 ms) | 2, 1, 3 | 59.9 | 49.9, 51.1, 48.9 | 10 |
| Locked at 836 MHz | 1, 2, 1 | 59.9 | 50.7, 49.6, 51.0 | 0 |
| 614 MHz minimum | 5, 0, 3 | 59.9 | 47.0, 52.7, 49.2 | 10 |
| Load checked every 16 ms | **105, 73, 93** | 58.4 | 27.8, 28.5, 26.7 | **36** |

**What it shows**
- Automatic, locked and a higher minimum are the same within the run-to-run spread.
- Checking every 16 ms changes the clock 3.5 times as often and drops about one frame in 40. That points to a cost per clock
  change on this GPU, but the cost itself was not measured. Do not lower `polling_interval`.
- The 31 slow frames of the played run did not come back in 4 automatic replays (the trial run included). Their cause is unknown.

**Limits.** The replay has no button input, so an effect that only appears while playing is not ruled out. The end of the song was
not replayed. On battery, 3.5-3.6 V.

**How the stock control works** (panfrost_devfreq.c): load checked every 50 ms; over 45% busy it jumps to 836 MHz, under 40% it
drops to a clock that puts the same work at about 42% busy, so it normally keeps more than twice the needed speed in reserve.

## Not known
- The real ceiling: 10x was not run. 8x held 60 fps, so the limit is somewhere above it.
- How heavier games behave. This one is light on the CPU.

## Raw data
`rp4build/bench/results/diva-extend-*` (laptop, not in git). `song.py RUN...` prints these figures. `GPU_LOCK=1 ./start.sh ...` runs a
locked test and restores the clock range (350-836 MHz) afterwards. `rp4-ab` (device) replays the save state for a list of GPU
settings, `ab.py RUN...` prints the result. Runs: `results/ab1-*`.
