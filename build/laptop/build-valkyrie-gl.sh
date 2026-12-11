#!/bin/bash
# Runs ON the build laptop: builds Valkyrie's OpenGL/EGL/GBM stack (gallium panfrost + kmsro, knows the Mali-G77)
# into the prefix /opt/valkyrie-gl, so it can sit beside Arch's Mesa on the device. Use it with:
#   __EGL_VENDOR_LIBRARY_FILENAMES=/opt/valkyrie-gl/share/glvnd/egl_vendor.d/50_mesa.json
#   LD_LIBRARY_PATH=/opt/valkyrie-gl/lib  GBM_BACKENDS_PATH=/opt/valkyrie-gl/lib/gbm  LIBGL_DRIVERS_PATH=/opt/valkyrie-gl/lib/dri
# Output: out/valkyrie-gl.tar.zst (extract at / on the device).
set -euo pipefail
D=~/Projects/RP4Linux/rp4build; B=$D/buildroot
NS="sudo systemd-nspawn -q --resolv-conf=replace-host -D $B --setenv=LIBCLANG_PATH=/usr/lib/llvm22/lib"   # see build-valkyrie.sh
$NS pacman -S --noconfirm --needed libglvnd libx11 libxext libxfixes libxshmfence libxxf86vm libxrandr wayland wayland-protocols \
  > $D/valkyrie-gl-deps.log 2>&1 || { tail -10 $D/valkyrie-gl-deps.log; exit 1; }
$NS bash -c 'cd /root/valkyrie && rm -rf build-gl && meson setup build-gl --prefix=/opt/valkyrie-gl --libdir=lib --buildtype=release \
  -Dgallium-drivers=panfrost -Dvulkan-drivers= -Dopengl=true -Degl=enabled -Dgles1=disabled -Dgles2=enabled -Dglvnd=enabled \
  -Dglx=disabled -Dgbm=enabled -Dplatforms=wayland,x11 -Dllvm=enabled -Dmesa-clc=enabled -Dprecomp-compiler=enabled \
  -Dgallium-va=disabled -Dgallium-rusticl=false -Dvideo-codecs=' > $D/valkyrie-gl-meson.log 2>&1 \
  || { tail -30 $D/valkyrie-gl-meson.log; exit 1; }
time $NS bash -c 'ninja -C /root/valkyrie/build-gl -j$(nproc) && rm -rf /root/vgl-dest && DESTDIR=/root/vgl-dest ninja -C /root/valkyrie/build-gl install' \
  > $D/valkyrie-gl-ninja.log 2>&1 || { tail -30 $D/valkyrie-gl-ninja.log; exit 1; }
sudo tar -C $B/root/vgl-dest --zstd -cf $D/out/valkyrie-gl.tar.zst opt
sudo chown $(id -u):$(id -g) $D/out/valkyrie-gl.tar.zst
tar --zstd -tf $D/out/valkyrie-gl.tar.zst | grep -E '\.so|json' | head -20
