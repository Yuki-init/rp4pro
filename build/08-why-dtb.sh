#!/bin/bash
O=/root/rp4/kbuild; K=/root/rp4/linux
grep -n "EMBEDDED_DTB\|ARCH_MEDIATEK=\|MT6893" $O/.config | head
echo "== Kconfig 190-260"; sed -n '185,260p' $K/arch/arm64/Kconfig.platforms
echo "== fragments mentioning EMBEDDED"; grep -n "EMBEDDED_DTB" $K/arch/arm64/configs/rp4pro_*.config $K/arch/arm64/configs/rp4pro_defconfig
