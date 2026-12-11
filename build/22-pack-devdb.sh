#!/bin/bash
# Packs the device rootfs package database (rootfs-m1:/var/lib/pacman) as devdb/ for the build laptop.
set -euo pipefail
O="/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/out/devdb.tar.gz"
cd /root/rp4/rootfs-m1/var/lib
tar -czf "$O" --transform 's,^pacman,devdb,' pacman
ls -la "$O"; tar -tzf "$O" | head -3
