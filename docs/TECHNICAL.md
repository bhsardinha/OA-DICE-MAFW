# OA DICE MAFW: technical guide

Everything behind the [project page](../README.md): what each part does, what the installer does, building from source.

| Part | Source | Installed as |
|---|---|---|
| Driver 2.8.2 | [`src/kext-patch`](../src/kext-patch), applied to M-Audio's 2.5 | `/Library/Extensions/M-AudioFireWireDICE.kext` |
| ProFire Agent | [`src/agent`](../src/agent) | `/Library/Application Support/M-Audio/ProFire Agent.app`, started at login |
| Control panel | [`src/panel`](../src/panel), with M-Audio's nibs and images | `/Applications/OA DICE MAFW.app` |
| MIDI plug-in 2.1.3 | M-Audio's, unchanged | `/Library/Audio/MIDI Drivers/M-Audio FWMIDI DICE.plugin` |

Why it takes all of them to make a sound: [`ARCHITECTURE.md`](ARCHITECTURE.md).

## Driver

M-Audio's own driver with its faults corrected by a script: [`DRIVER.md`](DRIVER.md).

## ProFire Agent

A small 64-bit program without a window. It replaces M-Audio's 32-bit one and follows its behaviour.

- **Loads your settings** when the interface connects: routing for the three rate ranges, stream channels, volume knob, optical port, standalone settings, mixer. It uses the original's settings file, so an existing setup carries over.
- **Checks every two seconds** that the interface still has that routing, and loads it again if not.
- **Sends only what changed.** Moving a fader writes the mixer and nothing else.
- **Keeps sample rate, clock source and optical port mode in step** with Audio MIDI Setup and your DAW.
- **Names the channels** ("Input ADAT Port A 1").
- **Reads the meters** for the panel, 60 times a second, only while a mixer is on screen.
- **Cannot write firmware.** It asks for the version number; there is no code for more.

## Control panel

A 64-bit rebuild of the ProFire control panel 1.1.4. It opens the original's window files, so every control is where it was; the code behind them is new.

On the ProFire 2626:

- **Mixer:** 18 channels in pairs with fader, pan, mute, solo and link, up to 7 stereo aux sends, any input or software return as source, and the mixer output.
- **Router:** a source for every pair of outputs, active inputs and software returns, order of the inputs.
- **Settings:** sample rate, clock source, optical port B, volume knob, meters, standalone mode.

On the ProFire 610:

- **Five mixers,** one tab for each pair of outputs: analog in 1 to 4, S/PDIF in and software returns 1 to 10, with fader, pan, mute, solo and link. Up to 96 kHz every output plays its own mixer. From the factory each one has only its own pair of returns up, so playback goes one to one until you move a fader.
- **At 176.4 and 192 kHz** two mixers work, chosen in Settings. Their tabs stay lit; the other outputs play their returns directly.
- **Names:** double-click a mixer's tab. The channel names are shared by the five. **Edit › Copy** and **Paste** carry the channels of a whole mixer to another.
- **Window › Meters Only View** shows the levels alone.
- **Settings:** sample rate, clock source, active mixers, volume knob, standalone mode.
- **Standalone:** analog in 1 and 2 go to analog out 1 and 2 and to S/PDIF; S/PDIF in goes to analog out 3 and 4.

On both:

- **About:** interface, driver and firmware versions, questions and answers, update check, links.

New in this version:

- **Two interfaces:** with more than one connected, the Window menu chooses which one the panel shows. The Agent looks after both.
- **Router matrix** of the 2626 (Window › Panel Style › Enhanced): any source to any of the 28 outputs, the 26 DAW inputs and the 18 mixer inputs, in mono or stereo. The interface's own router does the work, so aux sends, Mixer Out and DAW playback reach the DAW's inputs without a cable. Matrices can be saved, loaded and reset.
- **Source displays** on the 2626's mixer channels, in the same style.
- **Aux mixes:** copy, paste, duplicate and clear a row.
- How to use these three: [`ENHANCED.md`](ENHANCED.md).
- **Presets:** six for common studio setups with the 2626, your own for each interface, and back to factory settings. Before loading, the panel says which outputs will play at full level and what else will change.
- **Menu bar icon,** with the most used controls. The panel can live in the menu bar or in the Dock.
- **Undo and redo,** 100 steps.
- **Trackpad and scroll wheel** on faders and knobs; hold Control for fine steps.
- **Size:** 115% by default, from 100 to 200% in **Window › Panel Size**. The panel opens again in the new size.

## Installer

- **It tries the driver first.** Before anything is removed it checks that the driver links on your macOS, and picks the edition. If it does not, the installer stops and nothing has changed.
- **It replaces M-Audio's ProFire software.** Settings and presets are never touched, by the uninstaller either.
- **Next to [OpenAudio BeBoB MAFW](https://github.com/bhsardinha/OA-BeBoB-MAFW):** the two leave each other's files alone. Use the newest version of both.

## Build from source

You need Xcode's command line tools and **your own copy of M-Audio's ProFire 2.4.4 installer**. None of it is in this repository. Expand its package to `originals/official-2.4.4/expanded`, which git ignores:

```
pkgutil --expand-full PACKAGE_FROM_THE_DISK_IMAGE originals/official-2.4.4/expanded
```

| To build | Command | Result, in `build/` |
|---|---|---|
| Everything, and the installer | `src/installer/build.sh` | `installer/OA-DICE-MAFW-<version>.pkg` and `.dmg` |
| Only the Agent, with its offline tests | `src/agent/build.sh` | `agent/ProFire Agent.app` |
| Only the panel | `src/panel/build.sh` | `panel/OA DICE MAFW.app` |

What comes out contains M-Audio's material, so it is not covered by this project's license.

`tools/` holds what was used to study the interface: `eapread` prints its router, mixer and clock and only reads, `ratechange` repeats a sample rate change, `makepresets.py` writes the presets and their routing guides, `screenshots.sh` takes the pictures of the panel, `emulate.sh` opens the panel with an interface made of memory, `panel-checks.sh` runs the panel's offline checks.

## References

The register meanings were checked against the [Linux ALSA project](https://github.com/alsa-project/snd-firewire-ctl-services) and FFADO. The analysis used [Ghidra](https://ghidra-sre.org).
