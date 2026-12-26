#!/usr/bin/env python3
"""Make Ghidra's C of an i386 Objective-C program readable: full selectors, instance variable names, constants with their values.
   tools/objcread.py BINARY DECOMPILED.c OTOOL_OV.txt > OUT      (reads only; the output stays in build/, it is M-Audio's code)"""
import re, struct, sys
b = open(sys.argv[1], 'rb').read(); src = open(sys.argv[2], errors='replace').read(); meta = open(sys.argv[3], errors='replace').read()
n = struct.unpack('<I', b[16:20])[0]; p = 28; segs = []
for _ in range(n):
    c, s = struct.unpack('<2I', b[p:p + 8])
    if c == 1: segs.append(struct.unpack('<4I', b[p + 24:p + 40]))
    p += s
def at(a, k):
    for v, vs, fo, fs in segs:
        if v <= a < v + fs: return b[fo + a - v:fo + a - v + k]
    return b''
def cstr(a):
    s = at(a, 200); return s.split(b'\0')[0].decode('latin1') if s else ''
def word(a):
    s = at(a, 4); return struct.unpack('<I', s)[0] if len(s) == 4 else 0
# classes: name -> (superclass, {offset: ivar})
classes = {}; cur = None; off = None
for l in meta.splitlines():
    m = re.match(r'\s*super_class\s+0x\w+\s+(\S+)', l)
    if m: sup = m[1]; continue
    m = re.match(r'\s*name\s+0x\w+\s+(\S+)', l)
    if m: cur = m[1]; classes.setdefault(cur, [sup if 'sup' in globals() else '', {}]); continue
    m = re.match(r'\s*ivar_offset\s+0x(\w+)', l)
    if m: off = int(m[1], 16); classes[cur][1][off] = pending if pending else '?'; pending = None; continue
    m = re.match(r'\s*ivar_name\s+0x\w+\s+(\S+)', l)
    if m: pending = m[1]
def ivars(c):
    d = {}; seen = set()
    while c in classes and c not in seen: seen.add(c); d = {**classes[c][1], **d}; c = classes[c][0]
    return d
def num(m):
    a = int(m[1], 16); s = at(a, 8)
    if len(s) < 8: return m[0]
    f = struct.unpack('<f', s[:4])[0]; d = struct.unpack('<d', s)[0]; ok = lambda x: x == x and (x == 0 or 1e-5 < abs(x) < 1e7)
    return '{%s}' % '|'.join([('%.6gf' % f) if ok(f) else '', ('%.8gd' % d) if ok(d) else ''])
def imm(m):                                                      # immediate floats in calls
    v = int(m[0], 16); f = struct.unpack('<f', struct.pack('<I', v))[0]; return '%s{%.6g}' % (m[0], f) if 1e-4 < abs(f) < 1e6 else m[0]
skip = re.compile(r'^ *(undefined\d?|int|uint|char|cfstringStruct|long|ulong|bool|byte|float|double|longdouble|undefined8|ulonglong|code) \*{0,2}[a-zA-Z_0-9]+( ?\[[0-9]+\])*;$|^$|WARNING')
for fn in re.split(r'(?=^//// )', src, flags=re.M):
    h = fn.split('\n', 1)[0]; m = re.search(r'[-+]\[(\w+?)(?:\(\w+\))?_', h); iv = ivars(m[1]) if m else {}
    fn = re.sub(r'PTR_s_\w+?_([0-9a-f]{8})\b', lambda m: '@' + (cstr(word(int(m[1], 16))) or m[0]), fn)
    fn = re.sub(r'_objc_msgSend(?:_fpret|_stret|Super)?\(', lambda m: {'_objc_msgSend(': 'MSG(', '_objc_msgSend_fpret(': 'MSGf(', '_objc_msgSend_stret(': 'MSGst('}.get(m[0], 'SUPER('), fn)
    fn = re.sub(r'\*\([\w ]+\*{1,2}\)\((?:\(int\))?param_1 \+ (0x[0-9a-f]+|\d+)\)', lambda m: 'self->' + iv.get(int(m[1], 0), m[1]), fn)
    fn = re.sub(r'_?_?DAT_([0-9a-f]{8})', num, fn); fn = re.sub(r'\b0x[34bc][0-9a-f]{7}\b', imm, fn)
    fn = re.sub(r'\((?:undefined\d?|longdouble|cfstringStruct) \*{0,2}\)', '', fn); fn = fn.replace('&cf_', '@"').replace('undefined4', 'u4')
    sys.stdout.write('\n'.join(l for l in fn.split('\n') if not skip.search(l)) + '\n')
