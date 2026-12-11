# Desktop mode as Omarchy (2026-12-11)

Desktop mode now runs the real Omarchy, installed selectively from Omarchy's aarch64 repo, rather than our own
Hyprland/waybar/fuzzel setup. Handheld mode (gamescope + ES-DE) is unchanged.

## What is installed
- `[omarchy]` repo (https://pkgs.omarchy.org/edge/$arch) above [core], as on Omarchy aarch64. The omarchy-keyring
  bootstrap: its own package signature needs the keyring, so the keyring files are extracted, `pacman-key --populate
  omarchy` runs, the extracted files are deleted, and then the package is installed. Done in build/omarchy-setup.sh.
- The `omarchy` package plus about 60 packages from install/omarchy-base.packages (list in build/omarchy-setup.sh). Left
  out: docker/podman, libreoffice, CJK input methods, dev toolchains, cups, local AI, kmscon,
  the Omarchy plymouth/splash/greetd setup.
- greetd and plymouth come in as dependencies but stay **disabled**: rp4-desktop.service / rp4-handheld.service own
  tty1, and rp4-hdmi / rp4-usbc switch between them.
- Swaps: ttf-jetbrains-mono-nerd -> ttf-jetbrains-mono-nerd-basic, jack2 -> pipewire-jack.
- omarchy-settings rewrites /etc/os-release (NAME=Omarchy) and /etc/nsswitch.conf (mdns_minimal through
  nss-mdns + avahi). Its resolved drop-in turns resolved's own mDNS off, so avahi-daemon is enabled for rp4pro.local.
- Its install hook printed "Temporary Omarchy sudo grants remain ...". Effect: no passwordless-sudo grants. Harmless.
- Arch mesa from [omarchy] (26.3.1-3.1) still renders with llvmpipe on the G77, so GL keeps coming from
  /opt/valkyrie-gl (see below).

## Session
- rp4-desktop-session runs `uwsm start -g -1 -e -D Hyprland hyprland.desktop`, the same command as Omarchy's
  omarchy.desktop session.
- uwsm does not read /etc/profile.d, so `~/.config/uwsm/env.d/50-rp4pro` sources valkyrie-gl.sh and sets
  AQ_DRM_DEVICES=/dev/dri/card1 and LIBSEAT_BACKEND=seatd.
  `omarchy-hyprland-software-rendering` writes no marker, which means hardware rendering.
- Stopping rp4-desktop (the mode switch) stops the whole uwsm session: Hyprland, quickshell, padmouse and wvkbd.
  Tested in both directions: desktop -> handheld -> desktop.

## Per-user files (build/rootfs-omarchy-alarm, laid over /etc/skel)
- hypr/monitors.lua: DSI-1 750x1334@60, transform 3. DP-1 and others use Omarchy's auto setting or the monitor panel.
- hypr/input.lua: touchdevice transform 3, mapped to DSI-1.
- hypr/autostart.lua: rp4-padmouse and wvkbd, via o.launch_on_start.
- The old configs are kept in ~alarm/.config-pre-omarchy.
- Theme: `install/user/theme.sh`, run as alarm inside the session, sets Tokyo Night. It needs qt6-imageformats for the
  .webp wallpapers; without it the background is black.
- First-run's "enable user systemd units" step fails because bt-agent, owed and fcitx5 aren't installed. Harmless; it
  retries at each login.

## Gamepad (rp4-padmouse) to Omarchy keys
- Start: Super+Space (Omarchy menu).
- Home: Super+W (close window).
- R1 / L1: Super+Tab / Super+Shift+Tab (next / previous workspace).
- Y: on-screen keyboard.
- L2 held: Super.

## Networking: NetworkManager with the iwd backend
- /etc/NetworkManager/conf.d/10-rp4pro.conf: wifi.backend=iwd. usb0 and p2p0 are unmanaged.
- systemd-networkd keeps only 20-usb0.network (USB gadget link, SSH at 10.55.0.1). 25-wlan0/en/eth moved to
  /root/networkd-pre-nm on the device.
- NM picked up iwd's saved network by itself, and DHCP gave the same IP (192.168.1.204).
- Switching remotely over Wi-Fi: /root/nm-switch.sh, which arms a rollback timer that undoes the change after 180 s
  unless /root/nm-ok exists.

## Debug helper
build/tools/as-alarm (on the device in /root/as-alarm) runs a command as alarm inside the live Hyprland session:
`/root/as-alarm "omarchy restart shell"`, `/root/as-alarm "grim -o DSI-1 /tmp/s.png"`.

## Built-in panel off while a USB-C monitor is connected
- build/rootfs-m2a/usr/local/bin/rp4-panel-auto, started from hypr/autostart.lua, listens on Hyprland's socket2.
- On monitoradded/monitorremoved:
  - If a DP-* monitor is active: `omarchy-hyprland-monitor-internal off`. This is Omarchy's own toggle: the
    internal-monitor-disable flag, a reload and a notification.
  - Otherwise: `omarchy-hyprland-monitor-internal recover`.
- Omarchy only does this itself on a laptop with the lid shut. It already treats DSI-1 as internal.
- micro-HDMI mirrors DSI-1 in hardware, so the panel stays on there.

## Switching modes by hand (AUTO_MODE=0)
- /etc/rp4-hdmi.conf AUTO_MODE=0: plugging or unplugging a cable no longer switches modes, and boot always starts in
  handheld mode. The panel-backlight handling for micro-HDMI is still active.
- `rp4-mode desktop|handheld|status` (/usr/local/bin) runs `systemctl start --no-block` on the other mode's unit; the
  two units conflict, so the running session ends. /etc/polkit-1/rules.d/50-rp4-mode.rules lets alarm start
  rp4-desktop/rp4-handheld without a password.
- ES-DE: ~/ROMs/tools/"Desktop Mode (Omarchy).sh", in a custom "Tools" system (~/ES-DE/custom_systems/es_systems.xml; the linear
  theme has tools artwork).
- Hyprland/Omarchy: ~/.local/share/applications/rp4-handheld.desktop, "Handheld Mode (ES-DE)", in the app launcher.
- Tested over SSH as alarm: handheld -> desktop -> handheld.

## Kexec chainload toward linux-omarchy (2026-12-11)
- boot_b initramfs (build/initramfs-m3/init, kexec_next) can kexec a kernel from the SD root: one-shot, armed by
  RP4BOOT/rp4-kexec/arm, config /boot/rp4-kexec.conf (KERNEL, optional INITRD, DTB, CMDLINE). It writes
  rp4-kexec/pending before the jump. Whatever boots next and finds it boots normally (last-pending, last-reached),
  so a bad kernel costs at most one long-press. Without the arm file nothing changes.
- kexec binary and libs come from the build container's kexec-tools (files.list), plus fdtput/libfdt from dtc.
- The next kernel must get LK's /chosen/atag,devinfo (chip calibration). Without it the LVTS sensors fail
  (-ENODATA), only board-thermal registers, and pwm-fan runs at full ("full until a thermal zone binds"). Our
  kernel has it only in the live tree, not /sys/firmware/fdt. So the loader copies /sys/firmware/fdt (or the
  config's DTB), adds atag,devinfo from /proc/device-tree with fdtput and passes it with `kexec -c --dtb`.
  -c is required: kexec-tools otherwise tries kexec_file_load first, which on arm64 ignores --dtb.
- Works (kernel #22, 2290ce43, kexec into a copy of itself): screen, sound, Wi-Fi, BT, GPU, 8 CPUs, all 18
  thermal zones, fan at its normal speed.
- Two kernel fixes were needed (kernel fork rp4-m4u):
  - mtk_drm_shutdown leaves the display running when kexec_in_progress: the driver can only adopt a running pipe.
    A clean shutdown gave a black screen and CMDQ timeouts.
  - cmdq_shutdown stops every GCE thread on kexec. Without it, the display loops kept firing the GCE IRQ,
    the next kernel's handler did not clear it (usage 0), and CPU0 soft-locked (panic, reboot).
- A full-system `systemctl kexec` (Wi-Fi/GPU/audio loaded) hung hard before the fixes; not retested since.
- Automatic mode (kernel #23, 9a87bf83): jumps on every boot while /boot/rp4-kexec.conf exists and
  RP4BOOT/rp4-kexec/disabled does not. The loader adds /chosen/rp4,kexec-id to the passed tree; the kernel
  carries it into the live tree (setup.c), so the target's initramfs never chains again and
  rp4-kexec-confirm.service (multi-user) removes `pending` and writes `last-ok`. A leftover `pending` at the
  next boot means the jump was never confirmed: the loader logs it to failures.log, writes `disabled` and boots
  boot_b's kernel. Tested both paths 2026-12-11. Control: `rp4-kexec status|enable|disable` (root).
- Left DISABLED for now: the only target is a copy of the same kernel. Enable once linux-omarchy-rp4pro exists.
- One kexec boot lost the USB network link (laptop enumerated but no carrier); re-binding the gadget UDC fixed
  it. Not seen on other kexec boots. Watch for it.
- Testing an unconfirmed boot: `systemctl disable rp4-kexec-confirm` (mask fails: the unit file is in /etc).
- The target kernel must keep the display/GCE assumptions above (it adopts the loader's running display) and the
  UFS blacklist/RO lock.

## Emulators and test games (2026-12-11)
- Cores added (pacman): beetle-psx(-hw), duckstation, ppsspp (omarchy repo), dolphin, mame, fbneo-git (omarchy repo),
  scummvm, beetle-pce, yabause; plus standalone stella (no ARM libretro-stella). 21 cores in /usr/lib/libretro.
- ES-DE alternative emulators (gamelists/<sys>/gamelist.xml): atari2600 -> Stella (Standalone), saturn -> Yabause
  (Beetle Saturn is not packaged for ARM).
- BIOS from the owner's library -> ~/.config/retroarch/system (PS1 scph55xx, Saturn, Mega CD, syscard3, neogeo.zip,
  dc/, gba_bios, dolphin-emu/, PPSSPP/). Proprietary: never commit.
- ES-DE "Emulators" system: ROMs/emulators/{RetroArch,Stella}.sh (overlay rootfs-omarchy-alarm) to open the
  emulators' own settings.
- 43 cartridge games copied for testing (owner's library, never commit).
- USB NCM link stalls on bulk transfers (rsync stopped dead at 74 MB twice); Wi-Fi copies fine. Small ssh traffic over
  USB works. Not investigated yet.
