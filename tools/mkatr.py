#!/usr/bin/env python3
"""mkatr.py BOOTIMG OUT.atr: a single-density (720 x 128 bytes) bootable .atr from a boot image.

BOOTIMG is ld65's output with src/boot.cfg: a 6-byte boot header (flags, sector count, load
address $1FFA, init address) followed by the program from $2000. This sets the sector count,
pads to whole sectors and writes the ATR header. The OS boot loader reads the sectors to $1FFA
and jumps to $2000; no DOS is involved.
"""
import sys
img = bytearray(open(sys.argv[1], 'rb').read())
n = (len(img) + 127) // 128
assert n < 256, 'boot image too long'
img[1] = n
img += bytes(n * 128 - len(img))
disk = img + bytes(720 * 128 - len(img))
paras = len(disk) // 16
hdr = bytes([0x96, 0x02, paras & 0xFF, (paras >> 8) & 0xFF, 128, 0, (paras >> 16) & 0xFF]) + bytes(9)
open(sys.argv[2], 'wb').write(hdr + disk)
print(f'wrote {sys.argv[2]}: {n} boot sectors, {len(hdr) + len(disk)} bytes')
