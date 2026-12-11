#!/bin/sh
# Stage RP4 Pro Wi-Fi/BT/audio-amp firmware + per-device calibration from the stock backups into rp4build/out/wifi-fw,
# then (with an argument "push") install it on the device at 10.55.0.1. Proprietary/per-device: never commit.
#   firmware:     super.img -> vendor_a (ext4) /firmware/{soc3_0_*,WIFI_RAM_CODE_soc3_0_1a_1.bin,*.cfg}
#   speaker amp:  vendor_a /firmware/aw87xxx_acf.bin -> aw87390_acf.bin (same ACF format, mainline name)
#   calibration:  nvdata.img (ext4) /APCFG/APRDEB/{WIFI,BT_Addr} -> mediatek/mt6893/
set -e
B=$HOME/Projects/RP4Linux/rp4build
cd "$B"
mkdir -p out/stock-super out/wifi-fw/mediatek/mt6893
bin/ns.sh bash -c '
set -e
P=/project/device-backup/partitions-full/by-name
[ -f /work/out/stock-super/vendor_a.img ] || (cd /work/out/stock-super && lpunpack -p vendor_a $P/super.img .)
cd /work/out/wifi-fw
for f in WIFI_RAM_CODE_soc3_0_1a_1.bin WMT_SOC.cfg conninfra.cfg BT_FW.cfg soc3_0_patch_wmmcu_1a_1_hdr.bin \
         soc3_0_ram_bt_1_1_hdr.bin soc3_0_ram_bt_1a_1_hdr.bin soc3_0_ram_mcu_1_1_hdr.bin soc3_0_ram_mcu_1a_1_hdr.bin \
         soc3_0_ram_mcu_e1_hdr.bin soc3_0_ram_wifi_1a_1_hdr.bin soc3_0_ram_wmmcu_1a_1_hdr.bin; do
	debugfs -R "dump /firmware/$f $f" /work/out/stock-super/vendor_a.img 2>/dev/null
done
debugfs -R "dump /firmware/aw87xxx_acf.bin aw87390_acf.bin" /work/out/stock-super/vendor_a.img 2>/dev/null
for f in WIFI BT_Addr; do debugfs -R "dump /APCFG/APRDEB/$f mediatek/mt6893/$f" $P/nvdata.img 2>/dev/null; done
chown -R 1000:1000 .'
if [ "$1" = push ]; then
	tar -C out/wifi-fw -cf - . | ssh root@10.55.0.1 'tar -C /lib/firmware --no-same-owner -xf - && chmod 600 /lib/firmware/mediatek/mt6893/*'
fi
echo "staged: $B/out/wifi-fw"
