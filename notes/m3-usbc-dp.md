# USB-C DisplayPort (2026-12-11, in progress)

## Direct USB-C monitor WORKS at 2560x1440@60 (2026-12-11, kernel 133eda7c, boot_b)
Fixes in mtk_dp.c / mtk_dp_intf.c (kernel fork rp4-m4u):
- connector status = USB-C HPD (not dp_ready): status dropped during each modeset's retraining -> compositor
  disabled DP-1 -> endless flapping.
- "connected" reported only with an EDID; last good EDID cached while HPD high and served by get_modes during
  retraining (Hyprland had kept the 640x480 fallback).
- CRTC disable with sink plugged in only mutes video: the vendor SW HPD disconnect raced the next enable
  (DPTX powered off under an active CRTC: blank screen).
- DP_INTF TVDPLL table had no entry for 2560x1440/2560x1600 (ran at ~83 MHz, sink "in sync" but blank):
  mt6983 values (D8, 0x821293B1 = 241.5 MHz; 0x8214A762 = 268.5 MHz). Measured "calc pixel clock = 241 MHz".
- Retroid's spec says USB-C output 1080p; the SoC table has 4K30 (297 MHz), so 1440p60 is within the clock range.
- Images: boot-linux-m3.img 133eda7c (current); older steps kept as boot-linux-m3-{147dc3ec,7b543f72,a121baa7}.img.

## First picture: USB-C hub/dock (HDMI) (2026-12-11 evening)
- Dock: PD partner (peripheral), DP alt mode SVID ff01, VDO 0x0c05 (pins C and D), reports
  "multi-function preferred". RP4 is host + VBUS source. Hub (5 ports), card reader (sda/sdb), RTL8153
  Ethernet (enu1u3, r8152) and a USB keyboard all enumerate: USB host mode through a dock works.
- Pin D (Linux default because of the dock's preference): rp4pro-dpxbar has no pin D setting (stock RP4
  capture only had pin C), crossbar stays at defaults (no DP lanes), AUX NACKs, training fails 6x and the
  DPTX gives up.
- `echo C > /sys/bus/typec/devices/port0-partner.0/displayport/pin_assignment` -> crossbar CONF 3 (stock
  flip setting), then `echo disconnect/connect > /sys/devices/platform/14800000.dp_tx/rp4_dp`: DPCD 1.4,
  sink count 1, EDID (1920x1080), HBR3 x2 training PASS, Output Video enable, DP-1 connected. PICTURE on
  the monitor (ES-DE through gamescope).
- But only the top-left ~70%: gamescope put its 1334x750 ES-DE buffer on a plane scaled to 1920x1080; the
  mediatek_v2 plane check allowed scaling on every CRTC (MTK_DRM_OPT_RPO), the external path
  (OVL -> RDMA4 -> DP_INTF) has no resizer, so it was scanned out 1:1.
- Fixes (kernel bfc02679, flashed to boot_b, VERIFIED full screen on the dock, pin C chosen automatically,
  training PASS first try): mtk_drm_plane.c allows scaling on CRTC 0 only; typec_displayport gets
  `prefer_dp_only` (rootfs-m3/etc/modprobe.d/rp4-typec.conf sets it) so pin C is chosen over D (the USB
  controller is USB 2.0 only, nothing lost). Type-C stack now loaded at boot
  (rootfs-m3/etc/modules-load.d/rp4-typec.conf).
- Reference for other pin assignments (not used): MediaTek pi3dpx1205a.c/.h, CONF 6/7 = USB3 + 2-lane DP
  (normal/flipped), EQ bytes 25 25 35 25 / 25 35 25 25 (0x35 = the USB3 channel).
- The direct USB-C monitor earlier ("no signal", pin C, 2560x1440) is NOT explained by the scaling bug
  (that still gives a picture); difference to the dock: 2560x1440 mode and HBR2. Retest at 1080p.

## What works
- Load order (not at boot; charger probe writes charger registers): mt6360_charger, tcpci_mt6360,
  typec_displayport. No module aliases, so nothing autoloads them. tcpci_mt6360 waits for the OTG VBUS regulator
  from mt6360_charger.
- With a USB-C monitor: port host/sink (monitor powers the RP4, AICR 1.5 A, charger caps 1.5 A / 4.35 V as image
  37c), DP alt mode active (SVID ff01, pin assignment C), rp4pro-dpxbar dp-c, SW HPD, AUX + EDID (2560x1440,
  1920x1080, ...), link training PASS at HBR2 x2 (DPCD 202 = 77, 204 = 81, 205 = 03), "Output Video enable".
  gamescope moved ES-DE to DP-1 at 2560x1440@60 (crtc-1), DSI off.

## What does not
- Monitor: "no signal" at 2560x1440 (gamescope) and in a 1080p modetest attempt (that attempt never ran: see hang).
- After stopping gamescope with DP live: HPD storm (connect/disconnect loop, EDID NULL, DP island power cycling,
  TCPC fault alerts > 120), `mtk_rdma_cal_golden_setting invalid vrefresh 0`, `release_fence no session for CRTC1`.

## Userspace hang: SOLVED (2026-12-11)
- Cause: serial-getty@ttyGS0 (USB gadget serial console). util-linux 2.42 agetty holds a BSD flock on
  /dev/console while it writes its prompt to ttyGS0. With a USB-C dock/monitor the port is HOST, the gadget
  has no host, the write blocks forever in n_tty_write (wait_woken). PID 1 (systemd 262) takes the same
  /dev/console flock when it starts/stops a tty session (rp4-handheld/rp4-desktop on tty1) and sleeps in
  flock() (state S, no D-state anywhere); logind and every new ssh session then wait on PID 1. Pulling the
  cable tears down the gadget, the write fails, the lock drops, everything continues (no reboot needed).
- Captured with /root/hangwatch.sh (watch only): /proc/locks showed `FLOCK WRITE <agetty pid> 00:09:15`
  (devtmpfs inode 15 = /dev/console) with `-> FLOCK WRITE 1 00:09:15` waiting.
- Explains every earlier hang (all with a monitor attached = no USB host, including the two without Type-C
  drivers) and why it never happened on the laptop.
- Fix: serial-getty@ttyGS0 disabled on the device and no longer enabled by the rootfs scripts.
  Logins: tty1, ssh over USB network or Wi-Fi.
- Verified: dock plug -> rp4-usbc -> handheld stopped, Hyprland started (DSI-1 1334x750 + DP-1 1920x1080
  extended), no hang.

## (history) Userspace hang on `systemctl stop rp4-handheld` (3 times)
- Symptom: systemd stops answering within ~9 s (logind "Failed to start session scope: Connection timed out"),
  ssh sessions never start, ping fine, kernel log silent, NO D-state tasks (sysrq w empty, /proc/*/stat no D).
- All 3 hangs had the USB-C monitor plugged in (once with the DP modules loaded, twice without any Type-C driver).
- 3 clean repros with USB-C to the laptop instead: < 60 s and > 60 s uptime (deep idle not it), over USB and over
  Wi-Fi ssh (Wi-Fi not it), PipeWire/WirePlumber/RTKit running in all of them (not it).
- Repro tools: /root/hangcap.sh on the device (capture: pid1 wchan/stack, per-thread CPU + sched class, RT threads;
  recovery: SIGKILL alarm processes, then rtkit; no forced reboot).
- Do NOT force a reboot (sysrq b / panic): the next boot fell back to Android slot a (A/B fallback); a manual
  power-button reboot came back to Linux. Back to Linux: adb reboot bootloader, fastboot set_active b, reboot.
