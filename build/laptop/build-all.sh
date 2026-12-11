#!/bin/bash
# [laptop, on the host] Builds a whole stage inside the container: busybox, kernel, boot image, rootfs, rootfs image.
# Usage: ~/Projects/RP4Linux/rp4pro/build/laptop/build-all.sh [stage]      (default m1)
set -euo pipefail
STAGE=${1:-m1}
NS="$HOME/Projects/RP4Linux/rp4build/bin/ns.sh --setenv=STAGE=$STAGE"
L=/project/build/laptop
for s in 30-build-busybox 31-build-kernel 32-make-bootimg 33-make-rootfs 34-make-rootfs-image; do
  echo "===== $s ($STAGE)"
  $NS bash $L/$s.sh 2>&1 | grep -v "future version of systemd-nspawn"
  [ "${PIPESTATUS[0]}" -eq 0 ] || { echo "FAILED at $s"; exit 1; }
done
echo "===== done: ~/Projects/RP4Linux/rp4build/out/boot-linux-$STAGE.img, ~/Projects/RP4Linux/rp4build/out/rootfs-$STAGE.ext4"
