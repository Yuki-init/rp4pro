# [laptop, root] Read-only report of an SD card in /dev/mmcblk0: SCR/SSR fields and the bus modes from an SD CMD6 mode-0 (check, no switch) query.
# Usage: sudo python3 -I build/laptop/sd-caps.py
import fcntl, struct, ctypes, sys
ssr = bytes.fromhex(open('/sys/block/mmcblk0/device/ssr').read().strip())
scr = bytes.fromhex(open('/sys/block/mmcblk0/device/scr').read().strip())
def bits(b, hi, lo):  # SD register bit numbering, MSB = len*8-1
    v = int.from_bytes(b, 'big'); return (v >> lo) & ((1 << (hi - lo + 1)) - 1)
print("SCR: SD_SPEC=%d SD_SPEC3=%d SD_SPEC4=%d SD_SPECX=%d bus widths=0x%x" % (bits(scr,59,56), bits(scr,47,47), bits(scr,42,42), bits(scr,41,38), bits(scr,51,48)))
sc = {0:'0',1:'2',2:'4',3:'6',4:'10'}
print("SSR: speed class=C%s  UHS grade=U%d  video class=V%d  app perf=A%d" % (sc.get(bits(ssr,447,440),'?'), bits(ssr,399,396), bits(ssr,391,384), bits(ssr,339,336)))
# CMD6 mode 0 (check only): arg 0x00FFFFFF, 64-byte status
buf = ctypes.create_string_buffer(64)
MMC_RSP_R1 = 0x15; MMC_CMD_ADTC = 0x20
cmd = struct.pack('iiII4IIIIIIIII Q'.replace(' ',''), 0, 0, 6, 0x00FFFFFF, 0,0,0,0, MMC_RSP_R1|MMC_CMD_ADTC, 64, 1, 0, 0, 0, 0, 0, ctypes.addressof(buf))
assert len(cmd) == 72, len(cmd)
req = (3 << 30) | (72 << 16) | (0xB3 << 8) | 0   # _IOWR(0xB3, 0, struct mmc_ioc_cmd)
with open('/dev/mmcblk0', 'rb') as f: fcntl.ioctl(f, req, cmd)
st = buf.raw
print("CMD6 raw:", st.hex())
g1 = bits(st, 415, 400)  # function group 1 (bus speed); groups 2-6 follow, 16 bits each, upward
names = ['SDR12/default','SDR25/high-speed','SDR50','SDR104','DDR50']
print("bus speed modes supported:", ", ".join(n for i, n in enumerate(names) if g1 >> i & 1))
print("max current at 3.3V/1.8V: %d mA" % bits(st, 511, 496))
ds = bits(st, 447, 432); print("driver types supported:", ", ".join(t for i,t in enumerate('BACD') if ds >> i & 1))
cl = bits(st, 463, 448); print("current limits supported:", ", ".join(c for i,c in enumerate(['200mA','400mA','600mA','800mA']) if cl >> i & 1))
