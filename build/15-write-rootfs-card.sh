#!/bin/bash
# Run after attach-card-to-wsl.ps1. Names the spare card's GPT partitions (RP4BOOT, rp4root),
# formats partition 2 as ext4 and copies $W/rootfs-m1 onto it. Partition 1 (FAT32) keeps its files.
set -euo pipefail
W=${RP4_WORK:-/root/rp4}; R=$W/rootfs-m1
EXPECT=63864569856
DEV=""
for b in /sys/block/sd*; do
  d=/dev/$(basename $b)
  [ "$(blockdev --getsize64 $d 2>/dev/null)" = "$EXPECT" ] || continue
  [ "$(blkid -s LABEL -o value ${d}1 2>/dev/null)" = "RP4BOOT" ] || continue
  [ "$(lsblk -dno PTTYPE $d)" = "gpt" ] || continue
  DEV=$d
done
[ -n "$DEV" ] || { echo "spare card not found in WSL (attach it first)"; exit 1; }
echo "spare card is $DEV"; lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL,PARTTYPE $DEV
[ "$(lsblk -no PARTTYPE ${DEV}2)" = "0fc63daf-8483-4772-8e79-3d69d8477de4" ] || { echo "partition 2 is not the Linux partition"; exit 1; }
mountpoint -q /mnt/rp4root && umount /mnt/rp4root
sgdisk -c 1:RP4BOOT -c 2:rp4root $DEV >/dev/null
partprobe $DEV 2>/dev/null || true; udevadm settle 2>/dev/null || sleep 2
mkfs.ext4 -q -F -L rp4root ${DEV}2
mkdir -p /mnt/rp4root && mount ${DEV}2 /mnt/rp4root
echo "copying rootfs ($(du -sh $R | cut -f1)) ..."
time (cd $R && bsdtar -cf - --xattrs --acls . | bsdtar -xpf - --xattrs --acls -C /mnt/rp4root) 2>&1 | grep -v "locale" || true
sync
echo "on card: $(du -sh /mnt/rp4root | cut -f1)"; ls /mnt/rp4root
test -x /mnt/rp4root/usr/lib/systemd/systemd && echo "systemd present"
umount /mnt/rp4root
e2fsck -fn ${DEV}2 | tail -2
lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL $DEV
