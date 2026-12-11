#!/bin/bash
# Packs out/Image.gz into an Android v2 boot image that mirrors the stock boot_a.img
# (same addresses, page size, os version, stock DTB section and header cmdline).
set -euo pipefail
W=${RP4_WORK:-/root/rp4}
STAGE=${STAGE:-m0}
STOCK="/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/device-backup/partitions-full/by-name/boot_a.img"
U="$W/stock-boot"; rm -rf "$U"; mkdir -p "$U"
unpack_bootimg --boot_img "$STOCK" --out "$U" > "$U/info.txt"
ARGS=$(unpack_bootimg --boot_img "$STOCK" --out "$U" --format mkbootimg)
echo "stock mkbootimg args: $ARGS" | sed 's/--cmdline [^-]*//' | cut -c1-400

# An empty (TRAILER-only) external ramdisk: the real initramfs is built into the kernel.
( cd "$(mktemp -d)" && echo -n | cpio -o -H newc 2>/dev/null | gzip -9 > "$W/out/empty-ramdisk.cpio.gz" )

# Reuse every stock argument except kernel and ramdisk.
eval "set -- $ARGS"
NEW=()
while [ $# -gt 0 ]; do
  case "$1" in
    --kernel)  NEW+=(--kernel "$W/out/Image.gz"); shift 2;;
    --ramdisk) NEW+=(--ramdisk "$W/out/empty-ramdisk.cpio.gz"); shift 2;;
    *) NEW+=("$1"); shift;;
  esac
done
OUT="$W/out/boot-linux-$STAGE.img"
mkbootimg "${NEW[@]}" --output "$OUT"
SZ=$(stat -c %s "$OUT"); MAX=$((64*1024*1024))
echo "built $OUT ($SZ bytes, partition is $MAX)"; [ "$SZ" -le "$MAX" ]
echo "== new image header"; unpack_bootimg --boot_img "$OUT" --out "$(mktemp -d)" | grep -vE "^$" | head -20
cmp -s "$U/dtb" <(unpack_bootimg --boot_img "$OUT" --out /tmp/rp4chk >/dev/null; cat /tmp/rp4chk/dtb) && echo "DTB section identical to stock: yes"
sha256sum "$OUT" | tee "$OUT.sha256"
mkdir -p "/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/out"
cp "$OUT" "$OUT.sha256" "/mnt/c/Users/<user>/Desktop/dimensity 1100 Linux/build/out/"
