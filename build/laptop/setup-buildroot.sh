#!/bin/bash
# Runs ON the aarch64 build laptop. Creates ~/Projects/RP4Linux/rp4build/buildroot: an Arch Linux ARM container (systemd-nspawn)
# with the Mesa/Valkyrie build tools. The laptop's own system is not changed (no packages installed on it).
set -euo pipefail
D=~/Projects/RP4Linux/rp4build; B=$D/buildroot; mkdir -p $D/dl $D/out
cd $D/dl
F=ArchLinuxARM-aarch64-latest.tar.gz
VERIFIED=42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319   # md5 + GPG verified on the PC
[ -f $F ] || curl -sSfLO http://os.archlinuxarm.org/os/$F
if [ "$(sha256sum $F | cut -d' ' -f1)" != "$VERIFIED" ]; then
  echo "tarball differs from the one verified on the PC: checking its own signature"
  curl -sSfL -o $F.sig http://os.archlinuxarm.org/os/$F.sig
  export GNUPGHOME=$D/dl/gnupg; mkdir -p -m700 $GNUPGHOME
  gpg -q --batch --keyserver hkps://keyserver.ubuntu.com --recv-keys 68B3537F39A313B3E574D06777193F152BDBE6A6
  gpg --batch --status-fd 1 --verify $F.sig $F 2>/dev/null | grep -q "VALIDSIG 68B3537F39A313B3E574D06777193F152BDBE6A6" || { echo "SIGNATURE CHECK FAILED"; exit 1; }
fi
echo "tarball OK"
if [ ! -f $B/.ready ]; then
  sudo rm -rf $B; sudo mkdir -p $B
  sudo bsdtar -xpf $D/dl/$F -C $B
  NS="sudo systemd-nspawn -q --resolv-conf=replace-host -D $B"
  $NS pacman-key --init >/dev/null 2>&1
  $NS pacman-key --populate archlinuxarm >/dev/null 2>&1
  $NS pacman -Syu --noconfirm --needed base-devel git meson ninja cmake pkgconf python-mako python-packaging python-yaml \
     llvm clang libclc spirv-llvm-translator spirv-tools spirv-headers glslang \
     libdrm wayland wayland-protocols libx11 libxcb libxext libxrandr libxshmfence libxxf86vm libxfixes zstd expat elfutils 2>&1 | tail -3
  sudo touch $B/.ready
fi
sudo systemd-nspawn -q -D $B bash -c 'uname -m; pacman -Q clang meson llvm | tr "\n" " "; echo'
