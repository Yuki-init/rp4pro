#!/bin/bash
# M2: an Arch Linux ARM build root (run through qemu-aarch64) that
#  1. downloads the test/runtime packages for the device into $W/pkgcache (offline install over ssh), and
#  2. builds skiretic/valkyrie (Vulkan for Mali-G77 on upstream panfrost) natively for aarch64.
set -euo pipefail
W=${RP4_WORK:-/root/rp4}; B=$W/buildroot; C=$W/pkgcache
mnt() { mount -t proc proc $B/proc; mount -t sysfs sys $B/sys; mount --bind /dev $B/dev; mount --bind /dev/pts $B/dev/pts; }
umnt() { for m in dev/pts dev sys proc; do umount -l $B/$m 2>/dev/null || true; done; }
trap umnt EXIT
if [ ! -f $B/.ready ]; then
  rm -rf $B; mkdir -p $B
  bsdtar -xpf $W/dl/ArchLinuxARM-aarch64-latest.tar.gz -C $B 2>/dev/null
  mnt
  cp -L --remove-destination /etc/resolv.conf $B/etc/resolv.conf
  # pacman's download sandbox (Landlock + user switch) cannot work under qemu-user in WSL: build root only
  grep -q '^DisableSandbox' $B/etc/pacman.conf || sed -i 's/^\[options\]/[options]\nDisableSandbox/' $B/etc/pacman.conf
  chroot $B pacman-key --init >/dev/null 2>&1
  chroot $B pacman-key --populate archlinuxarm >/dev/null 2>&1
  chroot $B pacman -Syu --noconfirm --needed base-devel git meson ninja cmake pkgconf python-mako python-packaging python-yaml \
     llvm clang libclc spirv-llvm-translator spirv-tools spirv-headers glslang \
     libdrm wayland wayland-protocols libx11 libxcb libxext libxrandr libxshmfence libxxf86vm libxfixes zstd expat elfutils \
     2>&1 | tail -3
  touch $B/.ready
else
  mnt; cp -L --remove-destination /etc/resolv.conf $B/etc/resolv.conf
fi

# 1. runtime + test packages for the device (download only, with every dependency the device lacks)
mkdir -p $C $B/var/cache/rp4pkgs
DEV_PKGS="mesa mesa-utils kmscube vulkan-icd-loader vulkan-tools libdrm gamescope seatd"
# resolve against a pristine package database so deps already on the device rootfs are not re-fetched
chroot $B bash -c "pacman -Sw --noconfirm --needed --cachedir /var/cache/rp4pkgs $DEV_PKGS" 2>&1 | tail -3
cp -n $B/var/cache/rp4pkgs/*.pkg.tar.* $C/ 2>/dev/null || true
echo "device packages: $(ls $C/*.pkg.tar.* | wc -l) files, $(du -sh $C | cut -f1)"
chroot $B pacman -Q mesa 2>/dev/null || chroot $B pacman -Si mesa | grep -E "^Version"
chroot $B pacman -Si gamescope 2>/dev/null | grep -E "^(Name|Version)" || echo "gamescope: not in ALARM repos"

# 2. valkyrie
cd $B/root
[ -d valkyrie/.git ] || git clone -q --depth 1 --branch valkyrie https://github.com/skiretic/valkyrie.git valkyrie
git -C valkyrie log -1 --format='valkyrie %h %cd %s'
chroot $B bash -c 'cd /root/valkyrie && rm -rf build && meson setup build --prefix=/usr --buildtype=release \
  -Dvulkan-drivers=panfrost -Dgallium-drivers= -Dopengl=false -Degl=disabled -Dgles1=disabled -Dgles2=disabled \
  -Dglx=disabled -Dgbm=disabled -Dplatforms=wayland,x11 -Dllvm=enabled -Dmesa-clc=enabled -Dprecomp-compiler=enabled' 2>&1 | tail -15
time chroot $B bash -c 'cd /root/valkyrie && ninja -C build -j$(nproc)' 2>&1 | tail -5
chroot $B bash -c 'cd /root/valkyrie/build/src/panfrost/vulkan && ls -la libvulkan_valkyrie.so valkyrie_icd.*.json'
mkdir -p $W/out/valkyrie
cp $B/root/valkyrie/build/src/panfrost/vulkan/libvulkan_valkyrie.so $B/root/valkyrie/build/src/panfrost/vulkan/valkyrie_icd.*.json $W/out/valkyrie/
file $W/out/valkyrie/libvulkan_valkyrie.so | cut -c1-100
cat $W/out/valkyrie/valkyrie_icd.*.json
