#!/usr/bin/env python3
"""Make the OpenAudio edition of M-Audio's ProFire kext from the official 2.4.4 package. Loads and installs nothing.

usage: patch.py OFFICIAL_2.5_KEXT OUT.kext [--modern] [--without-resume-fix | --wait-clock]
  OFFICIAL_2.5_KEXT  Payload/System/Library/Extensions/M-AudioFireWireDICE.kext of the official package
  --modern           for macOS 14 and later: import the two IOAudioEngine methods that took the place of reserved slots 15 and 16
  --wait-clock       TEST: after a change of rate or clock source, wait for the unit's clock before the streams start (docs/DRIVER.md); version 2.8.1; it did not cure the fault
  --without-resume-fix   the 2.8 of before, without change 5

What it changes, and why (docs/DRIVER.md):
  1. every `delete` and `delete[]` goes through a null check (macOS 10.13 panics on a null one)
  2. version 2.8.2: Apple's exclude list refuses this driver up to 2.6
  3. IOPropertyMatch: only the ProFire 2626 and 610 start the driver (Apple's FireWire matching ignores Model_ID)
  4. x86_64 only
  5. a stop right after a pause also clears the "in use" mark, or the unit stays silent after a change of sample rate (docs/DRIVER.md)
"""
import hashlib, os, plistlib, shutil, struct, subprocess, sys, tempfile

INPUT_SHA = "6902b82defcbf3e697566f88d4f9df9f54c1ef225d8865a3e55d42d6e13a1ba9"   # x86_64 slice of 2.5
VERSION, WAIT_VERSION, RESUME_VERSION = "2.8", "2.8.1", "2.8.2"
UNITS = {"com_m_audio_FW2626AudioDevice": 16, "com_m_audio_ProFire610AudioDevice": 17}   # Model_ID of each unit
TEXT_OLD, TEXT_NEW = 0x8C4, 0x880                    # __text grows down into the empty space after the load commands
THUNK = {"__ZdlPv": 0x890, "__ZdaPv": 0x8A0}
WAIT_AT, WAIT_CALL, WAIT_OLD = 0x500, 0x150D5, 0x14F60   # where our code goes; the call that is turned to it; what that called before
RESUME_AT, STOP_AT, STOP_DONE = 0x8B0, 0xDB0D, 0xDB2A    # our code; the branch in FWDiscreteEngine::stopAudioEngine that is changed; where it goes on
STOP_OLD = bytes.fromhex("83f803750431c0eb1431c0eb68")   # cmp eax,3 / jne 1f / xor eax,eax / jmp STOP_DONE / 1: xor eax,eax / jmp return
MODERN = {"__ZN13IOAudioEngine24_RESERVEDIOAudioEngine15Ev": "__ZN13IOAudioEngine27calculateSampleTimeoutHiResEyjP21IOAudioEnginePositionPy",
          "__ZN13IOAudioEngine24_RESERVEDIOAudioEngine16Ev": "__ZN13IOAudioEngine22useHiResSampleIntervalEv"}


def die(m): sys.exit("patch.py: " + m)


def wait_code():
    """waitclock.s as bytes, and where in it the kernel's linker has to fill in IOSleep and IOLog."""
    with tempfile.TemporaryDirectory() as t:
        o, b = t + "/w.o", t + "/w.bin"
        subprocess.check_call(["clang", "-c", "-arch", "x86_64", "-mmacosx-version-min=10.13", os.path.join(os.path.dirname(os.path.abspath(__file__)), "waitclock.s"), "-o", o])
        f = open(o, "rb").read(); q = 32
        for _ in range(struct.unpack_from("<I", f, 16)[0]):
            c, z = struct.unpack_from("<II", f, q)
            if c == 0x19: size, off = struct.unpack_from("<QI", f, q + 72 + 40); rel = struct.unpack_from("<I", f, q + 72 + 60)[0]
            q += z
    if rel: die("waitclock.s has relocations")
    code = f[off:off + size]; at = [i + 1 for i in range(len(code)) if code[i:i + 5] == b"\xe8\0\0\0\0"]
    if len(at) != 2: die("waitclock.s should have two open calls")
    return code, {"_IOSleep": at[0], "_IOLog": at[1]}


def patch(d, modern, wait, resume):
    text_new = WAIT_AT if wait else TEXT_NEW
    d = bytearray(d); U = lambda f, o: struct.unpack_from(f, d, o)
    o, end = 32, 32 + U("<I", 20)[0]; text = link = None
    for _ in range(U("<I", 16)[0]):
        c, s = U("<II", o)
        if c == 0x19:
            seg = bytes(d[o + 8:o + 24]).rstrip(b"\0")
            if seg == b"__TEXT": text = o + 72
            if seg == b"__LINKEDIT": link = o
        if c == 2: sym = o
        if c == 11: dys = o
        o += s
    if bytes(d[text:text + 16]).rstrip(b"\0") != b"__text" or U("<Q", text + 32)[0] != TEXT_OLD: die("__text is not where it should be")
    if any(d[end:TEXT_OLD]): die("the space for the null check is not empty")
    symoff, nsym, stroff, strsize = U("<4I", sym + 8)
    name = lambda i: bytes(d[stroff + U("<I", symoff + 16 * i)[0]:]).split(b"\0", 1)[0].decode()

    # 1. null-checked delete
    size = U("<Q", text + 40)[0]
    struct.pack_into("<QQI", d, text + 32, text_new, size + TEXT_OLD - text_new, text_new)
    d[text_new:TEXT_OLD] = b"\x90" * (TEXT_OLD - text_new)
    for a in THUNK.values():                          # test rdi,rdi / je ret / jmp delete / ret
        d[a:a + 11] = b"\x48\x85\xff\x74\x05\xe9\0\0\0\0\xc3"
    ext, n = U("<2I", dys + 8 + 14 * 4)
    keep, first, sites = [], {}, 0
    for i in range(n):
        r = bytes(d[ext + 8 * i:ext + 8 * i + 8]); addr, info = struct.unpack("<iI", r); nm = name(info & 0xFFFFFF)
        if nm not in THUNK: keep.append(r); continue
        if info >> 24 != 0x2D or d[addr - 1] not in (0xE8, 0xE9) or any(d[addr:addr + 4]): die("unexpected delete call at %#x" % addr)
        struct.pack_into("<i", d, addr, THUNK[nm] - (addr + 4)); sites += 1
        if nm not in first: first[nm] = 1; keep.append(struct.pack("<iI", THUNK[nm] + 6, info))
    if sites != 87 or len(first) != 2: die("found %d delete calls, expected 87" % sites)

    # test only: wait for the unit's clock
    if wait:
        code, calls = wait_code()
        if end > WAIT_AT or WAIT_AT + len(code) > TEXT_NEW: die("no room for the wait")
        if d[WAIT_CALL] != 0xE8 or struct.unpack_from("<i", d, WAIT_CALL + 1)[0] != WAIT_OLD - (WAIT_CALL + 5): die("the call after the clock change is not where it should be")
        d[WAIT_AT:WAIT_AT + len(code)] = code; struct.pack_into("<i", d, WAIT_CALL + 1, WAIT_AT - (WAIT_CALL + 5))
        for nm, off in calls.items():             # as the driver's own calls of the same function
            info = next(x for x in (struct.unpack("<iI", r)[1] for r in keep) if name(x & 0xFFFFFF) == nm and x >> 24 == 0x2D)
            keep.append(struct.pack("<iI", WAIT_AT + off, info))
    # 5. state 3 (resumed): and dword [rbx+0x128],~1 / xor eax,eax / jmp STOP_DONE. The other sub-engine (MIDI, bit 1) keeps its mark
    if resume:
        if bytes(d[STOP_AT:STOP_AT + 13]) != STOP_OLD: die("stopAudioEngine is not as expected")
        if any(b != 0x90 for b in d[RESUME_AT:RESUME_AT + 14]): die("no room for the resume fix")
        d[RESUME_AT:RESUME_AT + 14] = bytes.fromhex("83a328010000fe31c0e9") + struct.pack("<i", STOP_DONE - (RESUME_AT + 14))
        d[STOP_AT:STOP_AT + 13] = bytes.fromhex("83f8030f84") + struct.pack("<i", RESUME_AT - (STOP_AT + 9)) + bytes.fromhex("31c0eb68")
    d[ext:ext + 8 * n] = b"".join(keep) + b"\0" * (8 * (n - len(keep)))
    struct.pack_into("<I", d, dys + 8 + 15 * 4, len(keep))

    # 2. the version inside the code (kmod_info: next, info version, id, name[64], version[64])
    k = next(U("<Q", symoff + 16 * i + 8)[0] for i in range(nsym) if name(i) == "_kmod_info")
    v = k + 8 + 4 + 4 + 64                            # __DATA: file offset = address in this file
    if bytes(d[v:v + 4]) != b"2.5\0": die("kmod_info version not found")
    if any(d[v + 4:v + 16]): die("no room for the version")
    ver = (WAIT_VERSION if wait else RESUME_VERSION if resume else VERSION).encode() + b"\0"; d[v:v + len(ver)] = ver

    # macOS 14 names, added at the end of the string table, which ends the file
    if modern:
        if stroff + strsize != len(d): die("the string table does not end the file")
        for i in range(nsym):
            if name(i) in MODERN:
                new = len(d) - stroff; d += MODERN[name(i)].encode() + b"\0"; struct.pack_into("<I", d, symoff + 16 * i, new)
        d += b"\0" * (-len(d) % 8); grow = len(d) - stroff - strsize
        struct.pack_into("<I", d, sym + 20, strsize + grow)
        vs, fo, fs = U("<Q", link + 32)[0], U("<Q", link + 40)[0], U("<Q", link + 48)[0]
        struct.pack_into("<Q", d, link + 32, vs + grow); struct.pack_into("<Q", d, link + 48, fs + grow)
    return bytes(d)


def main():
    a = [x for x in sys.argv[1:] if x not in ("--modern", "--wait-clock", "--without-resume-fix")]; wait = "--wait-clock" in sys.argv
    resume = not wait and "--without-resume-fix" not in sys.argv
    version = WAIT_VERSION if wait else RESUME_VERSION if resume else VERSION
    if len(a) != 2: sys.exit(__doc__)
    src, out = a; exe = "Contents/MacOS/M-AudioFireWireDICEU"
    if not out.endswith(".kext"): die("the output must end in .kext")
    if os.path.exists(out): shutil.rmtree(out)
    shutil.copytree(src, out, ignore=shutil.ignore_patterns("_CodeSignature", "._*", ".DS_Store"))
    p = os.path.join(out, exe)
    if "x86_64" not in subprocess.check_output(["lipo", "-info", p], text=True): die("no x86_64 code")
    subprocess.call(["lipo", "-thin", "x86_64", p, "-output", p], stderr=subprocess.DEVNULL)
    d = open(p, "rb").read()
    if hashlib.sha256(d).hexdigest() != INPUT_SHA: shutil.rmtree(out); die("this is not M-Audio's 2.5 driver")
    try: new = patch(d, "--modern" in sys.argv, wait, resume)
    except BaseException: shutil.rmtree(out); raise          # no half-made kext
    open(p, "wb").write(new)
    ip = os.path.join(out, "Contents/Info.plist"); i = plistlib.load(open(ip, "rb"))
    i["CFBundleVersion"] = i["CFBundleShortVersionString"] = version
    devs = i["IOKitPersonalities"]
    if {k: v["Model_ID"] for k, v in devs.items()} != UNITS: die("the units in Info.plist are not the expected two")
    for k, m in UNITS.items(): devs[k]["IOPropertyMatch"] = {"Model_ID": m}
    i["OSBundleLibraries"] = i.pop("OSBundleLibraries_x86_64")
    plistlib.dump(i, open(ip, "wb"))
    print(out, version, hashlib.sha256(open(p, "rb").read()).hexdigest())


main()
