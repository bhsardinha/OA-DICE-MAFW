#!/usr/bin/env python3
"""The factory presets of the panel and their A4 routing guides, from one description, so that a drawing cannot disagree with a routing.
Writes src/panel/Presets.plist and docs/routing/*.pdf (needs rsvg-convert). Everything is for 24-bit / 48 kHz.
Router pairs: 1-4 analog in, 5-8 ADAT A, 9-12 ADAT B, 13 coax, 15-27 computer 1/2 to 25/26, 28-34 aux 1-7, 35 Mixer Out, 0 not assigned."""
import os, plistlib, subprocess, sys, textwrap
from xml.sax.saxutils import escape
os.chdir(os.path.join(os.path.dirname(os.path.abspath(__file__)), ".."))
MIX, AUX, DAW = 35, 28, 15

def general(outs, coax, inputs, returns, knob):
    g = {"outputRoutingPair%d" % (i + 1): p for i, p in enumerate(outs)}; g["outputRoutingPair13"] = coax
    g.update(syncSource=12, sampleRate=48000, SMUXMode=0, opticalPortBMode=0, activeSoftwareReturns=returns, inputChannelOrdering=[0, 1, 2, 3])
    for key, letter in (("Analog", "n"), ("OpticalPortA", "A"), ("OpticalPortB", "B"), ("CoaxSPDIF", "s")): g["activeInputs" + key] = int(letter in inputs)
    for i, k in enumerate(("1_2", "3_4", "5_6", "7_8")): g["masterVolumeKnobAnalogOut" + k] = int(i + 1 in knob)
    return g

def cue_mixer():
    def pair(names, src, level, aux, pan, link, mute=0):
        p = {"link": link}
        for i, s in enumerate("LR"):
            p.update({"label" + s: names[i], "mixerSource" + s: src + i, "level" + s: float(level), "pan" + s: pan[i], "mute" + s: mute, "solo" + s: 0})
            for a in range(1, 8): p["aux%d%s" % (a, s)] = aux if a <= 3 else -84
        return p
    c, hard = (0, 0), (-127, 127)
    pairs = [pair(("In %d" % n, "In %d" % (n + 1)), n, -6, -6, c, 0) for n in (1, 3, 5, 7)]
    pairs += [pair(("A %d" % n, "A %d" % (n + 1)), 8 + n, -6, -6, c, 0) for n in (1, 3, 5)]
    pairs += [pair(("Clk L", "Clk R"), 31, 0, -12, hard, 1, mute=1), pair(("DAW L", "DAW R"), 29, 0, 0, hard, 1)]
    return pairs

A, O, S, H = "analog", "optical", "spdif", "phones"
# left rows: port, ports as in general(), cable kind, connector, box next to the unit, far box. Right rows: port, output pairs, the same.
HP = [("Headphones 1", "copy of Analog Out 1/2", H), ("Headphones 2", "copy of Analog Out 3/4", H)]
direct = list(range(DAW, DAW + 12))
P = [
 dict(name="Mix in the box", file="1 Mix in the box", what="The DAW does the whole mix. Monitors, two headphones and two stereo hardware inserts.",
  g=general([DAW, DAW, 17, 18] + direct[4:], DAW, "nABs", 26, (1, 2)),
  left=[("Analog In 1-4", "n", 0, 4, A, "XLR or TRS", None, "Mics, instruments, line"), ("Analog In 5-6", "n", 4, 2, A, "TRS", None, "Hardware insert 1: output"), ("Analog In 7-8", "n", 6, 2, A, "TRS", None, "Hardware insert 2: output"),
        ("Optical In A + B", "AB", 0, 16, O, "ADAT", None, "Optional ADAT preamps"), ("S/PDIF Coax In", "s", 0, 2, S, "RCA", None, "Optional digital source")],
  right=[("Analog Out 1/2", [1], A, "TRS", None, "Main monitors"), ("Headphones 1", 1, H, "", None, "Headphones"), ("Analog Out 3/4", [2], A, "TRS", None, "Second monitors (optional)"), ("Headphones 2", 2, H, "", None, "Headphones"),
         ("Analog Out 5/6", [3], A, "TRS", None, "Hardware insert 1: input"), ("Analog Out 7/8", [4], A, "TRS", None, "Hardware insert 2: input"), ("Optical Out A + B", list(range(5, 13)), O, "ADAT", None, "Optional ADAT gear"), ("S/PDIF Coax Out", [13], S, "RCA", None, "Optional 2-track recorder")],
  notes=[["Send the mix to outputs 1-2.", "Insert 1: output 5-6, input 5-6. Insert 2: output 7-8, input 7-8. Let the DAW measure the delay of each insert.", "Outputs 9-24 go to the optical ports."],
         ["The volume knob controls Analog Out 1/2 and 3/4. It does not touch 5/6 and 7/8, so insert levels stay put.", "Clock: Internal, 48 kHz. ADAT gear must follow the 2626."],
         ["Both headphones hear the same mix as the monitors, each with its own level knob.", "For another mix on Headphones 2, give Analog Out 3/4 another source in the Router tab."]]),
 dict(name="Record and cue in the box", file="2 Record and cue in the box", what="Record through the 2626 and listen through its own mixer, without the DAW's delay. Three separate cue mixes.",
  g=general([AUX, AUX + 1, MIX, AUX + 2] + direct[4:], MIX, "nABs", 26, (3,)), mixer=cue_mixer(), aux=3,
  left=[("Analog In 1-8", "n", 0, 8, A, "XLR or TRS", None, "Mics, instruments, line"), ("Optical In A", "A", 0, 8, O, "ADAT", "8-ch mic preamp, ADAT", "More mics (optional)"), ("Optical In B", "B", 0, 8, O, "ADAT", "8-ch mic preamp, ADAT", "More mics (optional)"), ("S/PDIF Coax In", "s", 0, 2, S, "RCA", None, "Optional digital source")],
  right=[("Analog Out 1/2", [1], A, "TRS", None, "Free: same as phones 1"), ("Headphones 1", 1, H, "", None, "Musician 1"), ("Analog Out 3/4", [2], A, "TRS", None, "Free: same as phones 2"), ("Headphones 2", 2, H, "", None, "Musician 2"),
         ("Analog Out 5/6", [3], A, "TRS", None, "Control room monitors"), ("Analog Out 7/8", [4], A, "TRS", "Headphone amplifier", "Musicians 3 and more"), ("Optical Out A + B", list(range(5, 13)), O, "ADAT", None, "Preamps: clock (and DAW 9-24)"), ("S/PDIF Coax Out", [13], S, "RCA", None, "Optional 2-track recorder")],
  notes=[["Send the mix to outputs 1-2 and the click to outputs 3-4.", "Switch off the DAW's own input monitoring, or every input is heard twice.", "The 2626's mixer never changes what is recorded."],
         ["Monitors move to Analog Out 5/6: the only pair on the volume knob.", "Mixer tab: aux 1, 2 and 3 are the three cue mixes; the faders are the control room. The click is in the cues only.", "In the mixer: Analog 1-8 and ADAT A 1-6. A 7-8 and B are recorded but not in the cues.", "Optical preamps follow the 2626's clock through its Optical Out."],
         ["Headphones 1 hears aux 1 and Headphones 2 hears aux 2.", "To give one the control room mix, set Analog Out 1/2 or 3/4 to Mixer Out in the Router tab."]]),
]
def outbox(kind, n):
    big = n == 24; mixing = kind == "Mix"; conv = "8-ch D/A converter " if mixing else "8-ch A/D + D/A unit "; desk = "Console / summing" if mixing else "Console: tape returns"
    outs = direct[:4] + direct[4:8] + (direct[8:12] if big else [0] * 4)
    right = [("Analog Out 1-8", [1, 2, 3, 4], A, "8 x TRS", None, desk + ": 1-8" if mixing else desk + " 1-8"), ("Optical Out A", [5, 6, 7, 8], O, "ADAT", conv + ("A" if big else ""), (desk + ": 9-16") if mixing else desk + " 9-16")]
    if big: right.append(("Optical Out B", [9, 10, 11, 12], O, "ADAT", conv + "B", (desk + ": 17-24") if mixing else desk + " 17-24"))
    right += [("Headphones 1", 1, H, "", None, "Hears channels 1/2 only"), ("Headphones 2", 2, H, "", None, "Hears channels 3/4 only")]
    if mixing: left = [("Analog In 1-2", "n", 0, 2, A, "2 x TRS", None, "Console: main mix output"), ("Analog In 3-8", "n", 2, 6, A, "6 x TRS", None, "Free: subgroups, effects"), ("S/PDIF Coax In", "s", 0, 2, S, "RCA", None, "Optional mastering A/D")]
    else:
        src = "Console: direct outs "; left = [("Analog In 1-8", "n", 0, 8, A, "8 x TRS", None, src + "1-8"), ("Optical In A", "A", 0, 8, O, "ADAT", conv + ("A" if big else ""), src + "9-16")]
        if big: left.append(("Optical In B", "B", 0, 8, O, "ADAT", conv + "B", src + "17-24"))
    two = "Two 8-channel converters" if big else "One 8-channel converter"
    if mixing: n1 = ["Outputs 1-%d go one to one to console channels 1-%d. Keep every DAW fader where the console expects it, usually 0 dB." % (n, n), "Record the finished mix from inputs 1-2 on a stereo track. Do not monitor that track, or it feeds back.", "The Mac's alert sounds would come out on channels 1-2: send them elsewhere."]
    else: n1 = ["Inputs 1-%d record console channels 1-%d." % (n, n), "Outputs 1-%d play them back to the tape returns, one to one." % n, "Switch off the DAW's input monitoring: listen through the console, without delay."]
    n2 = ["All analog outputs play at full level: the volume knob is off. Set the level at the console.", two + (" with line outputs." if mixing else " with line inputs and outputs."), "Clock: the 2626 is the master, Internal, 48 kHz. " + ("The converter takes its clock from the optical cable." if mixing else "The optical cable from the 2626 to the converter carries the clock too: connect it, and set the converter to ADAT sync.")]
    if big: n2.append("24 channels need 44.1 or 48 kHz. At 96 kHz each optical port has only 4.")
    n3 = ["Listen on the console's monitor and headphone outputs.", "The 2626's headphones copy Analog Out 1/2 and 3/4, which feed the console here.", "To hear something else on them, change those pairs in the Router tab. The console loses the pair."]
    return dict(name="%s outside the box, %d channels" % (kind, n), file="%d %s outside the box %d" % ({("Mix", 16): 3, ("Mix", 24): 4, ("Record", 16): 5, ("Record", 24): 6}[(kind, n)], kind, n),
        what=("The 2626 as a %d-channel D/A converter for a console or a summing mixer, with the mix coming back to be recorded." if mixing else "The 2626 as a %d-channel A/D and D/A converter between a console and the DAW.") % n,
        g=general(outs, 0, "ns" if mixing else "nAB" if big else "nA", n, ()), left=left, right=right, notes=[n1, n2, n3])
P += [outbox("Mix", 16), outbox("Mix", 24), outbox("Record", 16), outbox("Record", 24)]

# ---- the drawing
COLOR = {A: "#c2570c", O: "#0f766e", S: "#7c3aed", H: "#475569"}; NAMES = {A: "Analog", O: "Optical (ADAT)", S: "S/PDIF coax", H: "Headphones"}
def source(g, pairs):
    v = [g["outputRoutingPair%d" % p] for p in pairs]
    if v[0] == MIX: return "Mixer Out"
    if AUX <= v[0] < MIX: return "Aux %d: cue %d" % (v[0] - AUX + 1, v[0] - AUX + 1)
    assert all(b - a == 1 for a, b in zip(v, v[1:])) and v[0] >= DAW, v
    return "from DAW %d-%d" % (2 * (v[0] - DAW) + 1, 2 * (v[-1] - DAW) + 2)
def input_starts(g):
    n, at = 1, {}
    for key, letter, count in (("Analog", "n", 8), ("OpticalPortA", "A", 8), ("OpticalPortB", "B", 8), ("CoaxSPDIF", "s", 2)):
        if g["activeInputs" + key]: at[letter] = n; n += count
    return at, n - 1
def text(x, y, s, size=11.5, weight=400, fill="#1e293b", anchor="start"): return '<text x="%g" y="%g" font-size="%g" font-weight="%d" fill="%s" text-anchor="%s">%s</text>' % (x, y, size, weight, fill, anchor, escape(s))
def box(x, y, w, h, fill, stroke, dash=""): return '<rect x="%g" y="%g" width="%g" height="%g" rx="6" fill="%s" stroke="%s" stroke-width="1.2"%s/>' % (x, y, w, h, fill, stroke, ' stroke-dasharray="4 3"' if dash else "")
def centered(x, y, w, h, s, size=12, weight=600):
    lines = textwrap.wrap(s, int((w - 12) / (size * 0.53))); top = y + h / 2 - (len(lines) - 1) * size * 0.6 + size * 0.35
    return "".join(text(x + w / 2, top + i * size * 1.2, l, size, weight, anchor="middle") for i, l in enumerate(lines))
def arrow(x1, x2, y, c): return '<path d="M%g %gH%g" stroke="%s" stroke-width="2.4" fill="none"/><path d="M%g %gl-9 -5v10z" fill="%s"/>' % (x1, y, x2 - 7, c, x2, y, c)

def draw(p):
    g = p["g"]; o = []; starts, inputs = input_starts(g); top, height = 196, 400
    shown = [q for r in p["right"] if isinstance(r[1], list) for q in r[1]]; used = [q for q in range(1, 14) if g["outputRoutingPair%d" % q]]
    assert sorted(shown) == used, (p["name"], shown, used); assert set("".join(r[1] for r in p["left"])) == set(starts), p["name"]
    o.append(text(36, 50, p["name"], 27, 700)); o.append(text(36, 76, p["what"], 13.5, 400, "#475569"))
    o.append(text(1152, 48, "24-bit / 48 kHz", 17, 700, anchor="end")); o.append(text(1152, 70, "ProFire 2626  ·  %d in, %d out in the DAW" % (inputs, g["activeSoftwareReturns"]), 12.5, 400, "#475569", "end"))
    o.append('<path d="M36 92H1152" stroke="#cbd5e1"/>')
    o.append(box(494, 106, 200, 40, "#e0f2fe", "#0369a1")); o.append(centered(494, 106, 200, 40, "Mac with the DAW", 14, 700)); o.append('<path d="M594 146V166" stroke="#0369a1" stroke-width="4"/>'); o.append(text(604, 161, "FireWire", 11, 400, "#0369a1"))
    o.append('<rect x="424" y="166" width="340" height="%g" rx="12" fill="#f8fafc" stroke="#334155" stroke-width="2"/>' % (top - 166 + height + 6)); o.append(text(594, 186, "ProFire 2626", 14, 700, anchor="middle"))
    def side(rows, right):
        n = len(rows); step = min(height / n, 92); start = top + (height - step * n) / 2; y = [start + i * step for i in range(n)]; h = min(step - 8, 62); mid = [v + step / 2 for v in y]
        cx, cw = (600, 158) if right else (430, 158); near = (806, 146) if right else (236, 146); far = (992, 160) if right else (36, 160)
        for i, r in enumerate(rows):
            if right:
                port, pairs, kind, plug, via, end = r; second = "copy of Analog Out %d/%d" % (2 * pairs - 1, 2 * pairs) if kind == H else source(g, pairs)
            else:
                port, letters, first, count, kind, plug, via, end = r; a = starts[letters[0]] + first; second = "to DAW %d-%d" % (a, a + count - 1)
            c = COLOR[kind]; o.append(box(cx, mid[i] - h / 2, cw, h, "#ffffff", c)); base = mid[i] - 3
            o.append(text(cx + 9, base, port, 12.5, 700, c)); o.append(text(cx + 9, base + 15, second, 11.5)); o.append(text(cx + cw - 8, base, plug, 10, 400, "#64748b", "end"))
            edge = near if via else far
            if right:
                o.append(arrow(cx + cw, edge[0], mid[i], c))
                if via: o.append(arrow(near[0] + near[1], far[0], mid[i], COLOR[A]))
            else:
                o.append(arrow(edge[0] + edge[1], cx, mid[i], c))
                if via: o.append(arrow(far[0] + far[1], near[0], mid[i], COLOR[A]))
            if via: o.append(box(near[0], mid[i] - h / 2, near[1], h, "#ccfbf1" if kind == O else "#ffedd5", c)); o.append(centered(near[0], mid[i] - h / 2, near[1], h, via, 11.5))
            o.append(box(far[0], mid[i] - h / 2, far[1], h, "#ffffff" if kind == H or "ptional" in end or end.startswith("Free") else "#f1f5f9", "#64748b", "ptional" in end or end.startswith("Free"))); o.append(centered(far[0], mid[i] - h / 2, far[1], h, end, 11.5))
    o.append(text(36, 128, "SOURCES", 12, 700, "#64748b")); o.append(text(1152, 128, "DESTINATIONS", 12, 700, "#64748b", "end")); side(p["left"], False); side(p["right"], True)
    x = 36
    kinds = [r[4] for r in p["left"]] + [r[2] for r in p["right"]]
    for k in [k for k in (A, O, S, H) if k in kinds]: o.append('<path d="M%g 621h22" stroke="%s" stroke-width="4"/>' % (x, COLOR[k])); o.append(text(x + 28, 625, NAMES[k], 11)); x += 46 + 6.4 * len(NAMES[k])
    if any("ptional" in r[-1] or r[-1].startswith("Free") for r in p["left"] + p["right"]): o.append(box(x + 6, 614, 24, 14, "#ffffff", "#64748b", "y")); o.append(text(x + 38, 625, "optional", 11))
    for i, (title, lines) in enumerate(zip(("In the DAW", "Levels, clock and cables", "Headphones"), p["notes"])):
        cx = 36 + i * 380; y = 660; o.append(text(cx, y, title, 14, 700)); y += 19
        for l in lines:
            for j, w in enumerate(textwrap.wrap(l, 61)): o.append(text(cx + 12, y, w, 11.5)); (o.append(text(cx, y, "•", 11.5)) if not j else None); y += 14.5
            y += 3
        assert y < 822, (p["name"], title, y)
    o.append(text(36, 828, "OpenAudio DICE MAFW. Load this routing from the panel: Presets, %s. Turn the monitors down first." % p["name"], 10, 400, "#64748b"))
    return '<svg xmlns="http://www.w3.org/2000/svg" width="297mm" height="210mm" viewBox="0 0 1188 840" font-family="Arial, Helvetica, sans-serif"><rect width="1188" height="840" fill="#ffffff"/>%s</svg>' % "".join(o)

out = []
for p in P:
    s = {"generalSettings": dict(p["g"])}
    if "mixer" in p:
        s["generalSettings"].update({"auxRowCount": p["aux"]}, **{"auxMute%d" % a: 0 for a in range(1, 8)}); s["channelPairs"] = p["mixer"]; s["masterMixPair"] = {"levelL": 0.0, "levelR": 0.0, "muteL": 0, "muteR": 0, "link": 1}
    out.append({"name": p["name"], "summary": p["what"], "guide": p["file"] + ".pdf", "settings": s})
    for ext in ("svg", "pdf", "png"):
        if ext == "svg" : svg = draw(p).encode(); continue
        if ext == "png" and len(sys.argv) < 2: continue
        target = os.path.join(sys.argv[1] if ext == "png" else "docs/routing", p["file"] + "." + ext)
        subprocess.run(["rsvg-convert", "-f", ext, "-o", target] + (["-w", "1500"] if ext == "png" else []), input=svg, check=True)
with open("src/panel/Presets.plist", "wb") as f: plistlib.dump(out, f)
print("%d presets and guides" % len(out))
