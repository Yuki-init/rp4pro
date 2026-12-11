#!/bin/bash
# [laptop, inside the container] Packs /work/rootfs-$STAGE into a minimal ext4 image (label rp4root).
# Output: /work/out/rootfs-$STAGE.ext4 (+ .sha256). Grows to fill the partition on first boot (x-systemd.growfs).
set -euo pipefail
W=${RP4_WORK:-/work}; STAGE=${STAGE:-m1}; R=$W/rootfs-$STAGE; IMG=$W/out/rootfs-$STAGE.ext4
rm -f $IMG; truncate -s 8G $IMG
mkfs.ext4 -q -F -L rp4root -d $R $IMG
e2fsck -fy $IMG >/dev/null || [ $? -le 1 ]
resize2fs -M $IMG 2>&1 | tail -1
BS=$(dumpe2fs -h $IMG 2>/dev/null | awk -F: '/^Block size/{gsub(/ /,"",$2);print $2}')
BC=$(dumpe2fs -h $IMG 2>/dev/null | awk -F: '/^Block count/{gsub(/ /,"",$2);print $2}')
truncate -s $((BS*BC)) $IMG
e2fsck -fn $IMG 2>&1 | tail -1
echo "image: $(stat -c %s $IMG) bytes, label $(e2label $IMG)"
(cd $W/out && sha256sum rootfs-$STAGE.ext4 | tee rootfs-$STAGE.ext4.sha256)
