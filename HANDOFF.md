# RP4 Pro Linux: handoff (updated 2026-12-11, end of day)

Project: mainline Linux + Arch Linux ARM on a Retroid Pocket 4 Pro (MT6893 / Dimensity 1100). Two modes planned:
handheld = gamescope + console-style frontend; docked = Hyprland/Omarchy desktop. USB-C video and micro HDMI
output are priorities. Full plan: `OMARCHY-RP4PRO-PLAN.md`. Discord write-up: `WRITEUP-omarchy-discord.md`.

## Start here: state at the end of 2026-12-11
**Running:** boot_b = kernel build #23 (`rp4build/out/boot-linux-m3-9a87bf83.img`; each build is also kept as
`boot-linux-m3-<sha8>.img`). Kernel source: `rp4build/linux`, branch `rp4-m4u`, pushed to the fork
(Yuki-init/rp4pro-linux) at 99f4cb1c5. Project repo (Yuki-init/rp4pro, main) is pushed and clean.
Handheld mode (gamescope + ES-DE) is the default; switch with ES-DE Tools > Desktop Mode, or the Omarchy app
launcher > Handheld Mode (ES-DE).

**Reaching the device:** `ssh root@10.55.0.1` (USB) or `root@192.168.1.204` (Wi-Fi). `/root/as-alarm "<cmd>"` runs
a command in the live Hyprland session.

**Fixed today:**
- Sound: speaker-amp bus i2c7 at 100 kHz (it NACKed at 400 kHz). Speaker gain is unchanged: Headset Volume pinned
  at -10 dB, ADDA 8000, software volume. A mic sweep showed the top ~15% of the slider limits and distorts; the owner
  is fine with it.
- Battery: not low (Android showed 99%); our Linux estimate is wrong.
- Kexec chainload toward linux-omarchy works: notes/omarchy.md "Kexec chainload". Loader in the boot_b initramfs,
  automatic with confirm-or-fallback, `rp4-kexec status|enable|disable`. Kernel fixes: display kept running and
  GCE threads stopped across kexec; /chosen/rp4,kexec-id carried over. The loader passes LK's atag,devinfo in an
  explicit DTB with `kexec -c` (without it the thermal sensors fail and the fan runs at full).
  Currently DISABLED (its only target is a copy of the same kernel).
- Emulators: 21 RetroArch cores + standalone Stella, BIOS files, 43 test cartridge games, and an ES-DE "Emulators"
  system (RetroArch/Stella settings). Disc games not copied yet. Notes: notes/omarchy.md "Emulators".

**Open:**
- Linux battery estimate far too low (rp4pro-adc-battery: 2% at 3.61 V under load).
- USB NCM link stalls on bulk transfers (rsync stops at ~74 MB); copy large files over Wi-Fi. Once, a kexec boot
  had no USB carrier until the gadget UDC was re-bound.
- Backlight off with a monitor attached (kernel fix flashed in #15) still to be confirmed by the owner.
- PD charging/passthrough (USB-C) not done.
- A full-system `systemctl kexec` (Wi-Fi/GPU/audio up) hung hard before the display/GCE fixes; not retested.

**Next:**
1. Package `linux-omarchy-rp4pro`: our tree moved onto Omarchy's 7.3.6 with its aarch64 patches and
   config.aarch64 plus an RP4 fragment (model: linux-omarchy-cix in omacom/omarchy-pkgs). Install to the SD card's
   /boot with an initramfs. Keep the display/GCE kexec fixes, the rp4,kexec-id carry-over and the UFS blacklist and
   RO lock. Then point /boot/rp4-kexec.conf at it (KERNEL, INITRD, DTB, CMDLINE with the UFS blacklist) and run
   `rp4-kexec enable`.
2. Fix the battery estimate.
3. Look into the USB NCM stall.

**Rules that bit us (read "Device facts and gotchas" too):**
- Never `fastboot boot`: LK panics and falls back to Android. Recover with Android Settings > Run script >
  10-reboot-to-linux-once.sh, then flash boot_b and `fastboot set_active b`.
- Flashing boot_b needs the owner's OK each time.
- Don't force a reboot (sysrq b): it can fall back to Android. A panic reboot (panic=10) and a power long-press have
  both come back to Linux today.
- `pkill -f` patterns can kill your own ssh session; kill by PID.
- The ES-DE/ROM/BIOS content is the owner's: never commit it. Same for device-backup/, the private ssh key and
  proprietary firmware.

## Rebuilding the SD card (2026-12-12)
All in `build/laptop/`, on the laptop, offline. Replaces 33/34 + the steps that were done by hand over ssh.
1. `35-capture-card.sh <mounted root>`: records a working card (mount it with `udisksctl mount -b /dev/sdX2 -o ro,noload`).
   Writes `build/card/packages.lock` (728 exact versions, in git) and, local only, `rp4build/card/{pkgs,home.tar,local.tar}`.
   Re-run it after changing packages or settings on the device. Keep `rp4build/card/pkgs`: the repos only carry the newest versions.
2. `36-build-card-image.sh`: builds `rp4build/out/card-root.ext4` in a user namespace (no sudo, about 3 min).
   `PERSONAL=0` leaves out ROMs, BIOS, settings and theme.
3. `sudo 37-write-card.sh /dev/<disk>`: ERASES the card, writes it and verifies it by reading back.
Compared file by file with the working card on 2026-12-12: same except per-device state. Not yet booted on the device.
Not carried over (root-only on the card): Wi-Fi networks, Bluetooth pairings, changed passwords (default alarm/alarm, root/root;
ssh is key-only). ssh host keys are new: `ssh-keygen -R 10.55.0.1` first. Kernel modules must match boot_b (now 9a87bf83).

## Where things are on this laptop (moved 2026-12-11 to ~/Projects/RP4Linux/; scripts updated)
- `~/Projects/RP4Linux/rp4pro/` this project: plan, docs, `build/` scripts, `device-backup/` (full partition dump, SHA256SUMS verified;
  `device-backup/wifi/` holds plaintext Wi-Fi passwords, keep private).
- `~/Projects/RP4Linux/rp4build/` work dir: `linux/` (skiretic/rp4pro-linux at 303ec6da), `buildroot/` (Arch Linux ARM container,
  systemd-nspawn, all build tools; nothing is installed on the laptop itself), `dl/` (verified ALARM tarball),
  `out/pkgcache-m2/` (186-package upgrade set for the device incl. mesa 26.3.1, gamescope 3.17.1),
  `out/tools/` (kmscube, drm_info aarch64).
- `~/Projects/RP4Linux/rp4build/bin/ns.sh <cmd>` runs a command in the container with `~/Projects/RP4Linux/rp4build`->/work, `~/Projects/RP4Linux/rp4pro`->/project.
- `~/Projects/RP4Linux/rp4pro/build/laptop/`: native build scripts 30-34 + `build-all.sh [stage]` (untested on the laptop: a
  rebuild was started and then stopped on request; check `pgrep -af build-all` for a leftover process),
  `build-m2.sh`, `build-valkyrie.sh`, `usbtool.sh` (adb/fastboot from the container with USB passed through;
  not installed yet). The older top-level `build/0x-*.sh` scripts are the Windows/WSL versions.

## Status
- M0 done: our kernel boots from `boot_b`.
- M1 done: Arch Linux ARM boots from the spare microSD (p1 FAT32 RP4BOOT, p2 ext4 label `rp4root`) to a login;
  USB serial (ACM) + USB network (NCM, device 10.55.0.1, host gets 10.55.0.10 by DHCP) + sshd. Built-in g_multi
  is disabled (`build/kconfig-m1.config`). `boot_b` currently holds `boot-linux-m1.img` (sha256 b70c9c2b...).
- M2 in progress:
  - Vulkan: skiretic/valkyrie (PanVK fork for Mali-G77, Vulkan 1.4 ICD) BUILT 2026-12-11 at c4d27f8:
    `rp4build/out/valkyrie/` (libvulkan_valkyrie.so + valkyrie_icd.aarch64.json -> /usr/lib, /usr/share/vulkan/icd.d).
    Fix: bindgen 0.73 + libclang 23 made size_t opaque; build-valkyrie.sh now uses clang22's libclang (LIBCLANG_PATH).
  - 2026-12-11, card updated OFFLINE on the laptop (nspawn into mmcblk0p2): laptop key in alarm+root authorized_keys;
    pkgcache-m2 installed (255 pkgs; mesa 26.3.1, gamescope 3.17.1, systemd 262.2); Valkyrie ICD in /usr/lib +
    /usr/share/vulkan/icd.d; kmscube + drm_info in /usr/local/bin; seatd enabled; alarm in seat/video/input/render/audio.
    New rootfs images (33-make-rootfs.sh) authorize every `build/ssh/*.pub` (incl. laptop_id_ed25519.pub).
  - Device test 2026-12-11 (ssh alarm@/root@10.55.0.1 with the laptop key): clean boot on systemd 262, no failed units.
    card0 = panfrost (render), card1 = mediatek-drm (DSI-1 750x1334 connected, DP-1). panfrost loads fine.
    * Vulkan OK: vulkaninfo -> "Mali-G77 MC9 (Valkyrie)", Vulkan 1.3. vkcube --wsi display: no displays (expected,
      split display/render devices).
    * GL: falls back to llvmpipe. Stock Mesa 26.3 panfrost (gallium) does not know G77 (0x9080; Valkyrie adds it in
      src/panfrost/model/pan_model.c). Fix: build Valkyrie with -Dgallium-drivers=panfrost (+kmsro) too.
    * gamescope 3.17.1: picks the G77 via Valkyrie, then "Missing required extension: VK_EXT_robustness2".
      PanVK only advertises robustness2/nullDescriptor for PAN_ARCH >= 10 (CSF); G77 is v9 JM. No Valkyrie
      branch (up to valkyrie-v6-rp4-25, valkyrie-next) adds it. Zink fails on the same nullDescriptor gap.
      Options: patch gamescope to not need null descriptors (dummy texture), or implement nullDescriptor for JM.

- M2 progress 2026-12-11 (later):
  * OpenGL on the GPU: Valkyrie GL stack (build-valkyrie-gl.sh -> out/valkyrie-gl.tar.zst) in /opt/valkyrie-gl on the
    device, enabled by /etc/profile.d/valkyrie-gl.sh (glvnd vendor json + LD_LIBRARY_PATH + GBM/DRI paths).
    kmscube: "Mali-G77 MC9 (Panfrost)", GLES 3.1, 600 frames OK.
  * Valkyrie patch `build/patches/valkyrie-0001-v9-nulldescriptor.patch` (local branch rp4-nulldesc-v9 in the
    container's /root/valkyrie): robustness2 + nullDescriptor advertised for v9 (JM already implements it).
  * gamescope patch `build/patches/gamescope-0001-split-kms-device.patch`, package `build/pkg/gamescope-rp4`
    (3.17.1-1.1, build-gamescope.sh -> out/pkg/): if the Vulkan primary node is not KMS, let the session pick it.
    gamescope now starts on DSI-1 750x1334@60, but every scanout import fails: drmPrimeFDToHandle EINVAL.
    Cause: mediatek-drm has no IOMMU (M4U disabled in the DT, no driver for "mediatek,iommu_v0"), so it only takes
    contiguous (CMA, 256 MB) buffers; panfrost/Vulkan buffers are shmem pages. kmscube works because kmsro allocates
    on the display device. Fix options: (a) M4U/SMI driver for MT6893 display, (b) gamescope allocates its output
    images with GBM on card1 (CMA) and imports them into Vulkan, used with --force-composition.
  * Device has no RTC/NTP over USB: clock drifts; set it with `ssh root@10.55.0.1 date -s @$(date +%s)`.
  * Kernel log shows panfrost "audit ... no BO mapped at the VA" page-fault dumps during gamescope: worth a look.

- Decision 2026-12-11: fix scanout by bringing up the display IOMMU (M4U), not by patching gamescope's allocator.
  Plan + findings: `notes/m4u-display-iommu-plan.md` (mainline 7.3.4 already has mt6893-iommu-mm + mt6893 SMI
  drivers; needs DT nodes, config, and adapting the vendor mediatek_v2 DRM + downstream SMI users).

## Device facts and gotchas
- Bootloader unlocked; Android on slot a, Linux kernel in `boot_b`. LK panics on `fastboot boot`: flash `boot_b`.
- Slot switching from Android: `/data/local/tmp/rp4-slot.sh` (pushed over adb) + one-line launchers on the card
  (`scripts/10-reboot-to-linux-once.sh`, `12-...android...`, `13-slot-status.sh`), run from stock Settings > Run
  script (root). The runner starts ALL lines of a script at once and drops long lines: keep logic in one file.
  "Linux once" = slot b prio 15, tries 1, not successful; LK falls back to a and zeroes slot b afterwards.
  Log: `/data/local/tmp/slot-switch.log` (readable over adb).
- Windows needs the fastboot driver re-picked (WinUsb Device) now and then; not relevant on Linux.
- The kernel never loads UFS (internal storage): blacklisted on the cmdline and in the rootfs, plus a RO lock.
- pacman inside a qemu-user chroot fails (no Landlock); build natively here instead.
- This laptop has a built-in card reader (`mmcblk0`); USB readers work too (`sdX`). To make a card, see "Rebuilding the SD card".

## 2026-12-11: display M4U working (m2)
boot_b = ~/Projects/RP4Linux/rp4build/out/boot-linux-m2.img (sha f2fd3170…), modules 7.3.4-rp4-m2 on the card.
Display IOMMU (M4U) is up; gamescope scans out Vulkan clients (vkcube via Xwayland) on DSI-1.
Details, the three driver fixes, and follow-ups (30 fps cap, panfrost teardown fault):
notes/m4u-display-iommu-plan.md "Result". Rollback: build/out/boot-linux-m1.img.
Kernel changes are uncommitted in rp4build/linux (branch rp4-m4u).

## 2026-12-11 (later): 60 fps
gamescope + vkcube now 59.7 fps (was 30). Kernel boot_b = rp4build/out/boot-linux-m2.img
(sha ca15a4ef…, adds vblank CPU-latency QoS in mediatek_v2/mtk_drm_crtc.c); Valkyrie on the
card rebuilt with patches/valkyrie-0002-jm-v9-compute-task-split.patch (old .so kept as
/usr/lib/libvulkan_valkyrie.so.pre-tasksplit). Details: notes/60fps.md.
Device extras: strace in /usr/local/bin (+ libunwind in /usr/local/lib, run with
LD_LIBRARY_PATH=/usr/local/lib); pacman -U fails on this kernel (no Landlock) -> use --disable-sandbox.

## 2026-12-11 (later): M2a handheld mode done
Boots straight into gamescope + ES-DE on the panel, gamepad driven; ES-DE launches RetroArch cores
(Vulkan on Valkyrie), Home+Start returns. Confirmed on the device with a GBA game.
Details, packages, config and gotchas: notes/m2a-handheld.md. Next per plan: M2b (Hyprland desktop),
M2.5 (external display), M3 (audio, Wi-Fi, ...).

## 2026-12-11 (later): M2.5 micro-HDMI works (mirror)
micro-HDMI = board FPGA mirroring the panel's DSI stream (not the DP TX). rp4-hdmi.service does stock's hotplug:
HPD GPIO7 (active low) -> FPGA power + panel backlight off; unplug -> FPGA off + backlight on (confirmed). Details: notes/m25-hdmi.md.
USB-C DP alt mode still to do (only way to a separate external desktop).

## 2026-12-11 (later): M2b desktop (Hyprland) working
`systemctl start rp4-desktop` runs Hyprland on the panel (mirrored to HDMI); touch, gamepad-as-mouse
(rp4-padmouse) and on-screen keyboard (wvkbd) confirmed. Docking switches modes automatically
(HDMI in -> desktop, out -> handheld, confirmed). Details: notes/m2b-desktop.md.

## M3a: Wi-Fi (2026-12-11)
Wi-Fi works and comes up at boot (wpa_supplicant@wlan0 + systemd-networkd DHCP, ~130 Mbit/s); the device now
installs packages itself (pacman, DisableSandbox until Landlock is in the kernel) and syncs its clock (timesyncd).
Firmware/calibration from the stock backups: build/laptop/wifi-firmware.sh. Kernel queue for iwd + Landlock and
details: notes/m3-wifi.md.

## M3b: Bluetooth (2026-12-11)
hci0 up at boot (btif_drv, bt_drv_6893), BlueZ + bluetui, address from nvdata. Pairing not yet tested with a real
device; BT audio needs M3 audio. Details: notes/m3-wifi.md.

## M3c: Audio (2026-12-11)
Speakers + mic work through PipeWire (card rp4pro, UCM profile in rootfs-m3, amp profile aw87390_acf.bin from
stock vendor). Details: notes/m3-audio.md.

## Kernel m3 staged (2026-12-11)
rp4build/out/boot-linux-m3.img (sha 014989c7…): m2 + iwd crypto (AF_ALG skcipher/aead, keyctl DH, PKCS#8, MD4)
+ Landlock. Modules 7.3.4-rp4-m3 on the card. FLASHED to boot_b and running (rollback: m2 ca15a4ef…).
Wi-Fi now on iwd (impala), pacman sandbox back on. USB-C DP work in progress: notes/m3-usbc-dp.md.
Update: boot_b = boot-linux-m3.img bfc02679 (m3 + USB-C fixes; previous m3 kept as boot-linux-m3-orig.img
014989c7, old modules on the device in /root/modules-m3-orig). Type-C stack loads at boot. USB-C dock: host
mode (hub, Ethernet, card reader, keyboard) and full-screen DP video at 1080p WORK. Auto docked mode now also
follows USB-C DP (rp4-usbc.service = `rp4-hdmi usbc`, DRM uevents on DP-1). The "userspace hang" was
agetty on ttyGS0 holding the /dev/console flock (fixed: getty disabled), see notes/m3-usbc-dp.md.
Direct USB-C monitor works at 2560x1440@60 (boot_b = 133eda7c). Still open: PD charging/passthrough.

## Desktop = Omarchy (2026-12-11)
Desktop mode is the real Omarchy, installed selectively from its aarch64 repo: Quickshell shell, Tokyo Night theme,
uwsm session, with GL still from Valkyrie. Wi-Fi now goes through NetworkManager with the iwd backend; usb0 stays on
networkd. Handheld/desktop switching is tested both ways. Reproduce with build/omarchy-setup.sh. Details:
notes/omarchy.md.

## Sound card fixed (2026-12-11 evening)
The speaker amps' bus (i2c7) now runs at 100 kHz instead of 400 kHz (kernel 2186f815, build #16); both speakers play.
Open: the Linux battery estimate reads far too low. Details: notes/m3-audio.md.
Backlight off with the panel disabled: kernel 4b8664c3d (build #15, running). Not yet confirmed with the monitor.
