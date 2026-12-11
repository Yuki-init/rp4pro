**Retroid Pocket 4 Pro (Dimensity 1100 / MT6893): mainline Linux + Arch Linux ARM progress**

Goal: Arch Linux ARM on the RP4 Pro with two modes: handheld = gamescope + a console-style frontend, docked = Hyprland/Omarchy desktop. No installer, no disk encryption, Android stays.

**Status**
✅ Mainline 7.3.4 kernel boots (device kernel by skiretic: github.com/skiretic/rp4pro-linux, `rp4pro-combined` branch)
✅ Arch Linux ARM boots from microSD to a login prompt
✅ Text console on the built-in screen
✅ USB-C to PC: serial console (CDC-ACM) + USB networking (NCM) with SSH. (Win 11 drivers built in)
⏳ Next: display/GPU (mediatek DRM + Panfrost/PanVK)
⭐ Priority: USB-C video out + micro HDMI out, for docked desktop use
⏳ Later: Wi-Fi/BT firmware, audio, gamepad, fan, charging

**How it boots**
• Bootloader unlocked. The Linux kernel goes in `boot_b`; Android stays on slot a. Linux never loads the internal UFS.
• LK panics on `fastboot boot`, so every test means flashing `boot_b`.
• Dual boot without a PC: a root script run from stock Settings → Run script writes the A/B record in `misc` as "slot b, 1 try, not marked successful". Linux boots once; on the next reboot LK falls back to Android by itself.
• The kernel has its own initramfs. It sets up a configfs USB gadget, finds the ext4 partition labelled `rp4root` on the SD card and switch_roots to systemd (rescue shell over USB serial on failure).
• SD card: p1 FAT32 (scripts/logs, Android-visible), p2 ext4 root.

**Gotchas**
• The built-in `g_multi` gadget fails (-22) on this board; configfs ACM+NCM works.
• Stock "Run script" starts every line at once and seems to drop very long lines: keep the logic in one file and launch it with one line.
• After an unconfirmed slot-b boot, LK sets slot b's priority and tries to 0.

Big thanks to skiretic for the device kernel. Happy to share scripts. Unlocking/flashing at your own risk.
