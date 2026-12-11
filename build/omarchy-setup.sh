#!/bin/bash
# Desktop mode -> Omarchy (selective), run ON THE RP4 as root, with the files of this repo in /root/omarchy-setup/:
#   omarchy-keyring-*.pkg.tar.zst (from an Omarchy machine's pacman cache), rootfs-omarchy-alarm/,
#   rootfs-m3/etc/NetworkManager/conf.d/10-rp4pro.conf.
# What it does (see notes/omarchy.md):
#   1. [omarchy] repo above [core] + keyring, then the `omarchy` package (greetd/plymouth come along but stay disabled:
#      rp4-desktop.service / rp4-handheld.service own tty1).
#   2. A selective part of Omarchy's base package list (no docker, office, CJK IME, dev toolchains).
#   3. alarm's home seeded from /etc/skel (old configs to ~/.config-pre-omarchy), plus the RP4 overlay
#      (monitors/touch/gamepad/Valkyrie GL env for uwsm).
#   4. Wi-Fi/Ethernet to NetworkManager (iwd backend); usb0 stays on systemd-networkd. Run this part from a USB
#      shell, or expect the Wi-Fi SSH session to drop for a few seconds.
# Theme (omarchy install/user/theme.sh) runs in the session afterwards: first login runs omarchy-provision-first-run,
# then: as alarm in the session, `bash $OMARCHY_PATH/install/user/theme.sh`.
set -euo pipefail
S=/root/omarchy-setup

# 1. repo + keyring (bootstrap the keyring files so the package signature can be checked, then install it properly)
if ! grep -q '^\[omarchy\]' /etc/pacman.conf; then
  cp /etc/pacman.conf /etc/pacman.conf.pre-omarchy
  sed -i '0,/^\[core\]/s//[omarchy]\nServer = https:\/\/pkgs.omarchy.org\/edge\/$arch\n\n[core]/' /etc/pacman.conf
fi
if ! pacman -Q omarchy-keyring >/dev/null 2>&1; then
  k=$(ls $S/omarchy-keyring-*.pkg.tar.zst | head -1)
  tar -C / -xf "$k" usr/share/pacman/keyrings
  pacman-key --populate omarchy
  rm -f /usr/share/pacman/keyrings/omarchy{.gpg,-revoked,-trusted}
  pacman -U --noconfirm "$k"
fi
pacman -Sy
# ttf-jetbrains-mono-nerd conflicts with Omarchy's -basic font; pipewire-jack replaces jack2
pacman -Q ttf-jetbrains-mono-nerd >/dev/null 2>&1 && pacman -Rdd --noconfirm ttf-jetbrains-mono-nerd
pacman -Q jack2 >/dev/null 2>&1 && pacman -Rdd --noconfirm jack2
pacman -S --needed --noconfirm omarchy

# 2. selective base packages
pacman -S --needed --noconfirm qt6-imageformats qt6-multimedia qtengine xdg-terminal-exec xdg-desktop-portal-gtk \
  xdg-user-dirs wl-clipboard slurp hyprpicker hyprsunset brightnessctl pamixer wtype gnome-themes-extra \
  woff2-font-awesome noto-fonts-emoji udisks2 gvfs-mtp gvfs-smb nss-mdns bash-completion starship zoxide eza fzf fd \
  bat ripgrep btop less man-db tldr nvim omarchy-nvim plain folio omaview lazygit tmux unzip dosfstools exfatprogs \
  imagemagick ffmpegthumbnailer libvips python-gobject socat inetutils whois expac zram-generator \
  omarchy-power-profiles-daemon hyprland-preview-share-picker omarchy-screensaver omarchy-hyprland-titlebars \
  localsend google-chrome gst-plugin-pipewire pipewire-jack qrencode zbar tesseract tesseract-data-eng
systemctl enable power-profiles-daemon avahi-daemon
systemctl disable greetd 2>/dev/null || true

# 3. user alarm
H=/home/alarm; B=$H/.config-pre-omarchy
if [ ! -d $B ]; then
  mkdir -p $B
  for d in hypr foot waybar mako fuzzel; do [ -e $H/.config/$d ] && mv $H/.config/$d $B/; done
  for f in .bashrc .bash_profile; do [ -e $H/$f ] && cp -a $H/$f $B/; done
  cp -a /etc/skel/. $H/
fi
cp -a $S/rootfs-omarchy-alarm/. $H/
chown -R alarm:alarm $H

# 4. networking
install -Dm644 $S/rootfs-m3/etc/NetworkManager/conf.d/10-rp4pro.conf /etc/NetworkManager/conf.d/10-rp4pro.conf
mkdir -p /root/networkd-pre-nm
for f in 25-wlan0.network en.network eth.network; do
  [ -e /etc/systemd/network/$f ] && mv /etc/systemd/network/$f /root/networkd-pre-nm/
done
systemctl restart systemd-networkd
systemctl enable --now NetworkManager
