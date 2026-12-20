#!/bin/bash
# [laptop, aarch64 host, no root, network] Builds the whole RP4 SD-card root from this repo's scripts and the laptop's
# own build outputs. Nothing comes from an existing card.
#   base      Arch Linux ARM tarball (rp4build/dl, sha256 checked)
#   packages  build/card/packages.txt, newest versions from [omarchy] [core] [extra] [alarm] at build time
#             + build/card/local-packages.txt, our builds in rp4build/out/pkg (build-pkg.sh)
#   kernel    modules of $KVER from $KOUT (the boot image itself goes to boot_b by fastboot, not on the card)
#   GPU       Valkyrie ($VALK), Valkyrie GL (rp4build/out/valkyrie-gl.tar.zst)
#   firmware  rp4build/out/{wifi-fw,audio-fw} (build/wifi-fw.sh from the stock backups)
#   x86       FEX rootfs (rp4build/out/fex-rootfs-x86_64.tar.zst, 40-make-fex-rootfs.sh) -> /opt/fex-rootfs
#   tools     build/tools: rp4-padmouse and the debug tools compiled here, perf scripts copied
#   cores     libretro buildbot Dolphin + MAME 2003-Plus (rp4build/dl/cores, downloaded once, SHA256SUMS kept)
#   config    rootfs-m2a, rootfs-m3, rootfs-card (system); rootfs-m2a-alarm, Omarchy skel, rootfs-omarchy-alarm,
#             rootfs-card-alarm (user alarm); Omarchy's own headless first-install sets up the user and theme
# Left out on purpose: ROMs, BIOS, saves (39-personal-data.sh puts them on the card afterwards), Wi-Fi networks,
# Bluetooth pairings, ssh host keys (made at first boot).
# Runs in a user namespace (needs /etc/subuid). Output: rp4build/out/card-root.ext4 (+ .sha256, + .packages: the exact
# versions this build got), written to a card by 37-write-card.sh.  KEEP_TREE=1 keeps rp4build/rootfs-card.
set -euo pipefail
T=$HOME/Projects/RP4Linux; W=$T/rp4build; B=$T/rp4pro/build; R=$W/rootfs-card
KVER=${KVER:-7.4.0-rc6-rp4-m5}
KOUT=${KOUT:-$W/merge-20261213/work/out}            # modules/lib/modules/$KVER
VALK=${VALK:-$W/merge-20261212/work/out/valkyrie}   # the Valkyrie the m4/m5 card runs
CORES=$W/dl/cores; BUILDBOT=https://buildbot.libretro.com/nightly/linux/aarch64/latest
if [ "${1:-}" != --inner ]; then
  [ "$(uname -m)" = aarch64 ] || { echo "needs an aarch64 host"; exit 1; }
  # --- inputs that need the host's network or toolchain, before entering the namespace
  mkdir -p "$CORES"
  for c in dolphin mame2003_plus; do
    [ -f "$CORES/${c}_libretro.so" ] && continue
    echo "downloading $c from the libretro buildbot"
    curl -fL --retry 3 -o "$CORES/$c.zip" "$BUILDBOT/${c}_libretro.so.zip"
    bsdtar -xf "$CORES/$c.zip" -C "$CORES"; rm "$CORES/$c.zip"
    (cd "$CORES" && sha256sum "${c}_libretro.so" >> SHA256SUMS)
  done
  (cd "$CORES" && sha256sum -c --quiet SHA256SUMS) && echo "cores match $CORES/SHA256SUMS"
  rm -rf "$W/out/card-tools"; mkdir -p "$W/out/card-tools"
  for f in "$B"/tools/*.c; do
    n=$(basename "$f" .c); x=; grep -q xf86drm "$f" && x=$(pkg-config --cflags --libs libdrm)
    cc -O2 -Wall -o "$W/out/card-tools/$n" "$f" -lm $x
  done
  exec unshare --map-auto --map-root-user --mount --pid --uts --ipc --fork --kill-child "$0" --inner
fi
TARBALL=$W/dl/ArchLinuxARM-aarch64-latest.tar.gz
echo "42a4eeaa038994ffd31fa173256ef2f0ef511358eeb41b9ea1f8626391b9b319  $TARBALL" | sha256sum -c --quiet
list() { sed 's/#.*//' "$1" | awk 'NF{print $1}'; }
LOCAL=()
while read -r n; do
  f=$(ls -t "$W"/out/pkg/"$n"-[0-9]*-*.pkg.tar.* 2>/dev/null | grep -v '\.sig$' | head -1 || true)
  [ -n "$f" ] || { echo "missing local package $n: build it with build-pkg.sh (see build/card/local-packages.txt)"; exit 1; }
  LOCAL+=("/run/pkgs/$(basename "$f")")
done < <(list "$B/card/local-packages.txt")
[ -d "$KOUT/modules/lib/modules/$KVER" ] || { echo "no modules for $KVER in $KOUT"; exit 1; }
rm -rf "$R"; mkdir -p "$R"; chmod 755 "$R"
bsdtar -xpf "$TARBALL" -C "$R"

# --- chroot: own /proc and /dev, the host's /sys (sysfs needs its own net namespace, and the build needs the network),
#     the host's DNS only while building
mount --bind "$R" "$R"; mount -t proc proc "$R/proc"; mount --rbind /sys "$R/sys"; mount -t tmpfs -o mode=755 tmpfs "$R/dev"; mount -t tmpfs -o mode=755 tmpfs "$R/run"; mount -t tmpfs tmpfs "$R/tmp"
for n in null zero full random urandom tty; do touch "$R/dev/$n"; mount --bind /dev/$n "$R/dev/$n"; done
mkdir "$R/dev/pts" "$R/dev/shm"; mount -t devpts devpts "$R/dev/pts" -o newinstance,ptmxmode=0666; ln -s pts/ptmx "$R/dev/ptmx"
ln -s /proc/self/fd "$R/dev/fd"
mkdir "$R/run/pkgs"; mount --bind "$W/out/pkg" "$R/run/pkgs"
mv "$R/etc/resolv.conf" "$R/etc/resolv.conf.card" 2>/dev/null || true; cp -L /etc/resolv.conf "$R/etc/resolv.conf"
in_root() { env -i PATH=/usr/local/sbin:/usr/local/bin:/usr/bin HOME=/root LANG=C.UTF-8 SYSTEMD_OFFLINE=1 chroot "$R" "$@"; }
# overlays belong to root, whoever owns them in the project
put() { tar -C "$1" --owner="${3:-0}" --group="${3:-0}" --numeric-owner "${@:4}" -cf - . | tar -C "$2" --numeric-owner --no-overwrite-dir -xpf -; }
LOG=$W/card-pacman.log; : > "$LOG"
pac() { in_root pacman --noconfirm "$@" >> "$LOG" 2>&1 || { grep -iE 'error|conflict|warning' "$LOG" | tail -20; exit 1; }; }

# --- packages
in_root pacman-key --init >/dev/null 2>&1; in_root pacman-key --populate archlinuxarm >/dev/null 2>&1
grep -q '^\[omarchy\]' "$R/etc/pacman.conf" || sed -i '0,/^\[core\]/s//# Omarchy first (as on Omarchy aarch64): a package it also publishes comes from Omarchy.\n[omarchy]\nServer = https:\/\/pkgs.omarchy.org\/edge\/$arch\n\n[core]/' "$R/etc/pacman.conf"
# omarchy-keyring is signed with a key it carries: fetch it unchecked, trust its keyring files, then install it checked
sed '/^\[omarchy\]/a SigLevel = Never' "$R/etc/pacman.conf" > "$R/tmp/pacman-nosig.conf"
pac -Sy; pac -Sw --config /tmp/pacman-nosig.conf omarchy-keyring
K=$(ls "$R"/var/cache/pacman/pkg/omarchy-keyring-*.pkg.tar.* | grep -v '\.sig$' | head -1)
tar -C "$R" -xf "$K" usr/share/pacman/keyrings; in_root pacman-key --populate omarchy >/dev/null 2>&1
rm -f "$R"/usr/share/pacman/keyrings/omarchy{.gpg,-revoked,-trusted}
pac -S omarchy-keyring
# the tarball's kernel and initramfs tools: our kernel is in boot_b
pac -Rdd linux-aarch64 mkinitcpio mkinitcpio-busybox
echo "installing $(list "$B/card/packages.txt" | wc -l) packages from the repos (log: $LOG)"
# overwrite: libretro-core-info and libretro-pcsx-rearmed both ship an .info file
pac -Syu --needed --overwrite '/usr/share/libretro/info/*' $(list "$B/card/packages.txt")
pac -U --needed "${LOCAL[@]}"
# keep our patched builds when the repos publish newer ones
sed -i 's/^#\?IgnorePkg *=.*/IgnorePkg   = gamescope mangohud/' "$R/etc/pacman.conf"
grep -q '^IgnorePkg *= gamescope' "$R/etc/pacman.conf" || { echo "IgnorePkg not set"; exit 1; }
in_root pacman -Q > "$W/out/card-root.packages"
echo "packages: $(wc -l < "$W/out/card-root.packages") (exact versions in rp4build/out/card-root.packages)"

# --- kernel modules, GPU drivers, firmware, x86 rootfs, tools, cores
rm -rf "$R"/usr/lib/modules/*; tar -C "$KOUT/modules/lib/modules" --owner=0 --group=0 --exclude="$KVER/build" -cf - "$KVER" | tar -C "$R/usr/lib/modules" -xf -
in_root depmod "$KVER"
install -m755 "$VALK/libvulkan_valkyrie.so" "$R/usr/lib/"
install -Dm644 "$VALK/valkyrie_icd.aarch64.json" "$R/usr/share/vulkan/icd.d/valkyrie_icd.aarch64.json"
install -m644 "$VALK/VALKYRIE_COMMIT" "$R/usr/share/vulkan/valkyrie.commit"
tar --zstd --no-same-owner -xf "$W/out/valkyrie-gl.tar.zst" -C "$R"
put "$W/out/wifi-fw" "$R/usr/lib/firmware"; chmod 600 "$R"/usr/lib/firmware/mediatek/mt6893/{WIFI,BT_Addr}
install -m644 "$W/out/audio-fw/aw87xxx_acf.bin" "$R/usr/lib/firmware/aw87390_acf.bin"
mkdir -p "$R/opt/fex-rootfs"; tar --zstd --numeric-owner -xpf "$W/out/fex-rootfs-x86_64.tar.zst" -C "$R/opt/fex-rootfs"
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
install -m755 "$W"/out/card-tools/* "$R/usr/local/bin/"
install -m755 "$B"/tools/rp4-{ab,bench,iolog} "$R/usr/local/bin/"; install -m755 "$B/tools/gs-bench.sh" "$R/usr/local/bin/gs-bench"
in_root ldd /usr/local/bin/rp4-padmouse | grep -q 'not found' && { echo "rp4-padmouse does not link in the image"; exit 1; }

# --- services. No serial-getty@ttyGS0: it hangs PID 1 with a USB-C dock (notes/m3-usbc-dp.md)
in_root systemctl enable systemd-networkd systemd-resolved systemd-timesyncd sshd seatd iwd NetworkManager avahi-daemon bluetooth \
  power-profiles-daemon rp4-handheld rp4-hdmi rp4-usbc rp4-kexec-confirm rp4-powerkey 2>&1 | grep -vi created || true
in_root systemctl disable greetd wpa_supplicant 2>/dev/null || true
in_root systemctl mask serial-getty@ttyS0.service 2>/dev/null
in_root systemctl --global enable pipewire.socket pipewire-pulse.socket wireplumber.service 2>/dev/null

# --- user alarm
H=$R/home/alarm
for g in seat video input render audio; do in_root gpasswd -a alarm $g >/dev/null; done
mkdir -p "$R/var/lib/systemd/linger"; touch "$R/var/lib/systemd/linger/alarm"
put "$B/rootfs-m2a-alarm" "$H" 1000 --exclude=./.config/hypr --exclude=./.config/foot --exclude=./.config/waybar
put "$R/etc/skel" "$H" 1000
for o in rootfs-omarchy-alarm rootfs-card-alarm; do put "$B/$o" "$H" 1000; done
mkdir -p "$H/.config/retroarch/cores" "$H/.config/retroarch/system"
install -m644 "$CORES"/{dolphin,mame2003_plus}_libretro.so "$H/.config/retroarch/cores/"
for d in "$H" "$R/root"; do mkdir -p "$d/.ssh"; sed 's/\r$//' "$B"/ssh/laptop_id_ed25519.pub > "$d/.ssh/authorized_keys"; chmod 700 "$d/.ssh"; chmod 600 "$d/.ssh/authorized_keys"; done
in_root chown -R alarm:alarm /home/alarm
as_alarm() { in_root runuser -u alarm -- env -i HOME=/home/alarm USER=alarm LOGNAME=alarm SHELL=/bin/bash LANG=en_US.UTF-8 \
  PATH=/usr/local/bin:/usr/bin OMARCHY_PATH=/usr/share/omarchy "$@"; }
# Omarchy's own install path for a new user without a session (as its ISO does): xdg dirs, browser, theme
as_alarm OMARCHY_SETUP_CONTEXT=iso-chroot omarchy-provision-user --first-install > "$W/card-omarchy.log" 2>&1 || echo "omarchy-provision-user: exit $? (log: rp4build/card-omarchy.log)"
[ -s "$H/.local/state/omarchy/current/theme.name" ] && echo "omarchy theme: $(cat "$H/.local/state/omarchy/current/theme.name")" \
  || { echo "omarchy: no theme set, see rp4build/card-omarchy.log"; tail -15 "$W/card-omarchy.log"; exit 1; }
# ES-DE's empty ROM folder for every system (the personal-data copy fills them)
as_alarm es-de --create-system-dirs > "$W/card-esde.log" 2>&1 || true
echo "ES-DE ROM folders: $(find "$H/ROMs" -mindepth 1 -maxdepth 1 -type d | wc -l)"

# --- made per device at first boot
rm -f "$R"/etc/ssh/ssh_host_*; : > "$R/etc/machine-id"
rm -rf "$R"/var/cache/pacman/pkg/*; rm -f "$R/var/log/pacman.log"
in_root gpgconf --homedir /etc/pacman.d/gnupg --kill all 2>/dev/null || true
rm -f "$R/etc/resolv.conf"; mv "$R/etc/resolv.conf.card" "$R/etc/resolv.conf" 2>/dev/null || true

# --- image
umount -l "$R"; rm -rf "$R"/{dev,run,tmp,proc,sys}/* 2>/dev/null || true; chmod 1777 "$R/tmp"
I=$W/out/card-root.ext4; rm -f "$I"; truncate -s 32G "$I"
mkfs.ext4 -q -F -L rp4root -d "$R" "$I"
e2fsck -fy "$I" >/dev/null 2>&1 || [ $? -le 1 ]
resize2fs -M "$I" >/dev/null 2>&1
eval "$(dumpe2fs -h "$I" 2>/dev/null | awk -F: '/^Block size/{print "BS="$2+0}/^Block count/{print "BC="$2+0}')"
truncate -s $((BS*BC)) "$I"; e2fsck -fn "$I" 2>&1 | tail -1
[ "${KEEP_TREE:-0}" = 1 ] || rm -rf "$R"
(cd "$W/out" && sha256sum card-root.ext4 | tee card-root.ext4.sha256); ls -la "$I"
