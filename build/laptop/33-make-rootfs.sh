#!/bin/bash
# [laptop, inside the container] Builds the root filesystem in /work/rootfs-$STAGE from the verified Arch Linux
# ARM tarball: our kernel modules, no distro kernel, USB serial + USB network login, UFS kept unloaded,
# the project ssh key for alarm and root. Native aarch64 chroot (no emulation).
set -euo pipefail
W=${RP4_WORK:-/work}; P=${RP4_PROJECT:-/project}; STAGE=${STAGE:-m1}; R=$W/rootfs-$STAGE
TARBALL=$W/dl/ArchLinuxARM-aarch64-latest.tar.gz
VERIFIED=42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319   # md5 + GPG verified
[ "$(sha256sum $TARBALL | cut -d' ' -f1)" = "$VERIFIED" ] || { echo "tarball is not the verified one"; exit 1; }
KVER=$(ls $W/out/modules/lib/modules/ | grep "rp4-$STAGE"); [ -n "$KVER" ]

mnt() { mount -t proc proc $R/proc; mount -t sysfs sys $R/sys; mount --bind /dev $R/dev; mount --bind /dev/pts $R/dev/pts; mount -t tmpfs tmpfs $R/tmp; }
umnt() { for m in tmp dev/pts dev sys proc; do umount -l $R/$m 2>/dev/null || true; done; }
umnt; rm -rf $R; mkdir -p $R
bsdtar -xpf $TARBALL -C $R
echo "extracted: $(du -sh $R | cut -f1)"
trap umnt EXIT; mnt

# --- remove the distro kernel (we boot our own); keep linux-firmware
chroot $R pacman -Q linux-aarch64 >/dev/null 2>&1 && chroot $R pacman -Rns --noconfirm linux-aarch64 | tail -2 || true
rm -rf $R/usr/lib/modules/*
cp -a $W/out/modules/lib/modules/$KVER $R/usr/lib/modules/
chroot $R depmod -a $KVER
echo "modules: $KVER ($(find $R/usr/lib/modules/$KVER -name '*.ko*' | wc -l) files)"

# --- identity, time
echo rp4pro > $R/etc/hostname
ln -sf /usr/share/zoneinfo/Europe/London $R/etc/localtime

# --- mounts by filesystem label (GPT names may be unset)
cat > $R/etc/fstab <<'F'
# <device>              <dir>          <type> <options>                         <dump> <fsck>
LABEL=rp4root           /              ext4   rw,noatime,x-systemd.growfs       0 1
LABEL=RP4BOOT           /mnt/rp4boot   vfat   rw,noatime,nofail,x-systemd.device-timeout=5s,umask=0022 0 2
F
mkdir -p $R/mnt/rp4boot

# --- never load the UFS stack (internal storage holds Android); also blocked on the kernel command line
cat > $R/etc/modprobe.d/rp4pro-no-ufs.conf <<'F'
# Internal UFS holds Android. Keep it untouched from Linux.
blacklist ufs_mediatek
blacklist phy_mtk_ufs
blacklist ufshcd_pltfrm
blacklist ufshcd_core
install ufs_mediatek /bin/false
install ufshcd_core /bin/false
F

# --- USB network (NCM gadget, usb0): the Retroid is 10.55.0.1, the host gets an address by DHCP
cat > $R/etc/systemd/network/20-usb0.network <<'F'
[Match]
Name=usb0

[Network]
Address=10.55.0.1/24
DHCPServer=yes
ConfigureWithoutCarrier=yes

[DHCPServer]
PoolOffset=10
PoolSize=10
EmitRouter=no
EmitDNS=no
F

# --- logins: screen (tty1, default), ssh over USB network / Wi-Fi.
# No serial-getty@ttyGS0: with a USB-C dock/monitor the port is host, the gadget has no host, agetty blocks
# writing its prompt to ttyGS0 while holding the /dev/console flock, and PID 1 (which needs that lock to
# start/stop tty sessions) hangs until the cable is pulled (notes/m3-usbc-dp.md).
chroot $R systemctl enable systemd-networkd.service sshd.service 2>&1 | tail -1
chroot $R systemctl mask serial-getty@ttyS0.service 2>&1 | tail -1

# --- ssh keys for alarm and root: every build/ssh/*.pub (laptop key + old Windows-PC project key)
if ls "$P"/build/ssh/*.pub >/dev/null 2>&1; then
  for h in home/alarm root; do mkdir -p $R/$h/.ssh; cat "$P"/build/ssh/*.pub | sed 's/\r$//' > $R/$h/.ssh/authorized_keys; chmod 700 $R/$h/.ssh; chmod 600 $R/$h/.ssh/authorized_keys; done
  chroot $R chown -R alarm:alarm /home/alarm/.ssh
fi

cat > $R/root/README-rp4pro.txt <<'F'
RP4 Pro Linux.
- Logins: USB serial, ssh alarm@10.55.0.1 over the USB cable, or the screen with a USB keyboard.
- Default Arch Linux ARM accounts: change both passwords now (passwd alarm; passwd).
- Before using pacman: pacman-key --init && pacman-key --populate archlinuxarm
- Internal storage (UFS, Android) is deliberately not loaded.
- Back to Android: power off, then power on (the boot-once slot record falls back to slot a).
F
umnt; trap - EXIT
echo "rootfs size: $(du -sh $R | cut -f1)"
ls $R/etc/systemd/system/getty.target.wants/ $R/etc/systemd/system/multi-user.target.wants/ | tr '\n' ' '; echo
