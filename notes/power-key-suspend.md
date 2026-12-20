# Power button tap = suspend (2026-12-20, working on the device)

A short tap on the power button suspends (s2idle) in both handheld (gamescope + ES-DE) and desktop (Hyprland/Omarchy) mode.

## Pieces
- build/rootfs-m2a/usr/local/bin/rp4-powerkey (python, stdlib only) + etc/systemd/system/rp4-powerkey.service (root).
  Reads KEY_POWER from mtk-pmic-keys (mt6893.dtsi `power-key`, keycode 116, `wakeup-source`). Release within 1.0 s =
  tap -> `systemctl suspend`. Longer holds are ignored (the PMIC's hardware long-press reset is untouched).
- The wake press arrives after resume. It is recognised by the jump in CLOCK_BOOTTIME - CLOCK_MONOTONIC and ignored,
  plus 1.5 s of quiet after resume and 2 s after each suspend request, so waking never re-suspends.
- etc/systemd/logind.conf.d/90-rp4-power-key.conf: HandlePowerKey=ignore (Omarchy's 10-ignore-power-button.conf already
  says this; ours keeps it true without omarchy-settings). Default logind would power off on a tap.
- build/rootfs-omarchy-alarm/.config/hypr/bindings.lua: `hl.unbind("XF86PowerOff")` removes Omarchy's power menu on
  the key (still on Super+Escape).
- 36-build-card-image.sh enables rp4-powerkey.
- Options via `systemctl edit rp4-powerkey`: RP4_POWERKEY_TAP_MAX, RP4_POWERKEY_DEVICE, RP4_POWERKEY_DRYRUN=1.

## Install on the running card (from the laptop, device on USB)
    B=~/Projects/RP4Linux/rp4pro/build
    scp $B/rootfs-m2a/usr/local/bin/rp4-powerkey root@10.55.0.1:/usr/local/bin/
    scp $B/rootfs-m2a/etc/systemd/system/rp4-powerkey.service root@10.55.0.1:/etc/systemd/system/
    ssh root@10.55.0.1 mkdir -p /etc/systemd/logind.conf.d
    scp $B/rootfs-m2a/etc/systemd/logind.conf.d/90-rp4-power-key.conf root@10.55.0.1:/etc/systemd/logind.conf.d/
    scp $B/rootfs-omarchy-alarm/.config/hypr/bindings.lua root@10.55.0.1:/home/alarm/.config/hypr/bindings.lua  # check the old one first
    ssh root@10.55.0.1 'chown alarm: /home/alarm/.config/hypr/bindings.lua; systemctl daemon-reload'
The scripted card build (36-build-card-image.sh) includes all of it.

## Results 2026-12-20 (kernel 7.4.0-rc6-rp4-m5)
- pm_test devices + freeze: every driver suspends and resumes, rc 0, panel unblanks.
- `rtcwake -m freeze -s 15`: real s2idle about 14 s, RTC wake (IRQ 236), suspend_stats fail 0. rp4pro-mcupm enables
  the s2idle CPU state for the sleep.
- Raw key events: clean press/release pairs (tap 0.17 s, hold 3.35 s), no autorepeat.
- Handheld: tap -> slept 11.2 s, tap -> back in ES-DE, controls fine; the wake press was ignored as designed.
- Desktop: tap -> slept 9.8 s, woke, no Omarchy power menu, no lock screen (the owner has no screen lock configured).
- Installed live on the card; the device's ~/.config/hypr/bindings.lua had the unbind appended (old copy:
  /root/bindings.lua.pre-powerkey). Not captured into build/card yet.
- Gotcha: reading /sys/power/wakeup_count blocks while wakeup events are in progress; don't read it over ssh.

## Test plan (as run)
1. Drivers only, no real sleep: `echo devices > /sys/power/pm_test; echo freeze > /sys/power/state; echo none > /sys/power/pm_test`,
   then dmesg for suspend/resume errors (display/GCE, panfrost, Wi-Fi, BT, audio, type-C).
2. Real s2idle with a timed wake if rtcwake works: `rtcwake -m freeze -s 10`. Check panel, gamescope/Hyprland, sound, Wi-Fi.
3. `RP4_POWERKEY_DRYRUN=1` first (journalctl -u rp4-powerkey -f), then real taps in both modes; wake with the power key.
4. Desktop: Omarchy's omarchy-sleep-lock would lock before sleep if a screen lock were configured; none is.
If a sleep never wakes: hold power for the hardware reset (it has come back to Linux before), then `systemctl disable rp4-powerkey`.
