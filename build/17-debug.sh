#!/bin/bash
for m in $(mount | awk '/rootfs-m1.ext4|\/tmp\/tmp\./{print $3}'); do echo "unmounting $m"; umount $m; done
losetup -a | grep rootfs-m1 || echo "no loop left"
O=/root/rp4/kbuild
echo "== init inside built initramfs:"; cpio -i --to-stdout init < $O/usr/initramfs_data.cpio 2>/dev/null | grep -c findfs
ls -la --time-style=+%T $O/usr/initramfs_data.cpio /root/rp4/initramfs-m1/init $O/arch/arm64/boot/Image.gz
grep -c findfs /root/rp4/initramfs-m1/init
