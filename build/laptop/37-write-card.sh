#!/bin/bash
# [laptop, host, root] ERASES a card and writes a bootable RP4 card: GPT, p1 FAT32 RP4BOOT (512 MiB, Android-visible),
# p2 rp4root (rest; the root grows to fill it at first boot). Reads the image back to verify it.
# IMAGE=<file>: the root image to write (default rp4build/out/card-root.ext4), e.g. TekNix's
#   out/rp4pro/teknix-rp4pro-root.btrfs (read-only system snapshots, needs kernel m7 in boot_b).
# Usage: sudo 37-write-card.sh /dev/mmcblk0
set -euo pipefail
D=$(readlink -f "${1:?usage: sudo $0 <whole-disk device>}"); N=$(basename "$D")
T=$(cd "$(dirname "$(readlink -f "$0")")/../../.." && pwd); I=$(readlink -f "${IMAGE:-$T/rp4build/out/card-root.ext4}"); SL=$T/rp4pro/build/slot-switch
die() { echo "REFUSED: $*"; exit 1; }
[ "$(id -u)" = 0 ] || die "run with sudo"
[ -b "$D" ] && [ "$(lsblk -dno TYPE "$D")" = disk ] || die "$D is not a whole disk"
case "$N" in mmcblk*) P=${D}p;; sd*) P=$D;; *) die "$N is not an SD card (mmcblk*, or sd* in a USB reader)";; esac
case "$N" in sd*) [ "$(lsblk -dno TRAN "$D")" = usb ] || die "$D is not on USB";; esac
SZ=$(blockdev --getsize64 "$D"); IS=$(stat -c %s "$I")
[ "$SZ" -gt $((IS + 1024*1024*1024)) ] || die "card too small"
[ "$SZ" -lt $((2100*1000*1000*1000)) ] || die "larger than any SD card"
for m in $(lsblk -nro MOUNTPOINTS "$D"); do case "$m" in /run/media/*|/mnt/*|/media/*) ;; *) die "$D is in use at $m";; esac; done
lsblk -no LABEL "$D" | grep -qx rp4root && [ "${OVERWRITE_RP4:-0}" != 1 ] && die "this card already holds an RP4 system (OVERWRITE_RP4=1 to replace it)"
echo "Checking the image"; (cd "$(dirname "$I")" && sha256sum -c "$(basename "$I").sha256")
lsblk -o NAME,SIZE,FSTYPE,LABEL,MOUNTPOINTS,MODEL "$D"
read -rp "Everything on $D will be ERASED. Type $N to continue: " a; [ "$a" = "$N" ] || die "not confirmed"
for p in $(lsblk -nro NAME "$D" | tail -n +2); do umount "/dev/$p" 2>/dev/null || true; done
wipefs -qa "$D"
sfdisk -q --wipe always --wipe-partitions always "$D" <<'P'
label: gpt
size=512MiB, type=EBD0A0A2-B9E5-4433-87C0-68B6B72699C7, name=RP4BOOT
type=0FC63DAF-8483-4772-8E79-3D69D8477DE4, name=rp4root
P
udevadm settle; [ -b "${P}2" ] || die "partitions did not appear"
for p in "${P}1" "${P}2"; do umount "$p" 2>/dev/null || true; done
# hold udev off this disk until verified, so the desktop cannot auto-mount (and change) the new filesystems
exec 9<"$D"; flock -x 9
mkfs.vfat -F 32 -n RP4BOOT "${P}1" >/dev/null
dd if="$I" of="${P}2" bs=4M oflag=direct conv=fsync status=progress
echo "Verifying"; blockdev --flushbufs "$D"
[ "$(head -c "$IS" "${P}2" | sha256sum | cut -d' ' -f1)" = "$(cut -d' ' -f1 "$I.sha256")" ] || { echo "VERIFY FAILED"; exit 1; }
M=$(mktemp -d); mount "${P}1" "$M"; mkdir -p "$M/scripts" "$M/rp4-logs"
cp "$SL"/10-*.sh "$SL"/12-*.sh "$SL"/13-*.sh "$M/scripts/"; umount "$M"; rmdir "$M"; sync
echo "VERIFY OK"; lsblk -o NAME,SIZE,FSTYPE,LABEL,PARTLABEL "$D"
