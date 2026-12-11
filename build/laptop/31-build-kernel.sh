#!/bin/bash
# [laptop, inside the container] Native kernel build with the author's image-37c fragment set plus our
# initramfs and per-stage config (build/kconfig-$STAGE.config). Output: /work/out/Image.gz, /work/out/modules/
set -euo pipefail
W=${RP4_WORK:-/work}; P=${RP4_PROJECT:-/project}; STAGE=${STAGE:-m1}
K="$W/linux"; O="$W/kbuild"; I="$W/initramfs-$STAGE"
mkdir -p "$I" "$O" "$W/out"
# initramfs sources from the project, with the file list pointed at this machine's paths
for f in "$P/build/initramfs-$STAGE"/*; do sed 's/\r$//' "$f" > "$I/$(basename "$f")"; done
sed -i -e "s#/root/rp4/out/busybox#$W/out/busybox#" -e "s#/root/rp4/initramfs-$STAGE/#$I/#" "$I/files.list"
chmod 755 "$I/init"
[ -x "$W/out/busybox" ] || { echo "build busybox first (30-build-busybox.sh)"; exit 1; }
# kexec in the initramfs (the SD-kernel loader): binary + libs come from the container
[ -x /usr/bin/kexec ] && [ -x /usr/bin/fdtput ] || pacman -S --noconfirm --needed kexec-tools dtc || { echo "need kexec-tools and dtc"; exit 1; }

MK="make -C $K O=$O ARCH=arm64 LLVM=1 -j$(nproc)"
$MK -s rp4pro_defconfig >/dev/null
EXTRA=""; [ -f "$P/build/kconfig-$STAGE.config" ] && { sed 's/\r$//' "$P/build/kconfig-$STAGE.config" > "$W/kconfig-$STAGE.config"; EXTRA="$W/kconfig-$STAGE.config"; }
(cd "$K" && scripts/kconfig/merge_config.sh -m -O "$O" "$O/.config" \
  arch/arm64/configs/rp4pro_drm_gpu_audio.config arch/arm64/configs/rp4pro_wifi.config \
  arch/arm64/configs/rp4pro_misc.config arch/arm64/configs/rp4pro_usb.config \
  arch/arm64/configs/rp4pro_37c.config arch/arm64/configs/rp4pro_ufs_mod.config $EXTRA >/dev/null)
"$K/scripts/config" --file "$O/.config" \
  --set-str INITRAMFS_SOURCE "$I/files.list" \
  --set-str LOCALVERSION "-rp4-$STAGE" --disable LOCALVERSION_AUTO
$MK -s olddefconfig
grep -E "^CONFIG_(MT6893_EMBEDDED_DTB[A-Z0-9_]*|USB_G_MULTI|USB_CONFIGFS_ACM|USB_CONFIGFS_NCM|INITRAMFS_SOURCE|LOCALVERSION|SCSI_UFS_RP4PRO_RO_LOCK)=" "$O/.config"
BLOG=$W/build-$STAGE.log
if ! { time $MK Image.gz modules ; } > $BLOG 2>&1; then tail -40 $BLOG; echo "BUILD FAILED (log: $BLOG)"; exit 1; fi
echo "build OK: $(grep -c "warning:" $BLOG) warnings (log: $BLOG)"; tail -3 $BLOG
rm -rf "$W/out/modules"; $MK -s INSTALL_MOD_PATH="$W/out/modules" modules_install
cp "$O/arch/arm64/boot/Image.gz" "$W/out/Image.gz"
ls -la "$W/out/Image.gz"; ls "$W/out/modules/lib/modules/"
strings "$O/arch/arm64/boot/Image" | grep -m1 "Linux version" | cut -c1-120 || true
