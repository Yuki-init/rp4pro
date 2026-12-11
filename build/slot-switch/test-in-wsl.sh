#!/bin/bash
# Dry-runs the Android slot scripts against a COPY of misc.img (no device involved).
set -u
SRC="/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/slot-switch"
T=$(mktemp -d); cp "$SRC"/*.bin "$T/"; cp "$SRC/../../device-backup/partitions-full/by-name/misc.img" "$T/misc.img"
run() { sed -e "s#/data/local/tmp#$T#g" -e "s#/dev/block/by-name/misc#$T/misc.img#g" -e "s#svc power reboot#echo WOULD-REBOOT#" "$SRC/$1" | grep -v '^#' | while IFS= read -r l; do ${SH:-sh} -c "$l"; done; tail -3 "$T/slot-switch.log"; }
rec() { dd if="$T/misc.img" bs=32 skip=64 count=1 2>/dev/null | od -An -tx1 | tr -d ' \n'; echo; }
echo "start:  $(rec)"
run 10-reboot-to-linux-once.sh; echo "once:   $(rec)"
run 12-android-default-no-reboot.sh; echo "android:$(rec)"
cmp <(head -c 2048 "$SRC/../../device-backup/partitions-full/by-name/misc.img") <(head -c 2048 "$T/misc.img") && echo "bytes before 0x800 untouched"
cmp <(tail -c +2081 "$SRC/../../device-backup/partitions-full/by-name/misc.img") <(tail -c +2081 "$T/misc.img") && echo "bytes after record untouched"
cmp "$SRC/../../device-backup/partitions-full/by-name/misc.img" "$T/misc.img" && echo "round trip: misc identical to stock"
printf 'garbage-garbage-garbage-garbage!' | dd of="$T/misc.img" bs=32 seek=64 count=1 conv=notrunc 2>/dev/null
run 10-reboot-to-linux-once.sh; echo "guard:  $(rec | cut -c1-20)... (should still be garbage)"
rm -rf "$T"
