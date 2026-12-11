#!/bin/bash
BB=/root/rp4/out/busybox; I="/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/initramfs-m1/init"
sed 's/\r$//' "$I" > /tmp/init-m1 && $BB sh -n /tmp/init-m1 && echo "syntax OK"
for a in findfs switch_root cttyhack setsid mountpoint seq tee grep sed cut mount umount dmesg sleep ln ls cp mkdir; do $BB --list | grep -qx $a || echo "MISSING applet: $a"; done; echo "applets checked"
