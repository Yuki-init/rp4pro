# M2b desktop mode (2026-12-11): Hyprland working, built-in controls confirmed

- Hyprland 0.57.2 (ALARM repo, Lua config ~/.config/hypr/hyprland.lua) on DSI-1, transform 3 -> 1334x750
  landscape; mirrored to micro-HDMI by the FPGA (notes/m25-hdmi.md), panel dark while docked.
- Session: rp4-desktop.service -> /usr/local/bin/rp4-desktop-session -> start-hyprland (Hyprland's watchdog
  launcher; never exec Hyprland directly) (alarm, logind seat0/tty1, seatd).
  Valkyrie GL env + AQ_DRM_DEVICES=/dev/dri/card1; aquamarine renders on renderD128 (Mali-G77 MC9 Panfrost,
  GLES 3.0 context: 3.2 is refused, harmless). rp4-desktop and rp4-handheld conflict; boot default = handheld.
  Switch: `systemctl start rp4-desktop` / `systemctl start rp4-handheld`.
- Packages: rp4build/out/pkgcache-m2b (hyprland, xdg-desktop-portal-hyprland, foot, fuzzel, waybar, mako,
  hyprpaper, hyprlock, hypridle, fonts, polkit) + build/pkg/wvkbd (AUR 0.21, build-pkg.sh wvkbd).
- Input without keyboard/mouse:
  * touch: hynitron reports panel-native portrait 750x1334; needs input.touchdevice transform 3 + output DSI-1
    (Hyprland does not follow the monitor transform by itself).
  * rp4-padmouse (build/tools/rp4-padmouse.c): pad -> uinput mouse + keys. Left stick pointer (R2 slow), right
    stick scroll, A/B left/right click, L3 middle, X Enter, Y on-screen keyboard, d-pad arrows, Start launcher
    (Super+R), Select Esc, Home close (Super+C), L1/R1 workspace -/+ (Super+[Shift+]Tab binds), L2 held = Super.
    /dev/uinput group input (etc/udev/rules.d/70-rp4-uinput.rules).
  * wvkbd-mobintl started hidden; toggle = SIGRTMIN (USR1 hide, USR2 show). Bug fixed: SIGCHLD ignored made
    system() report failure -> a new keyboard per press.
- Open: Omarchy layer (Omarchy aarch64 repo pkgs.omarchy.org/edge/aarch64);
  real keyboard/mouse needs M3 (Wi-Fi/BT) since USB-C is the SSH link.
- Look (2026-12-11): wallpaper via hyprpaper (~/.config/hypr/hyprpaper.conf, wallpaper.png 1920x1080 cover);
  fastfetch 2.72 + config (CPU shown as "MediaTek Dimensity 1100"); grim for screenshots; otf-font-awesome
  (waybar icons) + ttf-jetbrains-mono-nerd (foot.ini); locale en_US.UTF-8 generated on the device
  (/etc/locale.gen, /etc/locale.conf) and LANG exported by rp4-desktop-session. Screenshot: rp4-fastfetch.png
  in the project root.
- Auto mode (rp4-hdmi, AUTO_MODE=1 in /etc/rp4-hdmi.conf): HDMI connected -> rp4-desktop, disconnected ->
  rp4-handheld, after SWITCH_DELAY=3 s if the cable state still holds. rp4-desktop After=rp4-handheld so the old
  session is fully stopped first (without it Hyprland started while gamescope held DRM master and exited).
  rp4-handheld ExecCondition `rp4-hdmi want-handheld` skips handheld when docked, during the first 120 s of
  boot only. gpiomon --debounce-period is rejected by this GPIO line (EINVAL): no debounce; Restart=always.
  Confirmed by cable 2026-12-11: unplug -> ES-DE, replug -> Hyprland, both ways.
- Bar (2026-12-11): ~/.config/waybar/config.jsonc (rootfs-m2a-alarm) replaces the stock Sway example (its mpd
  module was the red "Disconnected"): hyprland/workspaces | clock | volume (tap: wiremix, right-tap: mute),
  bluetooth (tap: bluetui), wlan0, cpu, temp, battery, tray, power (rp4-power-menu: fuzzel -> Handheld mode /
  Reboot / Power off). polkit rule rootfs-m3/etc/polkit-1/rules.d/50-rp4-modes.rules lets alarm start/stop
  rp4-handheld/rp4-desktop only. Not yet seen live (needs a desktop session).
