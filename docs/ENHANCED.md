# The Enhanced panel

For the ProFire 2626. The control panel opens with the original's look. **Window › Panel Style › Enhanced**, also in the menu bar icon's menu, adds the router matrix and the mixer's source displays. Switch back at any time: your routes stay.

## The router matrix

<p align="center"><img src="images/panel-matrix.png" width="820" alt="The router matrix, DAW Inputs"></p>

Sources are rows, destinations are columns. A click connects; a click on a connection removes it. A destination has one source, a source can feed as many destinations as you like.

| View | Destinations | Sources |
|---|---|---|
| **Outputs** | the 28 outputs: analog, ADAT, S/PDIF | every input, DAW playback, aux sends, Mixer Out |
| **DAW Inputs** | the 26 channels your DAW records | the same |
| **Mixer Inputs** | the mixer's 18 channels | every input, DAW playback |

- **Mono** connects single channels. **Stereo** connects left and right with one click.
- Click a group's name to fold it. A dot shows that something inside is connected.
- The route under the pointer is written at the top right.
- What the sample rate or a switched-off port takes away is dimmed.

### Record an aux mix in the DAW

1. In the Mixer tab, make the mix with the knobs of an aux row.
2. In the Router tab choose **DAW Inputs** and **Stereo**.
3. Open **Aux Sends** and click where the aux meets a free pair of inputs, for example 17 and 18.
4. In the DAW, record from inputs 17 and 18.

The interface does the summing. The same aux can feed headphones at the same time.

### Record the mixer's output

The same steps with **Mixer Out**: what the mixer plays is recorded, with no cable from an output back to an input.

### Loopback

Connect **DAW Playback** to a DAW input to record what the computer plays. The panel asks first: a track that records or monitors that input must not play to the same output, or the sound feeds back.

### Save, load, reset

The button beside the route's name opens a menu:

- **Save Matrix** keeps the three views together under a name; it then stands at the top of the menu. Levels, ports and clock are not in it.
- **Load Matrix from File** also takes a preset, and uses only its routes.
- **Reset** brings back M-Audio's factory routing, for the view on screen or for all three.

Loading and resetting take effect at once. **Edit › Undo** brings the routing back.

## The mixer's source displays

<p align="center"><img src="images/panel-mixer-enhanced.png" width="820" alt="The mixer with source displays"></p>

Each channel shows its source on two lines. Click the display to choose another.

| Display | Source |
|---|---|
| ANLG 1 | Analog input 1 |
| ADAT A3 | ADAT port A, channel 3 |
| SPDIF CX L | S/PDIF coaxial, left |
| SPDIF OP R | S/PDIF optical, right |
| DAW 17 | DAW output 17 |
| --- | none |

A dimmed display means that the source is off at this sample rate or with these ports.

## Aux mixes

This works in both styles. Click the name of an aux row or the space between its knobs, or right-click anywhere on the row:

- **Copy Mix** and **Paste Mix:** the row's level for every channel, left and right, and its mute.
- **Duplicate Mix:** opens the next aux row with the same mix. The other rows keep their numbers, so their routes stay right.
- **Clear Mix:** turns every knob of the row all the way down.
