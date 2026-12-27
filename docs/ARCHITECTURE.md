# How the parts work together

Why the ProFire needs a driver, an Agent and a panel, what each one does, and who depends on whom. Written for owners and developers.

## The problem: the box has a mind of its own

A simple audio interface plays what the driver sends it. The ProFire 2626 does not: between the FireWire cable and its outputs there is a **router** (which source goes to which output) and an 18-channel **mixer**, both inside the box.

The 2626 also works without a computer, as a converter. For that it has a **standalone routing**: analog inputs to ADAT, ADAT to analog outputs. The computer has no place in it.

The ProFire 610 is built the same way, with **five mixers** of 16 channels: up to 96 kHz each pair of outputs plays its own. Its standalone routing takes analog inputs 1 and 2 to analog outputs 1 and 2 and to S/PDIF, and S/PDIF to analog outputs 3 and 4. What follows holds for both.

After power-on the box uses the standalone routing. The driver loads a routing for the computer, but the box replaces it with the standalone one again. The result: the audio arrives at the box, the box reports both streams as received, and every output is silent. Loading the router once more gives sound immediately.

So something on the Mac has to watch the box and load the routing whenever it is lost. That is the Agent.

## The parts

```mermaid
flowchart TB
    subgraph audio["The sound"]
        apps["DAW, browser, player"]
        core["CoreAudio"]
        kext["<b>DICE driver 2.8.2</b><br/>kernel extension"]
        fw["Apple's FireWire drivers"]
    end
    subgraph settings["Where the sound goes"]
        panel["<b>Control panel</b><br/>OA DICE MAFW.app"]
        file[("Settings file<br/>one per interface")]
        agent["<b>ProFire Agent</b><br/>started by launchd at login"]
    end
    subgraph box["ProFire 2626"]
        streams["Audio streams"]
        router["Router and mixer"]
        jacks["Analog, ADAT, S/PDIF"]
    end
    apps <--> core
    core <--> kext
    kext <==> fw
    fw <==> streams
    streams <==> router
    router <==> jacks
    panel <-->|"changes"| file
    file <--> agent
    agent <-->|"sample rate, clock"| core
    agent -->|"channel layout, names"| kext
    agent ==>|"routing, mixer, knob,<br/>standalone settings"| router
    agent -->|"meters"| panel
```

Thick lines carry audio or the routing that audio needs.

| Part | Runs | Job | Needs |
|---|---|---|---|
| **Driver** (kernel extension) | while the interface is connected | Finds the box, makes it a CoreAudio device, moves the audio, MIDI and clock | Apple's FireWire drivers; System Integrity Protection off |
| **ProFire Agent** | from login on | Loads the settings into the box and loads them again when they are lost; keeps the sample rate and the clock in step | the driver, the settings file (or the factory settings) |
| **Control panel** | when you open it | Shows and edits the settings | the settings file; the Agent, for changes to be heard and for the meters |
| **Settings file** | | Remembers everything the panel can set | |

The Agent reaches the router and the mixer **directly over FireWire**; the original panel does too, ours leaves it to the Agent. The driver offers no function for that: its "get" request returns an error in this version. That is why correcting the driver alone does not bring the sound back.

## From power-on to sound

```mermaid
sequenceDiagram
    participant B as ProFire 2626
    participant K as Driver
    participant A as ProFire Agent
    participant C as CoreAudio
    B->>K: appears on the FireWire bus
    K->>B: checks the model, sets it up, loads a first routing
    K->>C: here is a 26 x 26 device
    B-->>B: returns to its standalone routing
    Note over B,C: Listed and playing, but silent
    A->>A: reads the settings file
    A->>K: channel layout: 16 + 10 streams
    A->>B: routing for the three rate ranges
    A->>B: volume knob, optical port, standalone, mixer
    Note over B,C: Sound
    loop every 2 seconds
        A->>B: is this still my routing?
        B-->>A: if not, it is loaded again
    end
```

*When exactly the box goes back to standalone is inferred from readings, not proven.*

The Agent opens its FireWire connection only for each access and closes it properly. A program that ends with an open connection makes macOS reset the whole bus.

## Who may change what

| | Driver | Agent | Panel |
|---|---|---|---|
| Audio streams and clock | writes | asks for a rate or a source, through CoreAudio | through the settings |
| Router, mixer, knob, standalone settings | a first routing only | writes | through the settings file and the Agent |
| Settings file | | reads it, and saves rate and clock changes made elsewhere | reads and changes it |
| Firmware | no trace of firmware code found in it | reads the version, never writes | never |

**Only the Agent writes to the box.** Our panel changes the settings file and says so; the Agent loads what is different. Either one may change the file, so each writes only its own changes over what the file says at that moment, under a lock. The original pair took turns instead: while M-Audio's panel was open its Agent did nothing. Our Agent still does that for the original panel.

## What if a part is missing

- **No driver:** no device. The Agent has nothing to do.
- **No Agent:** the device is there, playback runs, and nothing is heard. This is what happens when M-Audio's 32-bit Agent meets macOS 10.15 or later.
- **No panel:** everything plays with the saved or the factory settings. They just cannot be edited.
- **No settings file:** the Agent loads the factory settings: software returns 1 and 2 on analog outputs 1 and 2.
- **Firmware:** already in the box. Unlike the FireWire 1814, the 2626 needs no upload at power-on.

## Original and replacement

| | M-Audio 2.4.4 | Runs on | This project | Method |
|---|---|---|---|---|
| Driver | 2.5 and 2.6, 32 and 64-bit | on Apple's exclude list; crashes next to other M-Audio interfaces | 2.8.2, 64-bit | M-Audio's file, corrected by a script ([`DRIVER.md`](DRIVER.md)) |
| Agent | 32-bit | up to 10.14 | 64-bit | written again after the original's behaviour |
| Panel | 1.1.4, 32-bit | up to 10.14 | 64-bit | new code that opens the original's window files, taken from the owner's copy |
| MIDI plug-in | 2.1.3, 32 and 64-bit | | the original, unchanged | |

## Next to the BeBoB driver

macOS offers every M-Audio FireWire interface to both drivers, because its matching looks only at the maker. Each driver has to refuse the other's interfaces.

```mermaid
flowchart LR
    bus["FireWire bus"] --> q{"Which model?"}
    q -->|"ProFire 2626"| dice["DICE driver 2.8.2<br/>this project"]
    q -->|"FW 1814, Audiophile,<br/>410, Ozonic"| bebob["OpenAudio<br/>BeBoB MAFW"]
    dice --> core["CoreAudio"]
    bebob --> core
```

M-Audio's driver crashed the Mac in the moment of refusing. Since the 2.8 it does not. A FireWire 1814 and a ProFire 2626 have played at the same time, each with its own driver.
