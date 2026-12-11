#!/bin/bash
# Runs ON the build laptop. In the buildroot container:
#  1. downloads the full upgrade + M2 packages for the device, resolved against the device's own package
#     database (devdb.tar.gz, from the PC's rootfs-m1) -> ~/Projects/RP4Linux/rp4build/out/pkgcache-m2/
#  2. builds skiretic/valkyrie (Vulkan only) -> ~/Projects/RP4Linux/rp4build/out/valkyrie/
set -euo pipefail
D=~/Projects/RP4Linux/rp4build; B=$D/buildroot
NS="sudo systemd-nspawn -q --resolv-conf=replace-host -D $B"
PKGS="mesa mesa-utils vulkan-icd-loader vulkan-tools vulkan-mesa-layers libdrm gamescope seatd libinput"

# 1. device upgrade set
# (not under /tmp: systemd-nspawn mounts a fresh tmpfs there)
sudo rm -rf $B/var/lib/rp4devdb $B/var/lib/rp4devroot $B/var/cache/m2pkgs
sudo mkdir -p $B/var/lib/rp4devroot $B/var/cache/m2pkgs
sudo tar -xzf $D/devdb.tar.gz -C $B/var/lib && sudo mv $B/var/lib/devdb $B/var/lib/rp4devdb   # the device's /var/lib/pacman
$NS pacman --dbpath /var/lib/rp4devdb --root /var/lib/rp4devroot --cachedir /var/cache/m2pkgs -Syuw --noconfirm --needed $PKGS > $D/m2-download.log 2>&1 \
  || { tail -20 $D/m2-download.log; echo DOWNLOAD FAILED; exit 1; }
grep -E "Total|warning|Packages \(" $D/m2-download.log | cut -c1-200 | tail -6
mkdir -p $D/out/pkgcache-m2
sudo cp -n $B/var/cache/m2pkgs/*.pkg.tar.* $D/out/pkgcache-m2/ 2>/dev/null || true
sudo chown -R $(id -u):$(id -g) $D/out
echo "upgrade set: $(ls $D/out/pkgcache-m2/*.pkg.tar.* | wc -l) packages, $(du -sh $D/out/pkgcache-m2 | cut -f1)"
ls $D/out/pkgcache-m2 | grep -E "^(mesa|gamescope|vulkan-icd-loader|systemd|linux-firmware)-[0-9]" || true

# 1b. kmscube and drm_info are not packaged for aarch64: build them (against the same up-to-date libraries)
$NS pacman -S --noconfirm --needed mesa libdrm json-c > $D/tools-deps.log 2>&1 || { tail -10 $D/tools-deps.log; exit 1; }
$NS bash -c 'set -e; mkdir -p /root/tools; cd /root/tools
  [ -d kmscube ] || git clone -q --depth 1 https://gitlab.freedesktop.org/mesa/kmscube.git
  [ -d drm_info ] || git clone -q --depth 1 https://gitlab.freedesktop.org/emersion/drm_info.git
  for t in kmscube drm_info; do (cd $t && rm -rf build && meson setup build --prefix=/usr -Dbuildtype=release >/dev/null && ninja -C build >/dev/null) && echo "$t built"; done' 2>&1 | grep -v "future version"
mkdir -p $D/out/tools
sudo cp $B/root/tools/kmscube/build/kmscube $B/root/tools/drm_info/build/drm_info $D/out/tools/
sudo chown -R $(id -u):$(id -g) $D/out/tools; file $D/out/tools/* | cut -c1-100

# 2. valkyrie: see build-valkyrie.sh
bash $D/build-valkyrie.sh
