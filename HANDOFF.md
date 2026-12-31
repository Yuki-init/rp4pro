# RP4 Pro Linux: handoff (updated 2026-12-30)

Project: mainline Linux + Arch Linux ARM on a Retroid Pocket 4 Pro (MT6893 / Dimensity 1100). Two modes planned:
handheld = gamescope + console-style frontend; docked = Hyprland/Omarchy desktop. USB-C video and micro HDMI
output are priorities. Full plan: `OMARCHY-RP4PRO-PLAN.md`. Discord write-up: `WRITEUP-omarchy-discord.md`.

## 2026-12-30 evening: battery, 9 V charging and sleep (current state)
**boot_b = m12** (flashed 23:25, sha 697ffe67...) = m11 + the fixes below and `CONFIG_CHARGER_RP4PRO_DUALCHG=m`. Boots: Wi-Fi,
handheld mode, sound, Bluetooth, Tailscale. **A new image or card needs m12 and its modules.** m11 is saved on the card
(/var/lib/teknix/boot_b/boot_b-20261230-232508.img) and its modules are still there, with the same fixes.
- Kernel branch `rp4-9v-charging` (on top of `rp4-gauge-start`, `rp4-m10`; on the fork): `e5a8f2b6c` gauge,
  `2a7708e7e` Wi-Fi wake-up, `4fd336196` and `731f377be` charging.
- **Battery percentage:** the gauge starts from a voltage corrected for the current, and settles after 90 s. It still
  estimates anew at each boot: a few points of difference are normal (62 % before a restart, 56 % after).
- **9 V charging:** `rp4pro-dualchg` (`CONFIG_CHARGER_RP4PRO_DUALCHG=m`). Into the battery: 1.17 A at 5 V before, 1.56 A
  at 9 V with the MT6360, 2.10 A with the SGM41513 too (starts below 4.0 V, off at 4.10 V). State:
  `/sys/bus/platform/devices/dual-charger/state`; `hv_reason` says why it is at 5 V. Switches: module parameters
  `pd_9v` and `enable`. It goes to 5 V for a sleep. Not tested: a full charge, chargers other than the Framework one.
- **Sleep:** Wi-Fi no longer wakes the device (module parameter `irq_wake=Y` brings it back). Plugging in a charger does
  (USB-C chip): it has to agree on the voltage. teknix-charging then puts it back to sleep.
- In the first minute after a boot the sleep is lighter: the deep state is switched on about 60 s in.
- Build: `merge-20261213/box.sh bash /work/m12-run.sh` with `rp4-9v-charging` checked out in `rp4build/linux`; config
  `project/build/kconfig-m12.config`, output `work/out-m12/boot-linux-m12.img`. The first teknix-flash-boot try stopped
  with "pending" again (UFS `link startup failed 1`, nothing written); the retry worked.
- Laptop tests of the drivers: `tools/gauge-test`, `tools/charge-test`.

## 2026-12-30: kernel m11 in boot_b
m11 = m10 + policy routing, nftables and the xt modules iptables-nft needs, for Tailscale exit nodes and subnet routes.
Same source (`rp4-m10` branch, 272901edc); only `merge-20261213/project/build/kconfig-m11.config` differs. Build:
`merge-20261213/box.sh bash /work/m11-run.sh`, output `work/out-m11/boot-linux-m11.img` (sha 3acf9edb...).
- Boots: Wi-Fi, GPU nodes, handheld mode, `ip rule`, iptables; no failed units.
- Tailscale 1.106.6 on it: policy rules, table 52, subnet routes and its iptables rules (v4, v6, NAT) all load. teknix's
  `teknix-tailscale-lan.service` (ip rule 5190) keeps connected networks ahead of an accepted subnet route that covers
  them; without it the Wi-Fi address stopped answering. Not tested yet: exit node, use from another network, a reboot.
- m10 saved at `work/out-m10/boot_b-saved-before-m11.img` and on the card in /var/lib/teknix/boot_b.
- teknix-flash-boot's first try stopped with "pending" (UFS `link startup failed 1`, nothing written); a plain retry worked.
- The battery gauge read 35% before the reboot and 2% after it, at a similar voltage, then climbed (gauge error; fixed that evening).

## 2026-12-25 night: writable system, kernel m9
The read-only root went too far: the goal is now fewer writes to SD/UFS. teknix 40b9914: the btrfs system
subvolume is writable (marker `usr/lib/teknix/writable-system`), no /etc overlay, pacman works on the device;
journal 64M, synced every 5 min; `commit=60`; /tmp tmpfs (Arch default). See teknix docs/immutable.md (top note).
- **boot_b = m9** = m8 + initramfs change only (config diff: LOCALVERSION, INITRAMFS_SOURCE). Source
  `merge-20261213/project/build/initramfs-m9`, output `work/out-m9/boot-linux-m9.img` (sha b6539e33…). Read-only
  images (no marker) still boot read-only with the overlay; ext4 cards unchanged. m8 saved at
  `work/out-m8/boot_b-saved-before-m9.img` (same bytes as boot-linux-m8.img, padded).
- SD512 = TekNix 20261225.1851: boots to Pegasus, / /var /home rw with commit=60, no failed units.
- Next: hands-on tests (game, speakers, power-key suspend/wake, dock); long-run SD stability on m8's HS/3.3 V
  settings (28 min clean so far); then UHS modes back one at a time.

## 2026-12-25 evening: btrfs card fixed (it was the fstab, not the SD card)
The SD512 btrfs boots "lost the card" because TekNix's fstab had `/ ro`: systemd-remount-fs remounts /, and on
btrfs that makes the whole filesystem read-only, so /var and /home went ro: no journal, no ssh host keys (sshd
refused), no growfs. Reads kept working, so Pegasus ran. Fixed in teknix (no / line in fstab), image
20261225.1741 built; the SD512 has the debug image (20261225.1552 + baked host keys) with the fstab fix applied in
/etc's overlay. On m8 the SD512 passed: 2 GiB write+verify on ext4, fstrim of 458 GiB, btrfs loop writes, growfs.
Whether the m8 card settings (HS, 3.3 V) cured the original Android/Linux dropouts is still open: long-run test.
`37-write-card.sh` asks to type the device name: non-interactive use needs `echo mmcblk0 |`.

## 2026-12-25 afternoon: SD dropouts, kernel m8 built (not flashed)
The "reboot to Linux script not working" was the card: the RP4 loses the SanDisk SD512 after a while in Android
(mmc0 -110, launcher on the card unreadable) and in Linux (ES-DE froze, sshd never started, nothing reached @var).
The same card passes 300 power-off/wake cycles in the laptop reader (`notes/laptop-sd-reader.md`). The old Lexar
LX128 works in the RP4 at DDR50, 1.8 V signalling, vmch 3.5 V. The SC200 is faulty in the laptop too: retire it.
- **m8** = m7 + one DT commit (`rp4-m8` branch of rp4build/linux, c149e37a3): vmch (LDO5) fixed at 3.3 V, all UHS-I
  modes deleted from msdc1 (high speed at 3.3 V only). DTB diff vs m7 is exactly those lines. Kernel config identical.
  Output `merge-20261213/work/out-m8/boot-linux-m8.img` (sha d982caeb…), modules `out-m8/modules` (7.4.0-rc6-rp4-m8).
  Built with the m6/m7 command below, STAGE=m8 KBUILD=/work/kbuild-m8 OUT=/work/out-m8.
- To test: m8's modules must be on the card (GPU is a module; mmc, regulator, btrfs, NCM are built in). Old ext4
  card: copy them in next to m7's. btrfs card: rebuild the TekNix image with `KOUT=.../out-m8`.
- **2026-12-25 15:40: m8 is in boot_b** and boots the Lexar LX128 (old ext4 card): SD high-speed, 50 MHz, 3.3 V,
  no failed units, no mmc0 errors after 18 min. m7 saved at `/var/lib/teknix/boot_b/boot_b-20261225-145023.img`.
  Next: rebuild the btrfs image with `KOUT=.../out-m8` and boot the SD512 on m8.
- If the SD512 is stable on m8, add UHS modes back one at a time (SDR50 first), vmch staying at 3.3 V.

## State on 2026-12-25: m7 in boot_b, first read-only btrfs card not booted yet (paused here)
**boot_b = m7** (`merge-20261213/work/out-m7/boot-linux-m7.img`, built-in initramfs `work/initramfs-m7/init`), flashed
from Linux with `teknix-flash-boot`; the previous boot_b (m6) is saved on the old ext4 card at
`/var/lib/teknix/boot_b/boot_b-20261225-011821.img`. m7 boots the old ext4 card cleanly (10.6 s, no failed units, no
new kernel error kinds vs m6); m7's modules were added to that card next to m6's.
- TekNix btrfs image `teknix/out/rp4pro/teknix-rp4pro-root.btrfs` (system 20261224.1840) written and verified on:
  1. a 183 GB SanDisk "SC200" (ex RG DS ROCKNIX card): the RP4 stopped at a text console, very likely the m7
     initramfs rescue shell ("no partition named rp4root"): nothing was written to @var or RP4BOOT/rp4-logs. That card
     fails to initialise in the laptop reader too ("Card stuck being busy", error -110). **Don't use it for systems.**
     Its ROCKNIX savestates are in `teknix/personal/rgds-rocknix-savestates-20261225/`.
  2. a 512 GB SanDisk "SD512" (ex Steam Deck card): written, **not booted yet**. That is the next step.
- Right now the RP4 is in Android (LK fell back to slot a after the failed boot). To boot Linux: with the card in,
  **restart Android first** (the Run script runner cannot see a card inserted after boot), then Settings > Run script >
  `10-reboot-to-linux-once.sh`. Or adb -> `reboot bootloader` -> `fastboot set_active b` -> `fastboot reboot`
  (never `fastboot boot`).
- adb did not work tonight: no device enumerated on the laptop's USB-C; through the Anker hub its port 1 reported
  over-current continuously (RP4 port likely stuck in host/source mode) and once took the laptop's USB-A port down
  (revived by unbinding/rebinding `xhci-hcd.3.auto` in /sys/bus/platform/drivers/xhci-hcd). Restart Android to retry.
- After the btrfs card boots: check `/` ro, the /etc overlay (var/lib/teknix/etc), /run/teknix-system, then the
  pending hands-on tests (a game, speakers, power-key suspend/wake, dock).
- **TekNix bug:** the image starts ES-DE, not Pegasus: `/etc/teknix/session.d/90-frontend.sh` exists only on the old
  card, it is not in the teknix tree. Add it to the rp4pro board/handheld profile and rebuild.
- `37-write-card.sh` here takes `IMAGE=` (committed with this entry). Writing a card: the desktop auto-mounts it
  read-write right after the script ends; unmount before pulling it.

## 2026-12-20: the card runs TekNix now
The device's userspace moved to TekNix (`../teknix`, roadmap step 2 in its docs/PLAN.md). From now on the system
config, package lists, overlays and the image builder live there (`base/`, `profiles/`, `boards/rp4pro/`,
`make rp4pro-image`); `build/rootfs-*`, `build/card/` and `36-build-card-image.sh` here are kept for history only.
The kernel, Valkyrie, FEX and package builds are still done here and in rp4build. Renamed on the device:
rp4-mode/-handheld/-desktop/-update/-powerkey -> teknix-*; rp4-hdmi, rp4-usbc, rp4-kexec keep their names.
Launcher: "Update System (TekNix)"; ES-DE Tools: "Desktop Mode". Backup of the replaced files on the device:
/root/pre-teknix-20261220-152103.tar. **Do not run `pacman -Syu` / the updater until [omarchy] rebuilds aquamarine
for libdisplay-info 0.4** (it stops without changing anything, but it cannot update).

## State on 2026-12-24: kernel m6 (slim, boot_b writable from Linux)
**Running:** `7.4.0-rc6-rp4-m6` in boot_b (`boot-linux-m6.img`, sha a62e2b78…), branch `rp4-m6` of rp4build/linux
(uncommitted when built: UFS boot_b window option). Build: `merge-20261213/box.sh env STAGE=m6 KBUILD=/work/kbuild-m6
OUT=/work/out-m6 FRAGMENTS=rp4pro_slim.config LOCALVERSION= bash -c '.../laptop/31-build-kernel.sh && .../32-make-bootimg.sh'`
(`LOCALVERSION=` avoids the "+" of an uncommitted tree). Output in merge-20261213/work/out-m6; m5 files untouched.
- `rp4pro_slim.config`: every non-MediaTek platform and PCI off, plus game-controller, UAS and NTFS modules.
  Against m5: Image 49.6 -> 32.7 MB, modules 1657 -> 898 (stripped 95 -> 47 MB), boot 14.0 -> 7.7 s, kernel RAM ~16 MB
  less, same 39 modules loaded, no new kernel error kinds. Modules now install stripped (INSTALL_MOD_STRIP=1).
- `CONFIG_SCSI_UFS_RP4PRO_BOOTB_WINDOW`: the RO lock stays on; its one write window is the GPT partition boot_b
  (LUN 2, LBA 314624..331007). UFS stays unloaded in normal use. `teknix-flash-boot <image>` (TekNix rp4pro overlay)
  loads it, checks the window, saves boot_b to /var/lib/teknix/boot_b, writes, verifies, unloads. Tested 2026-12-24:
  m5 written and m6 written back, both verified. Flashing still needs the owner's OK each time.
- Rollback: `teknix-flash-boot` a backup or `boot-linux-m5.img`, or fastboot as before (m5 has no window).

## State on 2026-12-13
**Running:** the rebuilt SD card, kernel `7.3.4-rp4-m4` in boot_b, new Valkyrie. Handheld mode is the default (switch with
ES-DE Tools > Desktop Mode, or the Omarchy app launcher > Handheld Mode (ES-DE)). Everything new is in
`rp4build/merge-20261212/` (called MERGE below).

| | In use | Where |
|---|---|---|
| Kernel image | `boot-linux-m4-7ba489dd.img` | MERGE/work/out/ (modules in modules/, also on the card) |
| Kernel source | `dc2d8dcb5`, branch `rp4-m4u-merge-20261212` | rp4build/linux, **local only, not pushed** |
| Valkyrie | upstream `10be7e574` + our 2 patches | MERGE/work/out/valkyrie/ (source: MERGE/home/valkyrie) |
| Cores from libretro's buildbot | Dolphin, MAME 2003-Plus | MERGE/cores/ (SHA256SUMS); on the card in ~/.config/retroarch/cores |

**Not committed or pushed:**
- Kernel merge branch: committed locally, not pushed to the fork.
- rp4pro: `b610514` (card scripts) is 1 ahead of origin; this HANDOFF edit is uncommitted.
- The m4 stage files (`initramfs-m4/`, `kconfig-m4.config`) exist only in MERGE/project/build. They are copies of m3 with
  the name changed.

**Rollback to m3:** flash `rp4build/out/boot-linux-m3-9a87bf83.img` to boot_b, `fastboot set_active b`, and on the device
copy `/root/libvulkan_valkyrie.so.m3` over `/usr/lib/libvulkan_valkyrie.so`. The m3 modules are still on the card.

**Reaching the device:** `ssh root@10.55.0.1` (USB). The rebuilt card has new host keys: run `ssh-keygen -R 10.55.0.1` first
(not done yet). Expected ED25519 key: `SHA256:k4qoO2FDPaEZVPQGGtsghVHXWUchAvXqB16jB0xa3oM`. Wi-Fi is not set up on this
card, so `192.168.1.204` does not answer and the clock is wrong (about 8 h behind). `/root/as-alarm "<cmd>"` runs a
command in the live Hyprland session.

### Done 2026-12-12/13
- Merged skiretic's `rp4pro-combined` (27 commits, f8e50b933): USB-C DisplayPort audio, panfrost job latency and cache-flush
  work. Four of our commits are upstream now; the M4U and the three kexec commits are still only ours.
- Upstream turns the vblank CPU-latency request OFF by default. We keep it at 100 us
  (`mediatek_drm.rp4_vblank_qos_us`, writable in /sys/module/mediatek_drm/parameters). Keep this in future merges: it is the
  60 fps fix.
- The new UFS options (USERDATA_WINDOW, SLEEP) are off; the RO lock is on. Keep it that way.
- Checked on m4: clean boot, no failed services, no new kinds of kernel error compared with m3, vkcube 59.7 fps on the panel.
- The rebuilt card (36/37 scripts) boots and works.
- NES: installed `libretro-mesen`. DS: ES-DE set to melonDS. MAME: ES-DE set to MAME 2003-Plus for the whole system.
- Dolphin crash fixed, SSX Tricky confirmed by the owner. The packaged core imports 13 glslang functions that RetroArch also
  exports from its own, different copy, so GlslangToSpv aborted. libretro's build has glslang inside. The
  `libretro-dolphin` package is removed: do not reinstall it.

### Open
- **Power-button tap = suspend** (2026-12-20): works in handheld and desktop mode on m5 (s2idle, wakes with the button).
  Installed live on the card and part of the scripted card image. Details: notes/power-key-suspend.md.
- **Not tested on m4:** speakers, gamepad in a long session, micro-HDMI, USB-C dock, USB-C DP audio, Wi-Fi/Bluetooth
  connections, the Wii games, any game speedup from the new Valkyrie.
- Battery estimate and PD charging: solved 2026-12-30, see the top.
- **USB NCM stalls** on bulk transfers (~74 MB). Workaround that worked: 24 MB pieces, one ssh connection each, hash check.
- 47 of the 375 MAME games do not load; another core does not help, the zips are incomplete or unknown:
  - 18 of them work from `cps2/` with FinalBurn Neo (1944 19xx batcir cybots dimahoo ecofghtr gigawing megaman2 mmatrix mvsc
    nwarr ringdest sfa2 sfa3 sgemf spf2t ssf2t vsav2).
  - 25 need newer copies from a MAME 2003-Plus set: arknoidu armwaru avspu ddcrew ddsomu ddtodu dstlku endurobl fantzn2
    mshvsfj outzone pengo polepos progear renegade shdancer superman tekken tekken2 tekken3 vf volfied vsavu xmcotau
    xmvsfur1 (progear fails from cps2 too).
  - 4 unknown to every core: chplftb puyopuya shangonb thndrbdj.
- RetroArch's own menu does not list Dolphin or MAME 2003-Plus (its core folder is /usr/lib/libretro). Start them from ES-DE.
  pacman does not update them either.
- From 2026-12-11: backlight off with a monitor attached to be confirmed; a full-system `systemctl kexec` hung hard
  before the display/GCE fixes and was not retested.

### Next
1. Test the "Not tested on m4" list.
2. The card build now takes the m5 modules and the m4 Valkyrie straight from the MERGE folders (KOUT/VALK in
   36-build-card-image.sh). Moving them into rp4build/out and the m5 stage files into rp4pro/build is still to do.
3. Write and boot the scripted card image (see "Building the SD card from scripts").
4. Push the kernel branch and rp4pro when the owner says so.
5. Put m12 in the next teknix image (battery, 9 V charging, sleep).
6. Package `linux-omarchy-rp4pro`: our tree on Omarchy's aarch64 kernel (7.3.8-12 on 2026-12-12, so aim for 7.3.8, not
   7.3.6) with its patches and config.aarch64 plus an RP4 fragment (model: linux-omarchy-cix in omacom/omarchy-pkgs).
   Install to the SD card's /boot with an initramfs. Keep the display/GCE kexec fixes, the rp4,kexec-id carry-over and the
   UFS blacklist and RO lock. Then point /boot/rp4-kexec.conf at it (KERNEL, INITRD, DTB, CMDLINE with the UFS blacklist).
   On the rebuilt card the kexec loader is enabled but idle because that file does not exist.

### Building and flashing without sudo
- `MERGE/box.sh <cmd>`: rootless sandbox with the container's toolchain read-only; /work = MERGE/work, STAGE=m4.
  Kernel: `MERGE/box.sh env LOCALVERSION= bash -c 'bash /project/build/laptop/31-build-kernel.sh && bash /project/build/laptop/32-make-bootimg.sh'`
  (commit first; without `LOCALVERSION=` the version gets a "+"). Valkyrie: `MERGE/box.sh bash /work/valk.sh`.
- `MERGE/fastboot.sh`: fastboot without root. /new = MERGE/work/out, /old = rp4build/out.
  `systemctl reboot --reboot-argument=bootloader` on the device, then `flash boot_b /new/<image>`, `set_active b`, `reboot`.
  set_active is needed: slot b shows as unbootable with 0 tries. getvar still shows the old slot until the reboot.
- Install modules and Valkyrie on the card BEFORE flashing.

## Earlier: 2026-12-11
- Sound: speaker-amp bus i2c7 at 100 kHz (it NACKed at 400 kHz). Speaker gain is unchanged: Headset Volume pinned
  at -10 dB, ADDA 8000, software volume. A mic sweep showed the top ~15% of the slider limits and distorts; the owner
  is fine with it.
- Kexec chainload toward linux-omarchy works: notes/omarchy.md "Kexec chainload". Loader in the boot_b initramfs,
  automatic with confirm-or-fallback, `rp4-kexec status|enable|disable`. Kernel fixes: display kept running and
  GCE threads stopped across kexec; /chosen/rp4,kexec-id carried over. The loader passes LK's atag,devinfo in an
  explicit DTB with `kexec -c` (without it the thermal sensors fail and the fan runs at full).
- Emulators: RetroArch cores + standalone Stella, BIOS files, and an ES-DE "Emulators" system (RetroArch/Stella settings).
  Notes: notes/omarchy.md "Emulators".

**Rules that bit us (read "Device facts and gotchas" too):**
- Default boot (2026-12-25, teknix c.f. teknix-linux-default.timer): 2 min after each good Linux boot the slot
  record goes back to "Linux once", so power-on boots Linux and a failed boot still falls back to Android. Reboot
  to Android (TekNix Tools) sets Android until Android's 10-reboot-to-linux-once.sh. Avoid "Linux stay" (no
  automatic way back). Wi-Fi: never rmmod/modprobe wlan_drv_gen4m_6893 (power-on then fails until a cold boot).
- Never `fastboot boot`: LK panics and falls back to Android. Recover with Android Settings > Run script >
  10-reboot-to-linux-once.sh, then flash boot_b and `fastboot set_active b`.
- Flashing boot_b needs the owner's OK each time.
- Don't force a reboot (sysrq b): it can fall back to Android. A panic reboot (panic=10) and a power long-press have
  both come back to Linux today.
- `pkill -f` patterns can kill your own ssh session; kill by PID.
- The ES-DE/ROM/BIOS content is the owner's: never commit it. Same for device-backup/, the private ssh key and
  proprietary firmware.

## Building the SD card from scripts (2026-12-20)
All in `build/laptop/`, on the laptop. No working card is needed any more (35-capture-card.sh and packages.lock are gone).
1. `36-build-card-image.sh` (no sudo, network, ~10 min): ALARM tarball + `build/card/packages.txt` at the newest repo
   versions + our builds listed in `build/card/local-packages.txt` (rp4build/out/pkg, build-pkg.sh) + m5 modules
   (KVER/KOUT), Valkyrie (VALK), Valkyrie GL, firmware, FEX rootfs, tools compiled from build/tools, buildbot cores
   (rp4build/dl/cores, SHA256SUMS) + the overlays; Omarchy's headless first-install sets up alarm and the theme.
   Output `rp4build/out/card-root.ext4`, plus `card-root.packages` (the exact versions that build got).
   pacman.conf gets `IgnorePkg = gamescope mangohud` so updates keep our patched builds.
   Not in the image: ROMs, BIOS, saves (step 3), Wi-Fi networks, ssh host keys.
2. `sudo 37-write-card.sh /dev/<disk>`: ERASES the card, writes it and verifies it by reading back.
3. `39-personal-data.sh pull alarm@<ip>` before replacing a card, `push alarm@<ip>` after: ROMs, BIOS, saves, states,
   ES-DE game data, in rp4build/personal. Over Wi-Fi (USB NCM stalls on bulk transfers).
Settings that used to live only on the card are in git now: rootfs-card-alarm (ES-DE settings, alternative emulators,
Tools/Emulators launchers, RetroArch core options), rootfs-m2a-alarm retroarch.cfg overrides, build/tools/rp4-{ab,bench,iolog}.
First image built 2026-12-20 (sha 019e9872...; before the /run fix below, so rebuild before writing it). Not written to
a card: the running card was brought to the same state in place instead (below).

**In-place update of the running card (2026-12-20):** IgnorePkg = gamescope mangohud, `pacman -Syu` + strace (92
packages: Xwayland 26.1, Hyprland 0.57.2-22, libretro cores, mesa, qt6), orphans removed, /usr/local strace + libunwind
removed. Its package list now equals the image's (only diffutils differs). Rebooted: no failed units, ES-DE up
with all 2321 games, kernel errors identical to the m5 list. Old pacman.conf: /root/pacman.conf.pre-ignorepkg.
Build scripts, patches, gotchas: notes/fex-proton.md.

## Device facts and gotchas
- **Never `gamescopectl screenshot`** on the RP4: gamescope segfaults in Valkyrie's `panvk_AllocateMemory` (2026-12-26,
  twice) and handheld mode restarts. Ask the user what the screen shows instead.
- gamescope external overlays (`GAMESCOPE_EXTERNAL_OVERLAY`, e.g. teknix-volume-osd): picked only on a focus change
  (map/unmap), not on an opacity change, so map the window to show it and unmap it to hide; a mapped clear overlay
  still forces composition every frame.
- Upgrading the device: launcher entry "Update System (RP4)" (alarm, no password), or `systemctl start rp4-update`.
  rp4-update runs `OMARCHY_ALLOW_DIRECT_PACMAN=1 pacman -Syu` (Omarchy's hook refuses a plain -Syu and wants
  `omarchy update`, whose migrations and snapshots assume a stock Omarchy laptop), stops if IgnorePkg (gamescope,
  mangohud) is gone, lists orphans and NEW Omarchy migrations without running them, and says when to reboot.
  Omarchy's boot-splash hook is masked (/etc/pacman.d/hooks -> /dev/null): it needs mkinitcpio, our initramfs is in
  boot_b. Migrations so far: all 432 were marked done at Omarchy's first install, none ever ran here.
- /run must be 0755. The initramfs mounted it without a mode (1777) and Omarchy's sudo hook aborted every upgrade.
  Fixed in the initramfs source (initramfs-m3, MERGE initramfs-m4/m5: mode=0755) and, without a reflash, by
  rootfs-card/etc/tmpfiles.d/rp4-run-mode.conf (on the card since 2026-12-20).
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
Direct USB-C monitor works at 2560x1440@60 (boot_b = 133eda7c). Still open: PD passthrough.

## Desktop = Omarchy (2026-12-11)
Desktop mode is the real Omarchy, installed selectively from its aarch64 repo: Quickshell shell, Tokyo Night theme,
uwsm session, with GL still from Valkyrie. Wi-Fi now goes through NetworkManager with the iwd backend; usb0 stays on
networkd. Handheld/desktop switching is tested both ways. Reproduce with build/omarchy-setup.sh. Details:
notes/omarchy.md.

## Sound card fixed (2026-12-11 evening)
The speaker amps' bus (i2c7) now runs at 100 kHz instead of 400 kHz (kernel 2186f815, build #16); both speakers play.
Details: notes/m3-audio.md.
Backlight off with the panel disabled: kernel 4b8664c3d (build #15, running). Not yet confirmed with the monitor.
