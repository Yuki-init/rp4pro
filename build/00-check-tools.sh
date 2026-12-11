#!/bin/bash
# Reports which build tools are present in the WSL build distro.
for t in aarch64-linux-gnu-gcc clang ld.lld dtc mkbootimg unpack_bootimg avbtool lpunpack qemu-aarch64-static sgdisk mkfs.ext4 zstd; do
  printf '%-22s %s\n' "$t" "$(command -v "$t" || echo MISSING)"
done
ls /proc/sys/fs/binfmt_misc/ 2>/dev/null | grep -i aarch64 || echo "binfmt aarch64: not registered"
