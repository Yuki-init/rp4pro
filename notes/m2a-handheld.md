# M2a handheld mode (2026-12-11): done, confirmed on the device

Boot -> rp4-handheld.service (user alarm, logind session on seat0/tty1, replaces getty@tty1)
-> /usr/local/bin/rp4-handheld-session -> gamescope --backend drm -W 750 -H 1334 -w 1334 -h 750 -- es-de.
ES-DE launches RetroArch cores; Home+Start in a game returns to ES-DE. Orientation, buttons and
the full launch/quit loop confirmed by hand (FFTA on mGBA, 60 fps flips).

## Packages (build/laptop/build-pkg.sh <dir> [local deps], output rp4build/out/pkg)
- build/pkg/freeimage: AUR freeimage 3.18.0-26, aarch64 (+ -fPIC: Makefile.gnu only adds it on x86_64).
- build/pkg/es-de-rp4: AUR emulationstation-de 3.5.0, aarch64, -DGLES=on (panfrost gives GLES 3.1/GL 3.1,
  desktop renderer needs GL 3.3); GLES1 include swapped for SDL_opengles2.h; -ljpegxr (ALARM libjxrglue
  is underlinked). Build: `build-pkg.sh es-de-rp4 freeimage`.
- Repo packages (rp4build/out/pkgcache-m2a, resolved against the device db): retroarch 1.22.2, ozone/xmb assets,
  core-info, slang shaders, cores mgba snes9x genesis-plus-gx nestopia gambatte pcsx-rearmed picodrive
  mupen64plus-next flycast beetle-pce-fast melonds. Install needs
  `pacman -U --disable-sandbox --overwrite '/usr/share/libretro/info/*'` (core-info vs pcsx-rearmed conflict).

## Config (build/laptop/deploy-m2a.sh; rootfs-m2a -> /, rootfs-m2a-alarm -> /home/alarm)
- GL: Valkyrie GL is EGL-only, GLX falls back to system Mesa = zink (GLXBadFBConfig for ES contexts).
  Session sets SDL_VIDEO_X11_FORCE_EGL=1 -> ES-DE on "Mali-G77 MC9 (Panfrost)".
- RetroArch: video_driver vulkan (Valkyrie), udev joypad, own autoconfig
  "Retroid Pocket Controller.cfg" (buttons in evdev order SOUTH EAST NORTH WEST TL TR SELECT START MODE
  THUMBL THUMBR DPAD_U/D/L/R; triggers analog Z/RZ 0..1500, sticks X/Y RX/RY +-1400).
  Menu Start+Select or Home+X; Home+Start quit; Home+R1/L1 save/load state; Home+R2 fast-forward.
- ES-DE: ROMs in /home/alarm/ROMs/<system>, data in /home/alarm/ES-DE. Pad picked up by SDL automatically.
- Text console back: `systemctl disable --now rp4-handheld`.

## Open
- No audio (M3): ES-DE and RetroArch run without sound.
- RetroArch core_info.cache write fails (/usr/share not writable for alarm): harmless, could point
  core_info_cache path at ~/.cache.
