#!/usr/bin/env python3
"""Turn the driver's addresses in a trace of ratetrace.d into names, one line per event. usage: ratetrace.py TRACE DECOMPILED.c
The names come from the decompiled listing in build/ ("//// address name")."""
import bisect, re, sys
names = sorted((int(a, 16), n) for a, n in re.findall(r"(?m)^//// ([0-9a-f]{8}) (.*)$", open(sys.argv[2]).read())); at = [a for a, _ in names]
base = None; event = None; stack = []
def show():
    if event: print(event + ("" if not stack else "\n" + " " * 28 + "by " + " < ".join(stack)))
for l in open(sys.argv[1]):
    l = l.rstrip()
    if l.startswith("trace of"): base = int(l.split()[-1], 16); print(l); continue
    if re.match(r"\s*\d+ us ", l): show(); event, stack = re.sub(r"_ZN\d+(IOAudioEngine|IOFWIsochChannel)\d+(\w+?)E(v|19_IO\w+)\b", r"\1::\2", l), []; continue
    m = re.match(r"\s+(?:M-AudioFireWireDICEU`)?0x([0-9a-f]+)$", l)
    if m and base and 0 <= int(m[1], 16) - base < 0x1f000:
        o = int(m[1], 16) - base; stack.append("%s+%#x" % (re.sub(r"m_audio_D_FW|com_m_audio_FW", "", names[bisect.bisect(at, o) - 1][1]), o))
    elif "`" in l and "IOAudio" in l: stack.append("A:" + re.sub(r"\(.*?\)(?=\+|$)", "", l.strip().split("`")[1]))
show()
