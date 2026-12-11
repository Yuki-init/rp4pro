# USB-C DisplayPort (2026-12-11, in progress)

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

## Userspace hang on `systemctl stop rp4-handheld` (3 times)
- Symptom: systemd stops answering within ~9 s (logind "Failed to start session scope: Connection timed out"),
  ssh sessions never start, ping fine, kernel log silent, NO D-state tasks (sysrq w empty, /proc/*/stat no D).
- All 3 hangs had the USB-C monitor plugged in (once with the DP modules loaded, twice without any Type-C driver).
- 3 clean repros with USB-C to the laptop instead: < 60 s and > 60 s uptime (deep idle not it), over USB and over
  Wi-Fi ssh (Wi-Fi not it), PipeWire/WirePlumber/RTKit running in all of them (not it).
- Repro tools: /root/hangcap.sh on the device (capture: pid1 wchan/stack, per-thread CPU + sched class, RT threads;
  recovery: SIGKILL alarm processes, then rtkit; no forced reboot).
- Do NOT force a reboot (sysrq b / panic): the next boot fell back to Android slot a (A/B fallback); a manual
  power-button reboot came back to Linux. Back to Linux: adb reboot bootloader, fastboot set_active b, reboot.
