#!/bin/bash
# Downloads the official Arch Linux ARM generic aarch64 rootfs and verifies md5 + GPG signature.
set -euo pipefail
W=${RP4_WORK:-/root/rp4}; D=$W/dl; mkdir -p $D; cd $D
F=ArchLinuxARM-aarch64-latest.tar.gz; U=http://os.archlinuxarm.org/os
FPR=68B3537F39A313B3E574D06777193F152BDBE6A6   # Arch Linux ARM Build System <builder@archlinuxarm.org>
[ -f $F ] || wget -q $U/$F
wget -q -O $F.md5 $U/$F.md5; wget -q -O $F.sig $U/$F.sig
md5sum -c $F.md5
export GNUPGHOME=$D/gnupg; mkdir -p -m700 $GNUPGHOME
gpg -q --batch --keyserver hkps://keyserver.ubuntu.com --recv-keys $FPR 2>&1 | tail -2 || true
gpg --batch --status-fd 1 --verify $F.sig $F 2>/dev/null | grep -E "VALIDSIG|GOODSIG" | tee $D/verify.txt
grep -q "VALIDSIG $FPR" $D/verify.txt && echo "SIGNATURE OK (fingerprint $FPR)"
ls -la $F; sha256sum $F
