# M2.5: micro-HDMI (2026-12-11): working, mirror only

## How the hardware does it
- micro-HDMI is NOT the SoC DP TX. A board FPGA ("odin_fpga", stock driver drivers/misc/retrostation/hdmi.c,
  built into the stock kernel) taps the built-in panel's MIPI DSI stream and outputs HDMI, rotated to landscape
  and scaled to the monitor. Stock Android shows only "Built-in Screen" 750x1334 and /sys/class/switch/hdmi = 0
  while the monitor shows a picture.
- Evidence: stock DT (dtbo_a fragment@3 odin_fpga / odin_fpga_irq), Android mt_gpio dumps with HDMI working
  (notes/hdmi-android/), and Linux: powering the FPGA alone mirrors ES-DE; DP TX AUX never answers (not wired).
- Pins (same order as stock): GPIO158 1.2 V en, GPIO159 3.3 V en, GPIO15 5 V en (HDMI +5V), GPIO8 FPGA reset
  (active low). GPIO11 "gpio_audio_channel" (stock: input), GPIO7 HDMI HPD (stock: input, no pull).
  No firmware load: the FPGA configures itself.

## Stock driver behaviour (disassembled from the stock kernel, notes in this file)
Recovered without symbols: string xrefs (ADRP+ADD) into the stock Image, llvm-objdump of 0x9d8a00-0x9db900
(rp4build/out/stock-hdmi.ann). drivers/misc/retrostation/{gpio,hdmi}.c:
- ayn_fpga_pinctrl_init: GPIO15 (5 V) output 1 at boot; GPIO158/159 output 0 (sysfs names fpga_en_1v2 /
  fpga_en_3v3); GPIO8 output 0 (sysfs name "fpga_io" = the reset line).
- hdmi_eint_work_funs: HPD = GPIO7, ACTIVE LOW (0 = connected), edge-triggered with a debounce delay; on change
  calls the "HDMI" handler with insert/pull_out.
- power (0x9da648): on = 1V2 + 3V3 high, 200 ms, reset 1 / 10 ms / 0 / 10 ms / 1; off = 3V3, 1V2 low.
- hdmi_insert: uevent, FPGA power on, then (unless a keep-screen flag is set) saves the LCD backlight level and
  sets it to 0 - stock docked mode = panel dark, DSI still running. hdmi_pull_out: FPGA off, backlight restored.
- No I2C/SPI/firmware for the FPGA in stock DT or code: fixed-function DSI tap, rotate + scale to the monitor.

## Linux
- /usr/local/bin/rp4-hdmi daemon (rp4-hdmi.service, enabled): the stock behaviour above. GPIO15 on, follows
  GPIO7 with gpiomon; connect = FPGA power sequence + backlight off (PANEL_OFF=1 in /etc/rp4-hdmi.conf),
  disconnect = FPGA off + backlight on. Manual: rp4-hdmi on|off|status|panel on|off.
- Confirmed by eye 2026-12-11: panel dark + monitor shows ES-DE while connected; unplug -> panel back on;
  replug -> monitor back, panel dark.
  Files: build/rootfs-m2a, deployed by build/laptop/deploy-m2a.sh (needs libgpiod, rp4build/out/pkgcache-m25).
- Confirmed: mirror of ES-DE, landscape, fills the monitor; survives reboot.
- Docked without the internal screen: the DSI pipeline must keep running, so only the backlight goes off (as stock).

## Limits / open
- HDMI resolution is the panel's (1334x750 landscape); no separate desktop over HDMI. A real external display
  (own resolution, extended desktop) needs USB-C DP alt mode (kernel work exists, untested: tcpci_mt6360 +
  typec_displayport by hand, rp4_dp sysfs test file on 14800000.dp_tx).
- Proper fix later: DT (regulators/gpio-hogs or a small driver) instead of a userspace service.
