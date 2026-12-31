#!/usr/bin/env python3
"""Pictures of the panel from a console log (kernel patch 0177): spes-shots.py LOG OUT.png  (all shots side by side)"""
import re, struct, sys, zlib
W, H, Z = 60, 133, 5
log = open(sys.argv[1], 'rb').read().decode('latin-1')
shots = {}
for tag, y, row in re.findall(r'SPES SHOT (\S+) (\d+) ([0-9a-f]{%d,})' % (W * 4 - 16), log):
    shots.setdefault(tag, {})[int(y)] = [int(row.ljust(W * 4, '0')[i:i + 4], 16) for i in range(0, W * 4, 4)]   # the console cuts at 255
if not shots:
    sys.exit('no SPES SHOT lines')
def rgb(c):
    return bytes(((c >> 11) * 255 // 31, (c >> 5 & 63) * 255 // 63, (c & 31) * 255 // 31))
gap, out = bytes((255, 0, 255)) * 4, []
for y in range(H):
    line = b''.join(b''.join(rgb(c) * Z for c in s.get(y, [0xf81f] * W)) + gap for s in shots.values())
    out += [b'\0' + line] * Z
width = (len(out[0]) - 1) // 3
def chunk(k, d):
    return struct.pack('>I', len(d)) + k + d + struct.pack('>I', zlib.crc32(k + d))
open(sys.argv[2], 'wb').write(b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>2I5B', width, len(out), 8, 2, 0, 0, 0)) +
                              chunk(b'IDAT', zlib.compress(b''.join(out))) + chunk(b'IEND', b''))
print(', '.join('%s (%d of %d rows)' % (t, len(s), H) for t, s in shots.items()))
