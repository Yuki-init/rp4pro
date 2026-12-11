#!/bin/bash
# Configures and builds the rp4pro kernel with the author's image-37c fragment set,
# but with our own initramfs. Output: $W/out/Image.gz, $W/out/modules/
set -euo pipefail
W=${RP4_WORK:-/root/rp4}
HERE="$(cd "$(dirname "$0")" && pwd)"
STAGE=${STAGE:-m0}
K="$W/linux"; O="$W/kbuild"
mkdir -p "$W/initramfs-$STAGE" "$O" "$W/out"
# initramfs sources from the project folder (strip any CRLF)
for f in "$HERE/initramfs-$STAGE"/*; do sed 's/\r$//' "$f" > "$W/initramfs-$STAGE/$(basename "$f")"; done
chmod 755 "$W/initramfs-$STAGE/init"

MK="make -C $K O=$O ARCH=arm64 LLVM=1 -j$(nproc)"
cd "$K"
$MK -s rp4pro_defconfig >/dev/null
scripts/kconfig/merge_config.sh -m -O "$O" "$O/.config" \
  arch/arm64/configs/rp4pro_drm_gpu_audio.config arch/arm64/configs/rp4pro_wifi.config \
  arch/arm64/configs/rp4pro_misc.config arch/arm64/configs/rp4pro_usb.config \
  arch/arm64/configs/rp4pro_37c.config arch/arm64/configs/rp4pro_ufs_mod.config \
  $( [ -f "$HERE/kconfig-$STAGE.config" ] && sed 's/\r$//' "$HERE/kconfig-$STAGE.config" > "$W/kconfig-$STAGE.config" && echo "$W/kconfig-$STAGE.config" ) >/dev/null
scripts/config --file "$O/.config" \
  --set-str INITRAMFS_SOURCE "$W/initramfs-$STAGE/files.list" \
  --set-str LOCALVERSION "-rp4-$STAGE" --disable LOCALVERSION_AUTO
$MK -s olddefconfig
echo "== key options"; grep -E "^CONFIG_(MT6893_EMBEDDED_DTB[A-Z0-9_]*|USB_G_MULTI|USB_CONFIGFS_ACM|USB_CONFIGFS_NCM|INITRAMFS_SOURCE|LOCALVERSION|CMDLINE_FORCE|USB_G_MULTI|DRM_PANFROST|SCSI_UFS_RP4PRO_RO_LOCK|MMC_MTK|EXFAT_FS|VFAT_FS)=" "$O/.config"
BLOG=$W/build-$STAGE.log
if ! { time $MK Image.gz modules ; } > $BLOG 2>&1; then tail -40 $BLOG; echo "BUILD FAILED (log: $BLOG)"; exit 1; fi
echo "build OK: $(grep -c "warning:" $BLOG) warnings, $(grep -c " error" $BLOG) error lines (log: $BLOG)"; tail -3 $BLOG
rm -rf "$W/out/modules"; $MK -s INSTALL_MOD_PATH="$W/out/modules" modules_install
cp "$O/arch/arm64/boot/Image.gz" "$W/out/Image.gz"
ls -la "$W/out/Image.gz"; ls "$W/out/modules/lib/modules/"
strings "$O/arch/arm64/boot/Image" 2>/dev/null | grep -m1 "Linux version" || true
