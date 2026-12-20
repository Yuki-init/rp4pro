#!/bin/bash
# Runs ON the build laptop: builds rp4pro/build/pkg/fex-emu-rp4 in the aarch64 container, with the x86 sysroot
# from 40-make-fex-rootfs.sh bind-mounted read-only at /x86root. Output: out/pkg/fex-emu-rp4-*.pkg.tar.*
set -euo pipefail
R=~/Projects/RP4Linux/rp4build/fex/x86-rootfs
[ -f "$R/usr/include/stdio.h" ] || { echo "run 40-make-fex-rootfs.sh first"; exit 1; }
NS_EXTRA="--bind-ro=$R:/x86root" exec bash "$(dirname "$0")/build-pkg.sh" fex-emu-rp4
