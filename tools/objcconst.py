#!/usr/bin/env python3
"""tools/objcconst.py BINARY ADDRESS[:COUNT]...   Print floats and doubles at an address of an i386 program. Reads only."""
import struct, sys
b = open(sys.argv[1], 'rb').read(); n = struct.unpack('<I', b[16:20])[0]; p = 28; segs = []
for _ in range(n):
    c, s = struct.unpack('<2I', b[p:p + 8])
    if c == 1: segs.append(struct.unpack('<4I', b[p + 24:p + 40]))
    p += s
def at(a, k):
    for v, vs, fo, fs in segs:
        if v <= a < v + fs: return b[fo + a - v:fo + a - v + k]
    return bytes(k)
for a in sys.argv[2:]:
    a, _, k = a.partition(':'); a = int(a, 16); k = int(k or 2)
    print(hex(a), ['%.7g' % x for x in struct.unpack('<%df' % k, at(a, 4 * k))], 'double %.9g' % struct.unpack('<d', at(a, 8))[0])
