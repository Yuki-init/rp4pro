#!/bin/bash
# [laptop, inside the container] Packs /work/out/Image.gz into an Android v2 boot image that mirrors the stock
# boot_a.img (same addresses, page size, os version, header cmdline and DTB section).
# Output: /work/out/boot-linux-$STAGE.img (+ .sha256), also copied to /project/build/out/
set -euo pipefail
W=${RP4_WORK:-/work}; P=${RP4_PROJECT:-/project}; STAGE=${STAGE:-m1}
STOCK="$P/device-backup/partitions-full/by-name/boot_a.img"
U="$W/stock-boot"; rm -rf "$U"; mkdir -p "$U"
ARGS=$(unpack_bootimg --boot_img "$STOCK" --out "$U" --format mkbootimg)
( cd "$(mktemp -d)" && echo -n | cpio -o -H newc 2>/dev/null | gzip -9 > "$W/out/empty-ramdisk.cpio.gz" )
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
C=$(mktemp -d); unpack_bootimg --boot_img "$OUT" --out "$C" | grep -E "kernel load|ramdisk load|tags load|page size|os version|header version|command line args:"
cmp -s "$U/dtb" "$C/dtb" && echo "DTB section identical to stock: yes" || { echo "DTB section DIFFERS from stock"; exit 1; }
(cd "$W/out" && sha256sum "boot-linux-$STAGE.img" | tee "boot-linux-$STAGE.img.sha256")
mkdir -p "$P/build/out" && cp "$OUT" "$OUT.sha256" "$P/build/out/"
