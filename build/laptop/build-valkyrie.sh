#!/bin/bash
# Runs ON the build laptop: builds only skiretic/valkyrie in the buildroot container.
set -euo pipefail
D=~/Projects/RP4Linux/rp4build; B=$D/buildroot
NS="sudo systemd-nspawn -q --resolv-conf=replace-host -D $B"
# bindgen 0.73 + libclang 23 turns size_t into an opaque blob (clang 23's __size_t sugar), which breaks
# kraid/decode.rs. Run bindgen against libclang 22 instead (clang22 installs beside clang 23).
NS="$NS --setenv=LIBCLANG_PATH=/usr/lib/llvm22/lib"
$NS pacman -S --noconfirm --needed rust rust-bindgen cbindgen clang22 > $D/rust-deps.log 2>&1 || { tail -10 $D/rust-deps.log; exit 1; }
# 2. valkyrie
if ! sudo test -d $B/root/valkyrie/.git; then sudo git clone -q --depth 1 --branch valkyrie https://github.com/skiretic/valkyrie.git $B/root/valkyrie; fi
sudo git -C $B/root/valkyrie log -1 --format='valkyrie %h %cd %s'
$NS bash -c 'cd /root/valkyrie && rm -rf build && meson setup build --prefix=/usr --buildtype=release \
  -Dvulkan-drivers=panfrost -Dgallium-drivers= -Dopengl=false -Degl=disabled -Dgles1=disabled -Dgles2=disabled \
  -Dglx=disabled -Dgbm=disabled -Dplatforms=wayland,x11 -Dllvm=enabled -Dmesa-clc=enabled -Dprecomp-compiler=enabled' > $D/valkyrie-meson.log 2>&1 \
  || { tail -30 $D/valkyrie-meson.log; exit 1; }
time $NS bash -c 'ninja -C /root/valkyrie/build -j$(nproc)' > $D/valkyrie-ninja.log 2>&1 || { tail -30 $D/valkyrie-ninja.log; exit 1; }
mkdir -p $D/out/valkyrie
V=$B/root/valkyrie/build/src/panfrost/vulkan
sudo sh -c "cp $V/libvulkan_valkyrie.so $V/valkyrie_icd.*.json $D/out/valkyrie/"
sudo chown -R $(id -u):$(id -g) $D/out/valkyrie
file $D/out/valkyrie/libvulkan_valkyrie.so | cut -c1-110; cat $D/out/valkyrie/valkyrie_icd.*.json
sudo git -C $B/root/valkyrie rev-parse HEAD > $D/out/valkyrie/VALKYRIE_COMMIT
