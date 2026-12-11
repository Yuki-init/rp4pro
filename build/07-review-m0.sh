#!/bin/bash
# Read-only review of the M0 build.
O=/root/rp4/kbuild
grep -E "^CONFIG_(MT6893_EMBEDDED_DTB[A-Z0-9_]*|INITRAMFS_SOURCE|CMDLINE_FORCE|USB_G_MULTI|DRM_PANFROST|SCSI_UFS_RP4PRO_RO_LOCK|SCSI_UFS_MEDIATEK|MMC_MTK|EXFAT_FS)=" $O/.config
echo "cmdline: $(grep '^CONFIG_CMDLINE=' $O/.config | cut -c1-140)..."
echo "== embedded initramfs contents"; zcat -f $O/usr/initramfs_data.cpio 2>/dev/null | cpio -it 2>/dev/null | tr '\n' ' '; echo
echo "== modules: $(find /root/rp4/out/modules -name '*.ko' | wc -l) .ko files"
echo "== embedded board DTB"
grep -E "^CONFIG_MT6893_EMBEDDED_DTB[A-Z0-9_]*=" $O/.config
ls -la $O/arch/arm64/kernel/*.dtb
D=$O/arch/arm64/kernel/rp4pro-drm-gpu-audio-board.dtb
strings $D | grep -m6 -E "^Retroid|rp4pro-gamepad|arm,mali|retroid,rp4pro-sound|simple-framebuffer"
