#!/bin/bash
# Runs ON the build laptop: builds rp4pro/build/pkg/gamescope-rp4 (Arch gamescope 3.17.1 + split render/display
# KMS patch) in the buildroot container. Output: out/pkg/gamescope-*.pkg.tar.*
set -euo pipefail
D=~/Projects/RP4Linux/rp4build; B=$D/buildroot; P=~/Projects/RP4Linux/rp4pro
NS="sudo systemd-nspawn -q --resolv-conf=replace-host -D $B --bind=$P:/project --bind=$D/out:/out"
$NS bash -c 'set -e
  id builder >/dev/null 2>&1 || useradd -m builder
  rm -rf /home/builder/gamescope-rp4 && cp -r /project/build/pkg/gamescope-rp4 /home/builder/ && chown -R builder: /home/builder/gamescope-rp4
  cd /home/builder/gamescope-rp4
  deps=$(su builder -c "source PKGBUILD; printf \"%s\n\" \"\${depends[@]}\" \"\${makedepends[@]}\"" | sed "s/[<>=].*//")
  pacman -S --noconfirm --needed base-devel $deps
  su builder -c "makepkg -f --nocheck --skippgpcheck"
  mkdir -p /out/pkg && cp -v gamescope-*.pkg.tar.* /out/pkg/' > $D/gamescope-build.log 2>&1 || { tail -40 $D/gamescope-build.log; exit 1; }
tail -3 $D/gamescope-build.log
