#!/usr/bin/env python3
"""Builds AOSP bootloader_control records (misc partition, offset 0x800) for the RP4 Pro.

Layout (struct bootloader_control, 32 bytes, little endian):
  char slot_suffix[4]; uint32 magic 'BCAB'; uint8 version; uint8 nb_slot:3, recovery_tries_remaining:3;
  uint8 reserved0[2]; slot_metadata slot_info[4] (uint16: priority:4, tries_remaining:3,
  successful_boot:1, verity_corrupted:1, reserved:7); uint8 reserved1[8]; uint32 crc32_le (of bytes 0..27)

Usage: make_slot_records.py <stock misc.img> <out dir>
The stock record is parsed first and only the slot fields are changed, so every other byte stays as the
bootloader wrote it.
"""
import struct, sys, zlib, os

OFF = 0x800

def parse(rec):
    suffix, magic, ver, b = struct.unpack_from('<4sIBB', rec, 0)
    assert magic == 0x42414342, "not a bootloader_control record"
    slots = []
    for s in range(4):
        v, = struct.unpack_from('<H', rec, 12 + 2 * s)
        slots.append(dict(priority=v & 0xf, tries=(v >> 4) & 7, successful=(v >> 7) & 1, verity=(v >> 8) & 1))
    return suffix, ver, b & 7, slots

def build(stock, active, slots_cfg):
    rec = bytearray(stock)
    rec[0:4] = (b'_a' if active == 0 else b'_b') + b'\0\0'
    for s, c in slots_cfg.items():
        v, = struct.unpack_from('<H', rec, 12 + 2 * s)
        v &= ~0x1ff  # clear priority, tries, successful, verity
        v |= (c['priority'] & 0xf) | ((c['tries'] & 7) << 4) | ((c['successful'] & 1) << 7)
        struct.pack_into('<H', rec, 12 + 2 * s, v)
    struct.pack_into('<I', rec, 28, zlib.crc32(bytes(rec[:28])) & 0xffffffff)
    return bytes(rec)

def main():
    misc, out = sys.argv[1], sys.argv[2]
    stock = open(misc, 'rb').read()[OFF:OFF + 32]
    crc, = struct.unpack_from('<I', stock, 28)
    assert crc == zlib.crc32(stock[:28]) & 0xffffffff, "stock CRC mismatch"
    suffix, ver, nb, slots = parse(stock)
    assert nb == 2, nb
    print("stock:", suffix, slots[:2])
    recs = {
        # Android normal: A first and successful; B lower priority, still successful (as stock).
        'slot-android.bin': build(stock, 0, {0: dict(priority=15, tries=1, successful=1),
                                             1: dict(priority=14, tries=1, successful=1)}),
        # Linux once: B first but NOT successful with 1 try; LK spends the try, next boot falls back to A.
        'slot-linux-once.bin': build(stock, 1, {0: dict(priority=14, tries=1, successful=1),
                                                1: dict(priority=15, tries=1, successful=0)}),
        # Linux stay: B first and successful (no fallback). Only for later, once Linux is trusted.
        'slot-linux-stay.bin': build(stock, 1, {0: dict(priority=14, tries=1, successful=1),
                                                1: dict(priority=15, tries=1, successful=1)}),
    }
    os.makedirs(out, exist_ok=True)
    for name, rec in recs.items():
        open(os.path.join(out, name), 'wb').write(rec)
        _, _, _, sl = parse(rec)
        print(f"{name}: {rec.hex()}  A={sl[0]} B={sl[1]}")
    assert recs['slot-android.bin'] == stock, "android record should equal the current stock record"
    print("slot-android.bin is byte-identical to the current record: OK")

if __name__ == '__main__':
    main()
