#!/bin/bash
# Packs $W/rootfs-m1 into a minimal ext4 image (label rp4root) for raw-writing into the card's partition 2.
set -euo pipefail
W=${RP4_WORK:-/root/rp4}; R=$W/rootfs-m1; IMG=$W/out/rootfs-m1.ext4
rm -f $IMG; truncate -s 8G $IMG
mkfs.ext4 -q -F -L rp4root -d $R $IMG
e2fsck -fy $IMG >/dev/null || [ $? -le 1 ]
resize2fs -M $IMG 2>&1 | tail -1
BS=$(dumpe2fs -h $IMG 2>/dev/null | awk -F: '/^Block size/{gsub(/ /,"",$2);print $2}')
BC=$(dumpe2fs -h $IMG 2>/dev/null | awk -F: '/^Block count/{gsub(/ /,"",$2);print $2}')
truncate -s $((BS*BC)) $IMG
e2fsck -fn $IMG | tail -1
echo "image: $(stat -c %s $IMG) bytes, label $(e2label $IMG)"
T=$(mktemp -d); mount -o ro,loop $IMG $T
test -x $T/usr/lib/systemd/systemd && echo "systemd present"; grep rp4root $T/etc/fstab; getcap $T/usr/bin/ping 2>/dev/null || true
O="/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/out"
cp $IMG "$O/"; (cd "$O" && sha256sum rootfs-m1.ext4 | tee rootfs-m1.ext4.sha256)
