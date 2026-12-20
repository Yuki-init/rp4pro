#!/bin/bash
# Runs ON the build laptop: builds rp4pro/build/pkg/<dir> with makepkg in the buildroot container.
# Usage: build-pkg.sh <dir> [local package names to install from out/pkg first, e.g. freeimage]
# Extra nspawn args: NS_EXTRA="--bind-ro=..." build-pkg.sh <dir>
# Output: out/pkg/*.pkg.tar.*  Log: <dir>-build.log
set -euo pipefail
N=$1; shift; PRE="$*"
D=~/Projects/RP4Linux/rp4build; B=$D/buildroot; P=~/Projects/RP4Linux/rp4pro
NS="sudo systemd-nspawn -q --resolv-conf=replace-host -D $B --bind=$P:/project --bind=$D/out:/out ${NS_EXTRA:-}"
$NS bash -c 'set -e; N='"$N"'; PRE="'"$PRE"'"
  id builder >/dev/null 2>&1 || useradd -m builder
  for p in $PRE; do pacman -U --noconfirm --needed $(ls -t /out/pkg/$p-[0-9]*.pkg.tar.* | head -1); done
  rm -rf /home/builder/$N && cp -r /project/build/pkg/$N /home/builder/ && chown -R builder: /home/builder/$N
  cd /home/builder/$N
  deps=$(su builder -c "source PKGBUILD; printf \"%s\n\" \"\${depends[@]}\" \"\${makedepends[@]}\"" | sed "s/[<>=].*//")
  deps=$(pacman -T $deps || true)
  pacman -S --noconfirm --needed base-devel $deps
  rm -f *.pkg.tar.*
  su builder -c "makepkg -f --nocheck --skippgpcheck"
  mkdir -p /out/pkg && cp -v *.pkg.tar.* /out/pkg/' > $D/$N-build.log 2>&1 || { tail -40 $D/$N-build.log; exit 1; }
tail -3 $D/$N-build.log
