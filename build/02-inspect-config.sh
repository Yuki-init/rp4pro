#!/bin/bash
# Read-only: shows how the rp4pro tree selects its embedded DTB, initramfs and USB gadget.
cd /root/rp4/linux
echo "== embedded DTB Kconfig"; grep -rn -A3 "config MT6893_EMBEDDED_DTB" arch/arm64/Kconfig* arch/arm64/kernel/Kconfig* 2>/dev/null | grep -E "config |bool|depends|help" | head -40
echo "== files in arch/arm64/kernel for rp4pro"; ls arch/arm64/kernel | grep -iE "rp4|chopin|dtb"
echo "== INITRAMFS / EMBEDDED / gadget lines in fragments used by image 37c"
for f in rp4pro_defconfig rp4pro_drm_gpu_audio.config rp4pro_wifi.config rp4pro_misc.config rp4pro_usb.config rp4pro_37c.config rp4pro_ufs_mod.config; do
  echo "-- $f"; grep -nE "INITRAMFS|EMBEDDED_DTB|USB_GADGET|USB_CONFIGFS|USB_G_|ACM|USB_MTU3|USB_XHCI_MTK|TYPEC|MMC_MTK|EXT4_FS=|DRM_SIMPLEDRM|FB_SIMPLE|FRAMEBUFFER_CONSOLE|LOCALVERSION" arch/arm64/configs/$f | head -20
done
echo "== embedded-dtb makefile hooks"; grep -rn "rp4pro" arch/arm64/kernel/Makefile | head
