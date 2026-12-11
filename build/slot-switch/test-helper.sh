#!/bin/bash
SRC="/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/slot-switch"; MISC="$SRC/../../device-backup/partitions-full/by-name/misc.img"
for SH in sh "/root/rp4/out/busybox sh"; do
T=$(mktemp -d); cp "$MISC" $T/misc.img
sed -e "s#/dev/block/by-name/misc#$T/misc.img#" -e "s#/data/local/tmp#$T#g" -e "s#svc power reboot#echo WOULD-REBOOT#" -e "s#getprop ro.boot.slot_suffix#echo _a#" "$SRC/rp4-slot.sh" > $T/h.sh
echo "== $SH"; for a in status linux-once linux-once android status; do :; done; printf "$(od -An -to1 -v slot-after-fallback.bin 2>/dev/null)" >/dev/null; for a in status linux-once linux-once android status; do $SH $T/h.sh $a; done
cmp "$MISC" $T/misc.img && echo "round trip identical"
printf 'garbage-garbage-garbage-garbage!' | dd of=$T/misc.img bs=32 seek=64 count=1 conv=notrunc 2>/dev/null; $SH $T/h.sh linux-once; echo "guard exit=$?"
cat $T/slot-switch.log; rm -rf $T; done
# fallback state -> linux-once must be accepted
T=$(mktemp -d); cp "$MISC" $T/misc.img; dd if="$SRC/slot-after-fallback.bin" of=$T/misc.img bs=32 seek=64 count=1 conv=notrunc 2>/dev/null
sed -e "s#/dev/block/by-name/misc#$T/misc.img#" -e "s#/data/local/tmp#$T#g" -e "s#svc power reboot#echo WOULD-REBOOT#" -e "s#getprop ro.boot.slot_suffix#echo _a#" "$SRC/rp4-slot.sh" > $T/h.sh
echo "== fallback state"; sh $T/h.sh linux-once; grep -E "before|OK|ABORT" $T/slot-switch.log; rm -rf $T
