#!/bin/bash
# [laptop, aarch64 host, no root, no network] Builds the whole RP4 SD-card root: the verified Arch Linux ARM tarball
# + the exact packages of build/card/packages.lock + kernel modules, Valkyrie, firmware + the rootfs-* overlays.
# Runs in a user namespace (needs /etc/subuid). Inputs: rp4build/{dl,out,card}; see 35-capture-card.sh.
# Output: rp4build/out/card-root.ext4 (+ .sha256), written to a card by 37-write-card.sh.
# PERSONAL=0 leaves out the captured home (ROMs, BIOS, settings, theme): a clean image.  KEEP_TREE=1 keeps rp4build/rootfs-card for inspection.
set -euo pipefail
T=$HOME/Projects/RP4Linux; W=$T/rp4build; B=$T/rp4pro/build; R=$W/rootfs-card
if [ "${1:-}" != --inner ]; then
  [ "$(uname -m)" = aarch64 ] || { echo "needs an aarch64 host"; exit 1; }
  exec unshare --map-auto --map-root-user --mount --pid --net --uts --ipc --fork --kill-child "$0" --inner
fi
KVER=7.3.4-rp4-m3; LOCK=$B/card/packages.lock
TARBALL=$W/dl/ArchLinuxARM-aarch64-latest.tar.gz
echo "42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319  $TARBALL" | sha256sum -c --quiet
(cd "$W/card/pkgs" && awk '$4!="base"{print $5"  "$4}' "$LOCK" | sha256sum -c --quiet) && echo "package files match packages.lock"
rm -rf "$R"; mkdir -p "$R"; chmod 755 "$R"
bsdtar -xpf "$TARBALL" -C "$R"

# --- chroot: own /proc, /sys, /dev; nothing of the host's /run
mount --bind "$R" "$R"; mount -t proc proc "$R/proc"; mount -t sysfs sysfs "$R/sys"; mount -t tmpfs -o mode=755 tmpfs "$R/dev"; mount -t tmpfs -o mode=755 tmpfs "$R/run"; mount -t tmpfs tmpfs "$R/tmp"
for n in null zero full random urandom tty; do touch "$R/dev/$n"; mount --bind /dev/$n "$R/dev/$n"; done
mkdir "$R/dev/pts" "$R/dev/shm"; mount -t devpts devpts "$R/dev/pts" -o newinstance,ptmxmode=0666; ln -s pts/ptmx "$R/dev/ptmx"
ln -s /proc/self/fd "$R/dev/fd"
mkdir "$R/run/pkgs"; mount --bind "$W/card/pkgs" "$R/run/pkgs"
in_root() { env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/bin HOME=/root LANG=C.UTF-8 SYSTEMD_OFFLINE=1 chroot "$R" "$@"; }
# overlays belong to root, whoever owns them in the project
put() { tar -C "$1" --owner="${3:-0}" --group="${3:-0}" --numeric-owner "${@:4}" -cf - . | tar -C "$2" --numeric-owner --no-overwrite-dir -xpf -; }

# --- packages
in_root pacman-key --init >/dev/null 2>&1; in_root pacman-key --populate archlinuxarm >/dev/null 2>&1
# omarchy-keyring is signed with a key it carries: trust its keyring files first, then install it normally
K=$(awk '$1=="omarchy-keyring"{print $4}' "$LOCK")
tar -C "$R" -xf "$W/card/pkgs/$K" usr/share/pacman/keyrings; in_root pacman-key --populate omarchy >/dev/null 2>&1
rm -f "$R"/usr/share/pacman/keyrings/omarchy{.gpg,-revoked,-trusted}
# in the tarball but not on the card (our kernel comes from boot_b, so no distro kernel or initramfs)
in_root pacman -Qq | sort > "$R/tmp/have"; cut -d' ' -f1 "$LOCK" | sort > "$R/tmp/want"
in_root pacman -Rdd --noconfirm $(comm -23 "$R/tmp/have" "$R/tmp/want") 2>&1 | tail -3
# overwrite: libretro-core-info and libretro-pcsx-rearmed both ship an .info file
in_root bash -c 'cd /run/pkgs && pacman -U --noconfirm --needed --overwrite "/usr/share/libretro/info/*" $(cat)' \
  < <(awk '$4!="base"{print $4}' "$LOCK") > "$W/card-pacman.log" 2>&1 || { grep -iE 'error|conflict' "$W/card-pacman.log" | head -20; exit 1; }
in_root pacman -D --asexplicit $(awk '$3=="explicit"{print $1}' "$LOCK") >/dev/null
in_root pacman -D --asdeps $(awk '$3=="dep"{print $1}' "$LOCK") >/dev/null
diff <(in_root pacman -Q) <(cut -d' ' -f1,2 "$LOCK") >/dev/null || diff <(in_root pacman -Q | sort) <(cut -d' ' -f1,2 "$LOCK" | sort)
echo "packages: $(in_root pacman -Qq | wc -l), identical to packages.lock"
grep -q '^\[omarchy\]' "$R/etc/pacman.conf" || sed -i '0,/^\[core\]/s//# Omarchy first (as on Omarchy aarch64): a package it also publishes comes from Omarchy.\n[omarchy]\nServer = https:\/\/pkgs.omarchy.org\/edge\/$arch\n\n[core]/' "$R/etc/pacman.conf"

# --- kernel modules, GPU drivers, firmware, tools
rm -rf "$R"/usr/lib/modules/*; tar -C "$W/out/modules/lib/modules" --owner=0 --group=0 --exclude="$KVER/build" -cf - $KVER | tar -C "$R/usr/lib/modules" -xf -
in_root depmod $KVER
install -m755 "$W/out/valkyrie/libvulkan_valkyrie.so" "$R/usr/lib/"
install -Dm644 "$W/out/valkyrie/valkyrie_icd.aarch64.json" "$R/usr/share/vulkan/icd.d/valkyrie_icd.aarch64.json"
install -m644 "$W/out/valkyrie/VALKYRIE_COMMIT" "$R/usr/share/vulkan/valkyrie.commit"
tar --zstd --no-same-owner -xf "$W/out/valkyrie-gl.tar.zst" -C "$R"
put "$W/out/wifi-fw" "$R/usr/lib/firmware"; chmod 600 "$R"/usr/lib/firmware/mediatek/mt6893/{WIFI,BT_Addr}
install -m644 "$W/out/audio-fw/aw87xxx_acf.bin" "$R/usr/lib/firmware/aw87390_acf.bin"
[ -f "$W/card/local.tar" ] && tar -C "$R" --numeric-owner -xpf "$W/card/local.tar"
install -m755 "$B/tools/as-alarm" "$R/root/as-alarm"

# --- system configuration
echo rp4pro > "$R/etc/hostname"; ln -sf /usr/share/zoneinfo/Europe/London "$R/etc/localtime"
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' "$R/etc/locale.gen"; in_root locale-gen >/dev/null; echo LANG=en_US.UTF-8 > "$R/etc/locale.conf"
mkdir -p "$R/mnt/rp4boot"
cat > "$R/etc/fstab" <<'F'
# <device>              <dir>          <type> <options>                         <dump> <fsck>
LABEL=rp4root           /              ext4   rw,noatime,x-systemd.growfs       0 1
LABEL=RP4BOOT           /mnt/rp4boot   vfat   rw,noatime,nofail,x-systemd.device-timeout=5s,umask=0022 0 2
F
cat > "$R/etc/modprobe.d/rp4pro-no-ufs.conf" <<'F'
# Internal UFS holds Android. Keep it untouched from Linux.
blacklist ufs_mediatek
blacklist phy_mtk_ufs
blacklist ufshcd_pltfrm
blacklist ufshcd_core
install ufs_mediatek /bin/false
install ufshcd_core /bin/false
F
cat > "$R/etc/systemd/network/20-usb0.network" <<'F'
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
rm -f "$R"/etc/systemd/network/{en,eth}.network          # NetworkManager has everything but usb0
for o in rootfs-m2a rootfs-m3 rootfs-card; do put "$B/$o" "$R"; done
rm -f "$R/etc/systemd/network/25-wlan0.network.pre-nm"

# --- services. No serial-getty@ttyGS0: it hangs PID 1 with a USB-C dock (notes/m3-usbc-dp.md)
in_root systemctl enable systemd-networkd systemd-resolved systemd-timesyncd sshd seatd iwd NetworkManager avahi-daemon bluetooth \
  power-profiles-daemon rp4-handheld rp4-hdmi rp4-usbc rp4-kexec-confirm 2>&1 | grep -vi created || true
in_root systemctl disable greetd wpa_supplicant 2>/dev/null || true
in_root systemctl mask serial-getty@ttyS0.service 2>/dev/null
in_root systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service 2>/dev/null

# --- user alarm
H=$R/home/alarm
for g in seat video input render audio; do in_root gpasswd -a alarm $g >/dev/null; done
mkdir -p "$R/var/lib/systemd/linger"; touch "$R/var/lib/systemd/linger/alarm"
put "$B/rootfs-m2a-alarm" "$H" 1000 --exclude=./.config/hypr --exclude=./.config/foot --exclude=./.config/waybar
put "$R/etc/skel" "$H" 1000
if [ "${PERSONAL:-1}" = 1 ] && [ -f "$W/card/home.tar" ]; then
  tar -C "$H" --numeric-owner -xpf "$W/card/home.tar"; echo "home: captured settings and data restored"
else echo "home: clean"; fi
for o in rootfs-omarchy-alarm rootfs-card-alarm; do put "$B/$o" "$H" 1000; done
for d in "$H" "$R/root"; do mkdir -p "$d/.ssh"; cat "$B"/ssh/laptop_id_ed25519.pub | sed 's/\r$//' > "$d/.ssh/authorized_keys"; chmod 700 "$d/.ssh"; chmod 600 "$d/.ssh/authorized_keys"; done
in_root chown -R alarm:alarm /home/alarm

# --- made per device at first boot
rm -f "$R"/etc/ssh/ssh_host_*; : > "$R/etc/machine-id"
rm -rf "$R"/var/cache/pacman/pkg/*; rm -f "$R/var/log/pacman.log"
in_root gpgconf --homedir /etc/pacman.d/gnupg --kill all 2>/dev/null || true

# --- image
umount -R "$R"; rm -rf "$R"/{dev,run,tmp,proc,sys}/* 2>/dev/null || true; chmod 1777 "$R/tmp"
I=$W/out/card-root.ext4; rm -f "$I"; truncate -s 24G "$I"
mkfs.ext4 -q -F -L rp4root -d "$R" "$I"
e2fsck -fy "$I" >/dev/null 2>&1 || [ $? -le 1 ]
resize2fs -M "$I" >/dev/null 2>&1
eval "$(dumpe2fs -h "$I" 2>/dev/null | awk -F: '/^Block size/{print "BS="$2+0}/^Block count/{print "BC="$2+0}')"
truncate -s $((BS*BC)) "$I"; e2fsck -fn "$I" 2>&1 | tail -1
[ "${KEEP_TREE:-0}" = 1 ] || rm -rf "$R"
(cd "$W/out" && sha256sum card-root.ext4 | tee card-root.ext4.sha256); ls -la "$I"
