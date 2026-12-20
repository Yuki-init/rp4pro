#!/bin/bash
# Runs ON the build laptop (natively, no container: it only repacks upstream's prebuilt aarch64 release).
# Output: out/pkg/proton-ge-rp4-*.pkg.tar.zst
set -euo pipefail
P=~/Projects/RP4Linux/rp4pro/build/pkg/proton-ge-rp4; O=~/Projects/RP4Linux/rp4build/out/pkg
W=~/Projects/RP4Linux/rp4build/proton-ge-build; DL=~/Projects/RP4Linux/rp4build/dl/proton
rm -rf "$W"; cp -r "$P" "$W"; cd "$W"
ln -sf "$DL"/GE-Proton11-*-aarch64.tar.gz . 2>/dev/null || true   # reuse an earlier download
sed 's/^CARCH=.*/CARCH="aarch64"/; s/^CHOST=.*/CHOST="aarch64-unknown-linux-gnu"/' /etc/makepkg.conf > makepkg.conf
PKGDEST="$W" COMPRESSZST="zstd -c -T0 -10 -" makepkg --config makepkg.conf -f --nodeps
sudo mkdir -p "$O"; sudo cp -v "$W"/proton-ge-rp4-*.pkg.tar.* "$O"/
ls -lh "$O"/proton-ge-rp4-*
