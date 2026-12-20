# x86 games: FEX + GE-Proton (2026-12-15)

Two separate paths, both installed as packages built on the laptop (nothing built on the device):

| What | Package | Runs | Translation |
|---|---|---|---|
| Windows games (.exe) | `proton-ge-rp4` (GE-Proton11-19, **aarch64 build**) | `proton-ge Game.exe` | Wine, DXVK, VKD3D are native arm64 and talk to Valkyrie directly; only the game's x86 code is translated by the FEX DLLs bundled in Proton (`libwow64fex.dll` for 32-bit, `libarm64ecfex.dll` for 64-bit) |
| x86 Linux programs/games | `fex-emu-rp4` (FEX-2612.1) + rootfs `/opt/fex-rootfs` | `FEX ./game.x86_64` or `FEXBash` | everything under FEX; GL/EGL/Vulkan/drm thunked to the host libs (Valkyrie) |

The aarch64 GE-Proton does not use the `fex-emu-rp4` package at all. x86_64 GE-Proton under FEX was not set up:
the aarch64 build is the faster path.

## Build (laptop)
1. `build/laptop/40-make-fex-rootfs.sh`: x86_64+multilib Arch tree via `pacman --root` (geo.mirror.pkgbuild.com),
   in `rp4build/fex/x86-rootfs` + `out/fex-rootfs-x86_64.tar.zst` (~384 MB, 1.5 GB unpacked). Used twice: as the
   sysroot for FEX's guest thunks and as the guest RootFS on the device.
2. `build/laptop/build-fex.sh`: `build/pkg/fex-emu-rp4` in the aarch64 container, sysroot bind-mounted at /x86root
   (`build-pkg.sh` now takes extra nspawn args in `NS_EXTRA`).
3. `build/laptop/build-proton-ge.sh`: repacks upstream's prebuilt aarch64 release natively on the laptop
   (CARCH=aarch64 makepkg.conf; checks upstream's sha512).

## Install (device, over Wi-Fi: USB NCM stalls on big transfers)
`pacman -U fex-emu-rp4-*.pkg.tar.xz proton-ge-rp4-*.pkg.tar.xz` (no -Syu needed: all deps were already there) and
`tar -C /opt/fex-rootfs -I zstd -xf fex-rootfs-x86_64.tar.zst`. Global FEX config: /usr/share/fex-emu/Config.json
(RootFS=/opt/fex-rootfs, thunks GL/Vulkan/drm on). Proton: /usr/share/steam/compatibilitytools.d/GE-Proton,
launcher /usr/bin/proton-ge (prefix ~/.local/share/proton-ge/default, or PROTON_PREFIX=<dir> per game).

## Gotchas
- **FEX TUNE_CPU:** FEX defaults to `-mcpu=native`; in the qemu-user container that is the emulated CPU (Oryon), so
  pkgrel 1 contained ARMv8.4 `stlur` -> SIGILL on the MT6893, then a SEGV in FEX's signal handler (core dump took
  30 s per run). PKGBUILD pins `TUNE_CPU=cortex-a78` (A55 has the same ISA). Any FEX-style "native" tuning in the
  container is wrong for the device.
- **Thunk overlays on an Arch rootfs:** FEX assumed Fedora's lib64/lib layout for non-Debian rootfs, so nothing was
  redirected (x86 apps got x86 Mesa llvmpipe). `fex-0001-thunk-overlays-arch-multilib.patch`: lib/lib32 when
  /usr/lib32 exists.
- **Thunk calls with >= 7 args jumped to the stack canary** (vkCmdPipelineBarrier: SEGV at an address ending in 00).
  Arch clang enables the stack protector; `fex-0002-thunks-no-stack-protector.patch` (FEX issue #5878).
- FEX's x86 toolchain files don't pass the sysroot to the linker (their CI uses Debian cross gcc): the PKGBUILD appends
  `CMAKE_SYSROOT` to Data/CMake/toolchain_x86_{64,32}.cmake.
- makepkg's aarch64 CFLAGS leak into the x86 guest-thunk ExternalProject: unset in build().
- No 32-bit Vulkan thunk upstream (only GL/EGL for 32-bit guests).
- `CONFIG_BINFMT_MISC` is off in the kernel: x86 Linux binaries must be started with `FEX <binary>` (children are
  handled by FEX itself). Enable it in a future kernel to run them directly.
- FEXServer daemonizes and inherits stdout: over ssh, redirect output or the session hangs.
- Proton: Xalia (gamepad accessibility overlay) crashes without an SDL display; set `PROTON_USE_XALIA=0`. The
  "igd_faux ... igdext64.dll" copy error at prefix creation is harmless.
- Proton's GLX reports "failed to load driver: panfrost" (the Valkyrie GL env is not reaching wined3d's GL); D3D
  goes through DXVK/Vulkan, so this only matters for OpenGL Windows games.
- FEX's WaylandClient thunk aborts ("Unknown wayland event signature descriptor"): x86 Linux apps must use X11.
  The global Config.json sets guest `SDL_VIDEODRIVER=x11` and `XDG_SESSION_TYPE=x11` (strarray options take one
  string per key: repeat the key, a JSON array silently aborts the rest of the block).
- x86 `vulkaninfo` dies (SIGILL): it registers a debug-report callback, and the native driver calls that x86
  function pointer directly. Apps without debug callbacks are fine. x86 `glxinfo` fails its core-profile probe with
  GLXBadFBConfig, but glxgears renders.
- Native GLX under Xwayland also prints "failed to load driver: panfrost" and falls back to Zink on Valkyrie; that is
  the system's existing GL setup, not FEX.
- From a desktop terminal/ssh use `DISPLAY=:0` (Xwayland); /root/as-alarm runs in the Hyprland session.

## Verified
- FEX (fex-emu-rp4 2612.1-5): x86-64 uname/python3/bash from the rootfs; x86 vkcube (X11) 600 frames in 10.3 s on
  "Mali-G77 MC9 (Valkyrie)" (native: 10.0 s, both vsync-bound); x86 glxgears 60 fps through the GL thunk.
- GE-Proton: 32-bit x86 `cmd.exe` (syswow64, via libwow64fex) and x86-64 `cmd.exe` (via libarm64ecfex) run a batch
  file and report `x86` / `AMD64`. Vulkan instance on Valkyrie comes up.
- Not yet: a real game, DXVK rendering in Proton, launching from gamescope/handheld mode, ES-DE integration.
