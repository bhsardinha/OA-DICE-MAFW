# ProFire 2626: what each control does

A reference for owners and developers, Mac only. Sources:

- **Manual:** M-Audio's "ProFire 2626 User Guide", © 2008 Avid, 52 PDF pages; not included here. Cited as `man p.N` with the **printed** number (PDF page = N + 1).
- **Original software:** package 2.4.4. `Devices/ProFire 2626.plist` and `ProFire 2626 factory settings.plist` (the same names in the Agent and in the panel), and the decompiled Agent.
- **Unit:** what was read from the real 2626.

Rule: the manual says what the user sees; the original software is the specification. Where they disagree the software wins, and §9 lists it. Windows-only parts are left out.

## 1. Identity and power

- 26 streams to the computer and 26 back (man p.4). Up to 24-bit/192 kHz (man p.5).
- **External power only:** it cannot run from the bus (man p.9). 12 V, 3.5 A supply (man p.3).
- Two FireWire ports, one to the computer, the other for a further device. M-Audio advises a separate bus for other devices (man p.9).
- **Do not hot-plug:** connect FireWire before turning the unit on, and only connect or disconnect it with the unit off (man p.8, p.9).
- Power LED: steady with a valid clock, blinking when the clock is not locked (man p.8, p.25).

## 2. Inputs and outputs (man p.4 to p.9)

| Port | Count | Software sees | Notes |
|---|---|---|---|
| Combo jacks, rear | 8 | Analog in 1-8 | XLR goes to the preamp; 1/4" line bypasses it |
| Instrument, front | 2 | Analog in 1-2 | The Mic/Inst button picks XLR or instrument. The rear 1/4" line input is **summed** with it |
| Line out, TRS balanced | 8 | Analog out 1-8 | Up to 7.1 |
| Headphones, front | 2 | no channels of their own | **1 follows analog out 1/2, 2 follows analog out 3/4**; one level knob each |
| Optical A, in and out | 1 pair | ADAT A 1-8 | ADAT only |
| Optical B, in and out | 1 pair | ADAT B 1-8, or S/PDIF | S/PDIF on this port only |
| S/PDIF coaxial, breakout cable | 1 in, 1 out | S/PDIF 1-2 | |
| Word clock BNC, breakout cable | 1 in, 1 out | clock source | |
| MIDI DIN, breakout cable | 1 in, 1 out | 1 port, 16 channels | also MTC (man p.37) |

**Hardware only, no software control:** gain, 20 dB pad (pull the knob), phantom 1-4 and 5-8, signal/clip LEDs, Mic/Inst, headphone levels.

## 3. Channels by rate (Mac; man p.12 to p.14 and their diagrams)

| Rate | ADAT channels per port | Software returns | Aux sends |
|---|---|---|---|
| 44.1, 48 kHz | 8 | 26 | 7 |
| 88.2, 96 kHz (S/MUX II) | 4 | 18 (19-26 off) | 7 |
| 176.4, 192 kHz (S/MUX IV) | 2 | 14 (15-26 off) | **1** (man p.19) |

- Mac switches off the **last** returns; Windows switches off others. Only the Mac rule applies to us.
- Analog and S/PDIF counts do not change with the rate. Optical S/PDIF stops at 96 kHz (man p.26).
- The manual does not say how the streams are split. The unit has two in each direction at 44.1 kHz, 10 + 16 channels (read from the unit).

## 4. Signal flow (man p.10, p.11)

- Hardware inputs go to the computer, the DSP mixer and the router.
- Software returns go to the DSP mixer and the router.
- The router picks the source of each hardware output **pair**: a pair of hardware inputs, the mixer output, one of the 7 aux sends, or a pair of software returns.
- The mixer never changes what the computer records (man p.18).
- An input port switched off in the panel stops going to the computer, but the mixer, the router and the clock can still use it (man p.21).

## 5. The panel

Four tabs: Mixer, Router, Settings, About.

### 5.1 Mixer (man p.17 to p.19)

- 18 inputs, 16 outputs: a stereo main mix and up to 7 stereo aux sends.
- Per channel: source menu, fader, pan, aux knobs, solo, mute, name. Per pair: link. Master: two faders with mute.
- **Link** joins mute, solo, aux and fader. It does not join pan or source.
- Source: 26 inputs or 26 software returns. A source that is off is grey and italic in the menu, and the channel's arrow becomes an exclamation mark.
- Aux rows show and hide with + and -. **Hiding a row does not switch it off.** Each row has its own mute, independent of the channel mutes. Aux sends follow the channel's pan.
- Option-click on mute, solo or link changes all 18 channels.
- Double-click or Option-click on a fader or aux knob sets unity gain.
- Click on a channel number renames it, in the panel only.
- Meters above each channel and for the main mix. A click on a meter clears its peak and clip.

### 5.2 Router (man p.20 to p.22)

- **Output source routing:** 13 menus in the picture: analog out 1/2 to 7/8, ADAT A 1/2 to 7/8, ADAT B 1/2 to 7/8, S/PDIF coax. Sources that are off are grey and italic.
- **Active input ports:** analog 1-8, optical A, optical B, coax S/PDIF. At least one must stay on; the panel refuses to switch off the last.
- **Active software returns:** on the Mac, one menu with the number of returns, in steps of 2.
- **Input channel order:** drag the four blocks (Analog, Optical A, Optical B, S/PDIF Coax); the left one comes first in the computer. Not to be changed while an audio application is open.

### 5.3 Settings (man p.23 to p.31)

**Hosted mode**
- Sync source: Internal, ADAT A, ADAT B, coax S/PDIF, word clock.
- Sample rate. It may be locked while an application is using the unit (man p.25, p.49). A red warning under the menu says that an external clock is not locked.
- Optical port B: ADAT or S/PDIF.
- S/MUX mode: Auto, S/MUX II, S/MUX IV. It acts only when the sync source is ADAT A or B, and is grey otherwise (picture, man p.23).

**Master volume knob:** a box for each analog pair. **An unchecked pair plays at full level, whatever the knob says** (warning, man p.27).

**Mixer peak meters:** pre-fader or post-fader; peak hold off, 1 s, 3 s, infinite.

**Standalone mode:** §6.

### 5.4 About and menus (man p.32)

- About: panel, driver and unit versions, and web links.
- File: save and load every setting of the three tabs; Load Recent Settings (up to 10) with Clear Menu; Revert to Factory Settings.
- Help: web links.

## 6. Standalone mode (man p.28 to p.31)

- To enter it: power off, disconnect FireWire, power on (man p.28). So the unit keeps these settings by itself.
- They are separate from the hosted settings, **except the master volume knob boxes, which also apply here** (man p.31).
- **Sync source:** as in hosted mode (see §9).
- **Sample rate:** the rates when the source is Internal; "Auto" with S/PDIF or word clock; Auto, S/MUX II or S/MUX IV with ADAT.
- **Optical port B:** S/PDIF only at 44.1/48 kHz, either at 88.2/96, ADAT only at 176.4/192.
- **Converter mode:**

| Rate | Port B | A/D - D/A | A/D |
|---|---|---|---|
| 44.1, 48 | S/PDIF | Analog 1-8 to ADAT A; ADAT A to analog 1-8; coax and optical S/PDIF swapped | Analog 1-8 to analog 1-8 **and** ADAT A; coax and optical S/PDIF swapped |
| 88.2, 96 | ADAT | Analog 1-8 to ADAT A+B (4+4); ADAT A+B to analog 1-8 | Analog 1-8 to analog 1-8 and ADAT A+B |
| 88.2, 96 | S/PDIF | Analog 1-4 to ADAT A; ADAT A to analog 1-4; S/PDIF swapped | Analog 1-4 to analog 1-4 and ADAT A; S/PDIF swapped |
| 176.4, 192 | ADAT | Analog 1-4 to ADAT A+B (2+2); ADAT A+B to analog 1-4 | Analog 1-4 to analog 1-4 and ADAT A+B |

**In the registers** (application section, `+4`): `0x02` set is A/D, clear is A/D - D/A; `0x01` set is port B as S/PDIF. The Agent, ALSA and the manual's picture agree on the first. The factory setting is `0x03`.

## 7. Factory settings

The manual gives only parts. These are from `ProFire 2626 factory settings.plist`:

| Setting | Factory value |
|---|---|
| Mixer inputs 1-16 | Analog 1-8, ADAT A 1-8 |
| Mixer inputs 17/18 | Software return 1/2 (also man p.42) |
| Faders, master | 0 dB; master linked, panned hard left and right |
| Aux sends | -84 dB (the bottom of the scale), none muted, 2 rows shown |
| **Analog out 1/2** | **Mixer Out** |
| Analog out 3/4 to 7/8 | Software return 3/4 to 7/8 |
| ADAT A, ADAT B | Software return 9-16, 17-24 |
| S/PDIF coax out | Software return 25/26 |
| Routing pair 14 | Aux Send 1. This pair is the optical B S/PDIF output, used when port B is S/PDIF |
| Inputs, returns | all on, 26 |
| Input order | Analog, optical A, optical B, coax |
| Clock | Internal, 44.1 kHz, S/MUX Auto, port B ADAT |
| Master volume knob | analog out 1/2 only |
| Meters | pre-fader, 3 s |
| Standalone | Internal, 44.1 kHz, port B S/PDIF, converter mode A/D |

**Consequence:** with factory settings the computer reaches analog out 1/2 through the DSP mixer (returns 1/2 on inputs 17/18), not directly. The Agent sets the mixer as well as the router.

**Mixer source numbers** (order of `inputChannelSources`): 1-8 analog, 9-16 ADAT A, 17-24 ADAT B, 25-26 coax, 27-28 optical S/PDIF, 29-54 software returns. **Router pair numbers:** 1-4 analog, 5-8 ADAT A, 9-12 ADAT B, 13 coax, 14 optical S/PDIF, 15-27 software returns, 28-34 aux sends 1-7, 35 Mixer Out.

## 8. Typical uses

- **Cue mixes** (man p.40 to p.43): aux 1 to analog out 1/2 (headphone 1), aux 2 to analog out 3/4 (headphone 2), Mixer Out to analog out 5/6 (monitors), knob on 5/6 only.
- **Surround** (man p.44 to p.46): returns 1-6 straight to analog out 1-6, mixer not used, knob on three pairs, 6 active returns.
- **Knob as an effects send:** knob on the pair that feeds the effect (man p.8, p.27).
- **A saved file for each rate**, since the routing choices change with the rate (man p.13).
- Less bandwidth by switching off unused inputs and returns (man p.21, p.47). Useful when two interfaces share a bus.

## 9. Where the manual and the software disagree (the software wins)

1. **Standalone sync source:** the manual offers ADAT B (man p.28); the software's list has no Optical Port B. It fits the unit: port B is S/PDIF at the low rates.
2. **Output menus:** the picture shows 13; the software has a 14th pair for optical B as S/PDIF.
3. **Mixer sources:** the manual counts 52; the software has 54, with the optical S/PDIF pair.
4. **Names:** "ADAT A" and "Word Clock" in the manual are "Optical Port A" and "WordClock" in the software. Ours uses the software's.
5. **Aux sends 3-8** (man p.42): there are 7.
6. **Returns "from the Settings tab"** (man p.47): they are in the Router tab.
7. **Surround order:** the table puts centre and subwoofer on 3/4 and surround on 5/6 (man p.45); the text says the opposite (man p.46). Only an example.
8. **Where the panel is:** a pane in System Preferences (man p.17); in 2.4.4 it is an application, with a pane as well.

## 10. Where to look in the manual (printed pages)

Features 4-5, front panel 7-8, rear panel 9, signal flow 10-11, high rates 12-14, mixer 17-19, router 20-22, settings 23-28, standalone 28-31, About and menus 32, clocking 33-36, MIDI 37, connections 38-39, examples 40-46, troubleshooting 47-49.
