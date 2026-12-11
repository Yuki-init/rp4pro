#!/bin/bash
# Downloads everything the device needs to go from the rootfs-m1 package set to a full upgrade plus the
# M2 packages, resolved against a copy of the device rootfs package database (Arch does not support
# partial upgrades). Output: $W/pkgcache-m2/ (copy to the device, then: pacman -U --needed /path/*.pkg.tar.*)
set -euo pipefail
W=${RP4_WORK:-/root/rp4}; B=$W/buildroot; R=$W/rootfs-m1; C=$W/pkgcache-m2
PKGS="mesa mesa-utils kmscube vulkan-icd-loader vulkan-tools libdrm gamescope seatd"
[ -f $B/.ready ] || { echo "run 20-buildroot-valkyrie.sh first"; exit 1; }
mount -t proc proc $B/proc; mount --bind /dev $B/dev
trap 'umount -l $B/dev $B/proc 2>/dev/null || true' EXIT
cp -L --remove-destination /etc/resolv.conf $B/etc/resolv.conf
rm -rf $B/tmp/devdb $B/tmp/devroot; mkdir -p $B/tmp/devroot $C $B/var/cache/m2pkgs
cp -a $R/var/lib/pacman $B/tmp/devdb
# the device database and the device's (empty) root: only package files are fetched, nothing is installed
chroot $B pacman --dbpath /tmp/devdb --root /tmp/devroot --cachedir /var/cache/m2pkgs \
  -Syuw --noconfirm --needed $PKGS 2>&1 | grep -E "Total|error|warning|::" | tail -8
cp -n $B/var/cache/m2pkgs/*.pkg.tar.* $C/ 2>/dev/null || true
echo "upgrade set: $(ls $C/*.pkg.tar.* | wc -l) packages, $(du -sh $C | cut -f1)"
ls $C | grep -E "^(mesa|gamescope|vulkan|kmscube|linux-firmware|systemd)-[0-9]" || true
