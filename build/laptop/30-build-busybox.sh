#!/bin/bash
# [laptop, inside the container] Native static aarch64 busybox for the initramfs -> /work/out/busybox
set -euo pipefail
W=${RP4_WORK:-/work}; V=1.37.0
mkdir -p "$W/src" "$W/out" && cd "$W/src"
[ -f busybox-$V.tar.bz2 ] || wget -q https://busybox.net/downloads/busybox-$V.tar.bz2
[ -f busybox-$V.tar.bz2.sha256 ] || wget -q https://busybox.net/downloads/busybox-$V.tar.bz2.sha256
sha256sum -c busybox-$V.tar.bz2.sha256
rm -rf busybox-$V && tar xjf busybox-$V.tar.bz2 && cd busybox-$V
make -s defconfig
sed -i -e 's/^# CONFIG_STATIC is not set/CONFIG_STATIC=y/' \
       -e 's/^CONFIG_TC=y/# CONFIG_TC is not set/' \
       -e 's/^CONFIG_FEATURE_TC_INGRESS=y/# CONFIG_FEATURE_TC_INGRESS is not set/' \
       -e 's/^CONFIG_SHA1_HWACCEL=y/# CONFIG_SHA1_HWACCEL is not set/' \
       -e 's/^CONFIG_SHA256_HWACCEL=y/# CONFIG_SHA256_HWACCEL is not set/' .config
make -s oldconfig </dev/null >/dev/null
make -s -j"$(nproc)" busybox > "$W/busybox-build.log" 2>&1 || { tail -20 "$W/busybox-build.log"; exit 1; }
install -D -m755 busybox "$W/out/busybox"
file "$W/out/busybox" | cut -c1-110
