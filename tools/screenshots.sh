#!/bin/bash
# Makes the pictures of the panel in docs/images: the "Record and cue in the box" preset with example levels. Needs build/panel-tests (src/panel/build.sh --tests).
# It runs in a made-up home folder with an invented unit number, so nothing of the user's gets into a picture. It never touches the interface.
set -euo pipefail; cd "$(dirname "$0")/.."
W=$PWD/build/screenshots; S="$W/home/Library/Application Support/OpenAudio DICE MAFW"; F="$W/home/Library/Preferences/com.m-audio.profire2626.D6C0000123456.plist"
rm -rf "$W"; mkdir -p "$S" "$(dirname "$F")" "$W/out" docs/images
python3 - "$S/Units.plist" "$F" <<'P'
import datetime, plistlib, sys
preset = next(p for p in plistlib.load(open("src/panel/Presets.plist", "rb")) if p["name"] == "Record and cue in the box")
plistlib.dump(preset["settings"], open(sys.argv[2], "wb"))
# the matrix's picture: aux 1 to 3 to the DAW's inputs 17 to 22, Mixer Out to 23 and 24, DAW 1 and 2 back to 25 and 26
preset["settings"]["generalSettings"].update({f"openAudioInput{17 + i}": s for i, s in enumerate([55, 56, 57, 58, 59, 60, 69, 70, 29, 30])})
plistlib.dump(preset["settings"], open(sys.argv[2] + ".matrix", "wb"))
plistlib.dump({"D6C0000123456": {"firmware": "1.0.10", "name": "ProFire 2626", "read": datetime.datetime(2026, 12, 25)}}, open(sys.argv[1], "wb"))
P
shoot() { CFFIXED_USER_HOME="$W/home" "build/panel-tests/OA DICE MAFW.app/Contents/MacOS/OA DICE MAFW" -PanelZoom 1.15 -AgentPath "$PWD/build/agent/ProFire Agent.app" --settings "$F" --meters --shots "$W/$1"; }
mkdir "$W/matrix"; shoot out; mv "$F.matrix" "$F"; shoot matrix
for t in Mixer Router Settings About; do cp "$W/out/$t.png" "docs/images/panel-$(echo $t | tr A-Z a-z).png"; done
F="$W/home/Library/Preferences/com.m-audio.profire610.D6C0000123456.plist"; mkdir "$W/610"
python3 - "$F" <<'P'
import plistlib, sys
def mix(levels): return [{"levelL": v, "levelR": v} if v is not None else {} for v in levels]
plistlib.dump({"generalSettings": {"sampleRate": 48000}, "mixer12": {"channelPairs": mix([-6, -9, None, 0, -4, -8, None, None])}}, open(sys.argv[1], "wb"))
P
shoot 610; cp "$W/610/mixer12.png" docs/images/panel-610.png
cp "$W/matrix/Mixer-Enhanced.png" docs/images/panel-mixer-enhanced.png; cp "$W/matrix/Router-Enhanced.png" docs/images/panel-matrix.png
