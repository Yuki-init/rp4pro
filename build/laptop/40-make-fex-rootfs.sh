#!/bin/bash
# Runs ON the build laptop (x86_64 Arch): builds the x86_64 + multilib Arch tree that serves as
#  1. X86_DEV_ROOTFS (sysroot) for building FEX's guest thunk libraries in the aarch64 container, and
#  2. FEX's guest RootFS on the handheld (Proton-GE runs inside it).
# Output: ~/Projects/RP4Linux/rp4build/fex/x86-rootfs (dir) and out/fex-rootfs-x86_64.tar.zst
set -euo pipefail
D=~/Projects/RP4Linux/rp4build; R=$D/fex/x86-rootfs; C=$D/fex/pacman-x86.conf
mkdir -p "$D/fex" "$D/out"
cat > "$C" <<'EOF'
[options]
Architecture = x86_64
SigLevel = Required DatabaseOptional
ParallelDownloads = 8
NoExtract = usr/share/man/* usr/share/info/* usr/share/doc/* usr/share/gtk-doc/*
[core]
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
[extra]
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
[multilib]
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
EOF

PKGS=(
  # base userland + Proton's launcher script (python)
  bash coreutils findutils grep sed gawk which file tar gzip xz zstd procps-ng util-linux python
  # sysroot for the thunk build: libc/libstdc++ headers + crt, 64 and 32 bit
  glibc lib32-glibc gcc gcc-libs lib32-gcc-libs linux-api-headers
  # graphics (headers for thunks; guest libs get replaced by thunks at run time)
  vulkan-icd-loader lib32-vulkan-icd-loader vulkan-headers libglvnd lib32-libglvnd mesa lib32-mesa
  libdrm lib32-libdrm wayland lib32-wayland libxshmfence lib32-libxshmfence xorgproto
  libx11 lib32-libx11 libxext lib32-libxext libxrandr lib32-libxrandr libxi lib32-libxi
  libxcursor lib32-libxcursor libxinerama lib32-libxinerama libxcomposite lib32-libxcomposite
  libxrender lib32-libxrender libxfixes lib32-libxfixes libxxf86vm lib32-libxxf86vm
  libxkbcommon lib32-libxkbcommon
  # audio / input / fonts / crypto used by Wine
  alsa-lib lib32-alsa-lib libpulse lib32-libpulse sdl2-compat
  freetype2 lib32-freetype2 fontconfig lib32-fontconfig ttf-liberation
  gnutls lib32-gnutls dbus libunwind lib32-libunwind
  # diagnostics: vulkaninfo, vkcube, glxinfo, eglinfo (check that the thunks reach Valkyrie)
  vulkan-tools mesa-utils
)

sudo mkdir -p "$R/var/lib/pacman" "$R/var/cache/pacman/pkg"
sudo pacman --noconfirm --needed --config "$C" --root "$R" --dbpath "$R/var/lib/pacman" \
  --cachedir "$R/var/cache/pacman/pkg" --gpgdir /etc/pacman.d/gnupg -Sy "${PKGS[@]}"
sudo rm -rf "$R/var/cache/pacman/pkg"/*
# No x86 GPU drivers will ever work here: Vulkan/GL come from FEX thunks to the host's Valkyrie.
sudo rm -f "$R"/usr/share/vulkan/icd.d/*.json
sudo du -sh "$R"
sudo tar -C "$R" --numeric-owner -I 'zstd -T0 -10' -cf "$D/out/fex-rootfs-x86_64.tar.zst" .
sha256sum "$D/out/fex-rootfs-x86_64.tar.zst" | tee "$D/out/fex-rootfs-x86_64.tar.zst.sha256"
ls -lh "$D/out/fex-rootfs-x86_64.tar.zst"
