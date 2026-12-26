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
plistlib.dump({"D6C0000123456": {"firmware": "1.0.10", "name": "ProFire 2626", "read": datetime.datetime(2026, 12, 25)}}, open(sys.argv[1], "wb"))
P
CFFIXED_USER_HOME="$W/home" "build/panel-tests/OA DICE MAFW.app/Contents/MacOS/OA DICE MAFW" --settings "$F" --meters --shots "$W/out"
for t in Mixer Router Settings About; do cp "$W/out/$t.png" "docs/images/panel-$(echo $t | tr A-Z a-z).png"; done
