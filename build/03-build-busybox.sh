#!/bin/bash
# Builds a static aarch64 busybox for the M0/M1 initramfs.
set -euo pipefail
W=${RP4_WORK:-/root/rp4}
V=1.37.0
mkdir -p "$W/src" && cd "$W/src"
[ -f busybox-$V.tar.bz2 ] || wget -q https://busybox.net/downloads/busybox-$V.tar.bz2
[ -f busybox-$V.tar.bz2.sha256 ] || wget -q https://busybox.net/downloads/busybox-$V.tar.bz2.sha256
sha256sum -c busybox-$V.tar.bz2.sha256
rm -rf busybox-$V && tar xjf busybox-$V.tar.bz2 && cd busybox-$V
make -s ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- defconfig
sed -i -e 's/^# CONFIG_STATIC is not set/CONFIG_STATIC=y/' \
       -e 's/^CONFIG_TC=y/# CONFIG_TC is not set/' \
       -e 's/^CONFIG_FEATURE_TC_INGRESS=y/# CONFIG_FEATURE_TC_INGRESS is not set/' \
       -e 's/^CONFIG_SHA1_HWACCEL=y/# CONFIG_SHA1_HWACCEL is not set/' \
       -e 's/^CONFIG_SHA256_HWACCEL=y/# CONFIG_SHA256_HWACCEL is not set/' .config
make -s ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- oldconfig </dev/null >/dev/null
make -s ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- -j"$(nproc)" busybox 2>&1 | grep -vE "warning|note:|^\s*\||^\s*[0-9]+ \|" | tail -5 || true
install -D -m755 busybox "$W/out/busybox"
file "$W/out/busybox"
