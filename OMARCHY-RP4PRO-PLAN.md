# Omarchy-style Arch Linux on the Retroid Pocket 4 Pro: build plan

Goal: a ready-to-flash **boot image + root filesystem image** that boots Arch Linux ARM with an Omarchy-style
Hyprland desktop. No disk encryption, no installer.

Status: research only (2026-12-10). Nothing has been built or flashed yet.

---

## 1. What we know about this device's boot chain (from our own dumps)

| Item | Finding | Source |
|---|---|---|
| Boot image | Android boot header **v2**, page 2048, kernel = gzip `Image` (11.7 MB), ramdisk = gzip cpio (15 MB), **DTB section** inside boot.img (MTK `dt_table`, 1 entry, model `MT6893`) | `partitions-full/by-name/boot_a.img` |
| vendor_boot / init_boot | Present but **all zeros** on both slots, so unused | same |
| dtbo | Board overlay (panel `nt36672a,rt4801,vdo`, `odin_fpga` HDMI/DP bits, SGM4151x charger, fan PWM, Novatek touch) | `dtbo_a.img` |
| Stock cmdline | `bootopt=64S3,32N2,64N2 buildvariant=userdebug` | boot header |
| Stock kernel | 4.19.191, clang 11 | decompressed Image |
| AVB | `vbmeta_a` **chains `boot`** (boot.img has its own footer/key) and **hashes `dtbo`**; flags 0 | `vbmeta_a.img` |
| Bootloader | Unlocked, orange state, A/B, active slot `a` | fastboot / getprop |
| Storage | UFS 3.1 (SK hynix), LUN0/1 = preloader boot LUs, LUN2 = GPT (`super`, `userdata`, ...). microSD on `mmc1` | partitions.txt, DTS |

Implications:
- A Linux boot.img can keep the **same layout**: header v2, our kernel, our initramfs, and the stock DTB section kept so LK stays happy.
- With the bootloader unlocked, a boot.img with no valid AVB footer should still boot (orange warning). If LK refuses it, flash a `vbmeta_b` built with `--flags 2` (verification disabled). That only touches slot b.
- `dtbo` is hashed by vbmeta, so leave it unmodified.

## 2. Kernel: start from `skiretic/rp4pro-linux`

There is an active, device-specific mainline tree: <https://github.com/skiretic/rp4pro-linux>, default branch `rp4pro-combined`.
It is Linux 7.3.x, based on the MT6891-Mainline tree (<https://github.com/MT6891-Mainline/linux>). Last push 2026-12-10.
The repo is a kernel tree only. The author's research notes and initramfs/rootfs tooling are **not** published.

How it boots (from its DTS and defconfig):
- **LK panics on `fastboot boot`**, so every test means **flashing a boot partition**.
- The kernel **embeds its own DTB** (`CONFIG_MT6893_EMBEDDED_DTB_RP4PRO*`) and swaps it in during `setup_arch()`. The /memory and initrd location still come from LK's tree.
- `CONFIG_CMDLINE_FORCE=y` with `rdinit=/init`. Their images run a busybox `/init` from an initramfs built into the kernel (`CONFIG_INITRAMFS_SOURCE`).
- Console: `ttyS0` at 921600 and `fbcon` rotated on the LK framebuffer (750x1334 simple-framebuffer at `0x7e3b0000`).
- Build recipe (from the config fragments):
  `make rp4pro_defconfig rp4pro_drm_gpu_audio.config rp4pro_wifi.config rp4pro_misc.config rp4pro_usb.config rp4pro_37c.config rp4pro_ufs_mod.config`

Hardware as the repo has it (from its DTS files, config fragments and commit log; **not yet verified by us**):

| Block | Driver / state in the repo |
|---|---|
| Display | Vendor `mediatek_v2` DRM port + `DRM_PANEL_RETROID_RP4PRO` (NT36672A-class, 750x1334 portrait); simplefb fallback |
| GPU | Mali-G77 MC9 with **Panfrost** (module), MT6893 timestamp fix |
| Touch | `hynitron cstxxx` (module) |
| Gamepad | `retroid,rp4pro-gamepad`: MCU on UART1, rumble via FF_RUMBLE |
| Audio | MT6359 codec + AW87390 amp (modules). Needs `aw87390_acf.bin` |
| Wi-Fi / BT | **Downstream** CONNAC2 gen4m + conninfra + btif stack as modules, loaded by hand. Needs vendor firmware and nvdata calibration |
| Charging / battery | MT6360 + SGM41513 dual charger, USB-PD 9 V, MT6359 fuel gauge |
| USB-C | TCPM, DP alt mode with a custom crossbar driver, DP TX output |
| CPU freq / thermal / fan | MCUPM cpufreq with SVS/EEM, thermal zones, fan PWM/GPIO |
| microSD | UHS-I (SDR50/DDR50) |
| UFS | Present but **deliberately read-only** (`SCSI_UFS_RP4PRO_RO_LOCK`); modules blacklisted by default |
| Suspend | s2idle only |

Changes we need on top of it:
1. **Cmdline**: add `root=PARTLABEL=rp4root rootwait rw`. Drop `rdinit=/init` or keep it with our own initramfs. Keep the SoC-specific options.
2. **Initramfs**: a small one (busybox or mkinitcpio-built) that loads the mmc modules, waits for the SD card, and `switch_root`s. No LUKS, no LVM.
3. **Modules** installed to the rootfs at `/usr/lib/modules/<ver>`, with a matching `modules.dep`. Wi-Fi/BT modules loaded in order through a systemd unit, not by hand.
4. **Keep the UFS read-only lock.** Nothing in this plan writes to UFS from Linux.
5. Check that `mediatek_v2` DRM supports **atomic KMS** well enough for Hyprland/Aquamarine. This is the biggest unknown for the desktop.

## 3. Storage layout: root filesystem on microSD

Recommended: a **dedicated microSD card** for Linux (32 GB or more, A1/A2, UHS-I).
- Swap cards to switch between Linux and your ROM card. Android stays fully intact on UFS.
- The image is a plain GPT disk image, written with any imager (`dd`, Rufus, balenaEtcher).

| # | Name / label | FS | Size | Contents |
|---|---|---|---|---|
| 1 | `rp4root` | ext4 (or btrfs) | rest of card, auto-grown on first boot | Arch Linux ARM rootfs |
| (opt) 2 | `rp4data` | exFAT | — | ROM sharing with Android |

No ESP or bootloader partition is needed: LK loads the kernel from `boot_b`.

Not recommended:
- **Re-partitioning your current ROM card.** That means shrinking 239 GB of exFAT in place, which is risky.
- **UFS `userdata`.** The kernel's UFS write lock exists for a reason. A bad write could take out the GPT/`super` on the same LU.

## 4. Boot flow and dual-boot

```
LK (slot b) -> boot_b: [hdr v2 | Image.gz (embedded DTB) | initramfs | stock DTB section]
            -> initramfs: mmc modules -> wait for PARTLABEL=rp4root -> switch_root
            -> systemd -> greetd/uwsm -> Hyprland
```

- **Linux on slot b, Android on slot a.** Flash `boot_b`, then `fastboot set_active b`. To go back: `fastboot set_active a`.
- To verify first: whether LK's A/B retry counter marks slot b unbootable when Android's `boot_completed` never comes. If it does, we need a small systemd unit that marks the slot successful, or we use `boot_a` with the stock image restored afterwards.
- Keep stock `boot_a.img` / `vbmeta_a.img` (already backed up) for recovery.

## 5. Userspace: Arch Linux ARM plus an Omarchy-style layer

- **Base**: Arch Linux ARM `aarch64` generic rootfs tarball (archlinuxarm.org), plus `linux-firmware` and our kernel package.
- **Desktop**: Hyprland, hyprlock, hypridle, hyprpaper/swaybg, waybar, mako, walker, swayosd, uwsm + greetd (autologin), PipeWire/WirePlumber, NetworkManager + iwd, BlueZ. All are in the ALARM repos.
- **Omarchy itself**: Omarchy 4.5 added preliminary ARM support (Apple Silicon, NVIDIA ARM). Its installer assumes LUKS, Limine, snapper and x86/desktop hardware. Plan: **don't run the installer**. Copy its `config/`, `default/`, themes and `bin/` helpers into the image at build time, and skip:
  - disk/LUKS/Limine/Plymouth setup
  - x86-only packages
  - laptop/desktop-only hardware setup
- **Handheld adaptations** (Omarchy is keyboard-driven and this device has no keyboard):
  - Hyprland monitor `transform = 1` (portrait panel to landscape), scale 1, touch mapped to the rotated output.
  - Gamepad-to-keyboard/mouse layer (e.g. `makima` or `inputplumber`) for launcher, window and workspace navigation.
  - On-screen keyboard (`wvkbd` or `squeekboard`).
  - A Hyprland keybind sheet built around the face buttons, Start/Select and shoulders.
- **Mesa**: Panfrost (GLES 3.1 on Valhall). Check the G77 is recognised and Hyprland renders with it.

## 6. Firmware and blobs (from our own backups, keep private)

| Need | Where to get it |
|---|---|
| Wi-Fi/BT connsys firmware (`soc3_0_*_1a_1*`, `WIFI_RAM_CODE_soc3_0_1a_1.bin`) | `vendor` image inside `partitions-full/by-name/super.img` (`lpunpack`, then mount/extract `vendor_a`) |
| Wi-Fi calibration and BT address (`mediatek/mt6893/WIFI`, `BT_Addr`) | `nvdata.img` (unique to this unit) |
| Audio amp profile `aw87390_acf.bin` | `vendor` image |
| GPU | Panfrost on G77 needs no firmware blob |

These are proprietary and device-specific. They go into the built image only, never into a public repo.

## 7. Build environment (this PC)

- **WSL2 `archlinux`** (already installed) as the build host. Ryzen 7 5800X, 32 GB RAM, 229 GB free on C:.
- Packages: `aarch64-linux-gnu-gcc` or `clang/lld` (LLVM=1), `bc`, `cpio`, `dtc`, `qemu-user-static` plus `qemu-user-static-binfmt` (to chroot into the aarch64 rootfs), `arch-install-scripts`, `android-tools` (`mkbootimg`, `lpunpack`, `avbtool`, `simg2img`), `parted`/`sgdisk`, `e2fsprogs`.
- Output:
  - `out/boot-linux.img`, flashed to `boot_b`
  - `out/rp4pro-arch-hyprland.img.zst`, written to the microSD
  - optional `out/vbmeta-b-disabled.img`

## 8. Milestones

| # | Milestone | Done when |
|---|---|---|
| M0 | Build `rp4pro-combined` unmodified with its own busybox initramfs, flash to `boot_b`, boot | Kernel console on the panel; `set_active a` returns to Android |
| M1 | Our initramfs plus a minimal ALARM rootfs on microSD | Login on tty; SSH over the USB gadget |
| M2 | DRM/KMS + Panfrost/PanVK (Mesa) | Atomic KMS on the panel at 1334x750 landscape; GL and Vulkan work (kmscube, vkcube) |
| M2a | Handheld mode: gamescope session + console-style frontend | Boots straight into gamescope with the frontend on the built-in panel, gamepad driven |
| M2b | Desktop mode: Hyprland + Omarchy layer | Hyprland session for docked use with keyboard and mouse |
| M2.5 | **Priority:** external display: USB-C DP alt mode and micro HDMI | Desktop mode (and gamescope) drive an external monitor from either port, with hotplug |
| M3 | Wi-Fi/BT firmware, audio, gamepad, fan, charging services | Joins Wi-Fi, plays audio, gamepad events, fan curve, charges |
| M4 | Omarchy layer plus handheld input layer | Omarchy look and keybinds, usable without a keyboard |
| M5 | Reproducible `build.sh` producing both images | One command rebuilds everything from source plus our blobs |

### Priority: external display (portable and desktop use)

USB-C video output and micro HDMI output are project priorities, so the RP4 Pro works both as a handheld and docked as a
desktop (monitor, keyboard, mouse, USB-C hub). What we know so far:

- Both outputs appear to come from the SoC's single DisplayPort TX (`dp_tx`, 14800000). The board's crossbar
  (`TYPEC_MUX_RP4PRO_DPXBAR`, the `dp_switch`/`usb_dp` chip at i2c 0x50) routes it either to USB-C alt mode or towards
  the HDMI side (the stock dtbo's `odin_fpga` nodes, an AYN Odin-derived DP-to-HDMI path). Expect one external output at a
  time, unconfirmed.
- In the M0 boot log the kernel already registered `card1-DP-1` next to `card1-DSI-1`, and the DP TX driver probed
  ("DPTX ready ... SW HPD only").
- USB-C needs TCPM (`TYPEC_MT6360`, a module) loaded so DP alt mode negotiation and hotplug work. HDMI needs whatever
  enables the converter (FPGA/bridge power, its GPIOs) plus HPD.
- Desktop use also needs the USB-C port in host role (dual-role switching through TCPM) while charging, so a dock can
  provide power, display and USB at once.
- Userspace: Hyprland monitor rules for docked desktop use (panel off or mirrored, desktop scaling); gamescope output
  selection for playing on a TV or monitor from handheld mode.

### Two modes: handheld and docked

- **Handheld (portable):** not Hyprland. A gamescope session (Valve's micro-compositor) running a console-style
  frontend (for example ES-DE or Pegasus, to be chosen), gamepad only, on the built-in panel.
- **Docked (desktop):** Hyprland with the Omarchy layer, keyboard and mouse, on an external monitor.
- Switching: separate systemd/display-manager sessions; later possibly automatic on dock/undock (hotplug).
- gamescope needs Vulkan, so this depends on Mesa's PanVK for Mali-G77 (Valhall), plus working atomic KMS with planes.

## 9. Risks and open questions

- **gamescope needs Vulkan**: PanVK maturity on Mali-G77 (Valhall, first generation) is unknown and is the biggest
  risk for handheld mode. Check Mesa's PanVK support status before M2a; fallback is a GL-only frontend under a
  plain Wayland compositor (cage or similar).

- **No `fastboot boot`**: each kernel test needs a flash to `boot_b`. Recovery path: `set_active a` from fastboot, which stays reachable through LK.
- **Display stack** is a vendor DRM port, not upstream `mediatek-drm`. Hyprland needs atomic commits that work. If they don't, fallbacks are simpledrm (no GPU scanout) or fixing the driver.
- **Panfrost on Mali-G77** is less tested than G57/G610.
- **Wi-Fi/BT** depend on a downstream driver plus proprietary firmware.
- **A/B slot behaviour** (answered on device): after an unconfirmed slot-b boot, LK falls back to slot a and sets slot b's
  priority and tries to 0.
- **Upstream repo licence** shows "Other"/NOASSERTION in GitHub metadata. The kernel parts are GPL-2.0, but check before redistributing images.
- The author's research notes (`research/*.md`) referenced in comments are not public. Reaching out to them may save weeks.

Sources: our dumps in `device-backup/`; <https://github.com/skiretic/rp4pro-linux>; <https://github.com/MT6891-Mainline/linux>;
Omarchy 4.5 ARM support (<https://phoronix.com/news/Omarchy-4.5-Released>); Arch Linux ARM (<https://archlinuxarm.org/>).
