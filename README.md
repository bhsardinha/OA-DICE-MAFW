# OpenAudio DICE MAFW

**Your M-Audio ProFire 2626 or ProFire 610, back on your Mac. One download, macOS 10.13 to 15.**

Eight preamps, 26 channels in, 26 out and a mixer inside the box in the ProFire 2626; two preamps and five independent monitor mixers in the ProFire 610. They are still serious interfaces. Their Mac software stopped in 2014. This project picks it up from there: M-Audio's own driver, corrected, with the control panel and the background agent rebuilt in 64 bits.

<p align="center"><img src="docs/images/panel-mixer.png" width="820" alt="The control panel: mixer of the ProFire 2626"></p>

<p align="center"><a href="https://github.com/bhsardinha/OA-DICE-MAFW/releases/latest"><b>⬇ Download the latest version</b></a> · free, for Intel Macs</p>

## The router M-Audio never gave you

On the **ProFire 2626**, the original panel routes outputs, in stereo pairs, and stops there. The new **router matrix** opens the rest of the interface, **one mono channel at a time**:

- **Record your aux mixes.** Send any of the 7 stereo aux sends straight to your DAW's inputs: headphone mixes, submixes and stems, summed inside the interface.
- **Record the mixer itself.** Mixer Out goes to any pair of DAW inputs, with no cable from an output back to an input.
- **Loopback.** What one program plays, another can record: a browser, a call, a synth, your DAW's own master.
- **Any source to any place.** Analog, ADAT, S/PDIF, DAW playback, aux sends and Mixer Out, to all 28 outputs and all 26 DAW inputs. The mixer's 18 channels take any input or DAW channel.
- **Save your routings** and bring them back with two clicks.

<p align="center"><img src="docs/images/panel-matrix.png" width="820" alt="The router matrix: aux sends and Mixer Out going to DAW inputs"></p>

The mixer gets **amber displays** that name the source of every channel. It is all in **Window › Panel Style › Enhanced**; the panel opens in the original look, and you switch whenever you like. [How to use it](docs/ENHANCED.md).

<p align="center"><img src="docs/images/panel-mixer-enhanced.png" width="820" alt="The mixer with amber source displays"></p>

## Five mixers for the ProFire 610

The **ProFire 610** gets its whole panel back, in 64 bits: **one 16-channel mixer for each pair of outputs**, so every headphone and every pair of speakers has a mix of its own, with near-zero latency.

- **Name each mix.** Double-click its tab and call it Drums, Vocals or Control Room.
- **Copy a mix** from one tab and paste it into another.
- **Meters Only View** leaves just the levels on screen.
- **Every mixer in the menu bar:** a fader and a mute for each one, without opening the panel.
- **Up to 192 kHz:** choose which two mixers stay active above 96 kHz.

<p align="center"><img src="docs/images/panel-610.png" width="820" alt="The control panel of the ProFire 610: five mixers, one for each pair of outputs"></p>

## Where it comes from

The starting point is **M-Audio's ProFire 2.4.4**, the last official package. This is an unofficial mod of it, with four parts:

| Part | Origin | What we did |
|---|---|---|
| **Driver** | M-Audio's original | **Modified.** The same driver, corrected in the binary by a script that anyone can read and run again |
| **ProFire Agent** | Clone | **Rewritten in 64 bits.** The background program that loads your routing and mix into the interface |
| **Control panel** | Clone | **Rewritten in 64 bits**, on top of the original windows and artwork, so it looks and works the same |
| **MIDI plug-in** | M-Audio's original | **Unchanged** |
| **Presets, routing guides, menu bar icon, undo, installer** | New | Ours |

## What was fixed

- **Crash at startup and on unload.** The driver freed memory it had never reserved. All 87 places where it frees memory are now checked.
- **Silence after changing the sample rate.** The driver believed that its streams were still open, and did not open them again.
- **Blocked by macOS.** Apple refuses this driver up to version 2.6. The corrected one is 2.8.2.
- **Conflict with other M-Audio interfaces.** The driver now leaves the FireWire 1814, Audiophile, 410 and Ozonic to their own driver.
- **32-bit programs.** macOS 10.15 and later cannot run the original panel and Agent, and without the Agent the interface plays in silence. Both are now 64-bit.

How each one was found and corrected: [the driver, fault by fault](docs/DRIVER.md).

## What is new

- **The ProFire 610,** with its five mixers, settings and menus. With both interfaces connected, choose which one the panel shows in the Window menu.
- **Router matrix** for the 2626, mono, for outputs, DAW inputs and mixer inputs: aux sends and Mixer Out into your DAW, loopback, and matrices you can save.
- **Amber source displays** on every mixer channel of the 2626.
- **Copy, paste, duplicate and clear aux mixes:** click an aux row, and one headphone mix becomes the start of the next.
- **Six studio presets** for the 2626, at 48 kHz: mixing in the box, recording with headphone cues, and mixing or recording through outboard gear with 16 or 24 channels. Each has an [A4 routing guide](docs/routing/) to print. You can save and load your own, on both interfaces.
- **Menu bar icon:** mixer faders, mute for all outputs, sample rate and clock, and on the 2626 the source of every output.
- **Undo and redo,** trackpad and scroll wheel on every fader and knob, and a window that can be enlarged up to 200%.
- **Routing that stays.** The Agent keeps checking the interface, and loads your settings again whenever it loses them.
- **Side by side with [OpenAudio BeBoB MAFW](https://github.com/bhsardinha/OA-BeBoB-MAFW):** both drivers installed, both interfaces playing.

## The interfaces

| | **ProFire 2626** | **ProFire 610** |
|---|---|---|
| Channels | 26 in / 26 out at 44.1 and 48 kHz | 6 in / 10 out |
| Analog | 8 in with preamps, 8 out, 2 headphone outputs | 4 in, 2 of them with preamps, 8 out, 2 headphone outputs |
| Digital | 2 × ADAT, S/PDIF | S/PDIF |
| Internal mixer | 18 channels, up to 7 stereo aux sends | five mixers of 16 channels, one for each pair of outputs |
| Router | any source to each output and each DAW input, in mono or stereo | each pair of outputs plays its own mixer |

## Install

1. **Download** the disk image from the [latest release](https://github.com/bhsardinha/OA-DICE-MAFW/releases/latest).
2. **Disable System Integrity Protection:** start in Recovery mode and run `csrutil disable` in Terminal. The driver is an unsigned kernel extension, and macOS loads it only this way. It makes the whole Mac less protected.
3. **Run the installer:** Control-click it and choose Open; on macOS 15, double-click it, then System Settings › Privacy & Security › Open Anyway. It picks the right driver for your macOS and replaces M-Audio's old software; your settings stay. On macOS 11 and later, press **Allow** in System Settings › Privacy & Security.
4. **Restart**, and play.

To remove everything, run the Uninstall app from the disk image.

> **Connect the FireWire cable only with the Mac and the interface switched off.** Plugging it live can damage the ports, as M-Audio's manuals warn.

**You need** an Intel Mac with macOS 10.13 to 15, and FireWire or Apple's Thunderbolt-to-FireWire adapter.

## Screenshots

<table>
<tr>
<td align="center"><img src="docs/images/panel-router.png" width="400" alt="Router tab"><br><sub>Router, original style: a source for every pair of outputs</sub></td>
<td align="center"><img src="docs/images/panel-settings.png" width="400" alt="Settings tab"><br><sub>Settings: clock, volume knob, standalone mode</sub></td>
</tr>
<tr>
<td align="center" colspan="2"><img src="docs/images/panel-about.png" width="400" alt="About tab"><br><sub>About</sub></td>
</tr>
</table>

## More

- **[The Enhanced panel](docs/ENHANCED.md):** the matrix, recording aux mixes, loopback, step by step
- **[Technical guide](docs/TECHNICAL.md):** each part in detail, building from source
- **[How the parts work together](docs/ARCHITECTURE.md)** · **[The driver, fault by fault](docs/DRIVER.md)** · **[What each control of the 2626 does](docs/2626-manual-reference.md)**
- **Questions or a problem?** [Open an issue](https://github.com/bhsardinha/OA-DICE-MAFW/issues).

**Executed by Claude, Imagined and Supervised by Bernardo Sardinha.**

## License and ownership

Our own work is free for personal and non-profit use, under [PolyForm Noncommercial 1.0.0](LICENSE), without warranty. An independent project for owners of the ProFire 2626 and ProFire 610, not affiliated with or endorsed by M-Audio, inMusic, Avid or Apple. The original M-Audio software, firmware and images belong to M-Audio / inMusic Brands and their licensors, and **none of their files are in this repository**; the pictures of the panel show their artwork. See [`NOTICE.md`](NOTICE.md). Part of the [OpenAudio project](https://bhsardinha.github.io/openaudio/).
