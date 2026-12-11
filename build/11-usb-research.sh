#!/bin/bash
K=/root/rp4/linux
B=$(ls $K/arch/arm64/kernel/rp4pro-drm-gpu-audio-board.dts 2>/dev/null || ls $K/arch/arm64/boot/dts/mediatek/mt6893-retroid-rp4pro-drm-gpu-audio.dts)
echo "board: $B"
F=$(grep -l "11201000" $K/arch/arm64/boot/dts/mediatek/mt6893*.dts* | head -5); echo "$F"
for f in $F; do echo "== $f"; grep -n -B2 -A28 "usb@11201000\|ssusb\b\|&ssusb" $f | grep -vE "^\s*$" | head -60; done
grep -rn "USB_G_MULTI\|g_multi\|configfs\|ttyGS" $K/arch/arm64/configs/rp4pro* | head
D=/mnt/c/Users/<user>/Desktop/dimensity\ 1100\ Linux/build/out/m0-run1/rp4-m0-dmesg.txt
grep -nE "mtu3|ssusb|usb|role|tcpc|typec|11201000" "$D" | head -30
