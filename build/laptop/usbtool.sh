#!/bin/bash
# [laptop, on the host] Runs adb or fastboot from the build container with the host's USB bus passed through,
# so nothing is installed on the laptop itself.  Install as ~/Projects/RP4Linux/rp4build/bin/adb and ~/Projects/RP4Linux/rp4build/bin/fastboot
# (symlinks to this file); the tool is chosen by the name it is called as.
T=$(basename "$0")
case "$T" in adb|fastboot) ;; *) echo "call as adb or fastboot"; exit 2;; esac
exec sudo systemd-nspawn -q -D "$HOME/Projects/RP4Linux/rp4build/buildroot" --bind=/dev/bus/usb --property="DeviceAllow=char-usb_device rwm" --bind="$HOME/Projects/RP4Linux/rp4build:/work" \
  --bind="$HOME/Projects/RP4Linux/rp4pro:/project" --chdir=/work "/usr/bin/$T" "$@" 2> >(grep -v "future version of systemd-nspawn" >&2)
