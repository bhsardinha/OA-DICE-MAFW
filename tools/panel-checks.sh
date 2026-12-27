#!/bin/bash
# All of the panel's offline checks, four at a time, each in a made-up home folder. It opens windows that are nearly transparent: ask before running it.
# Needs src/panel/build.sh --tests and src/agent/build.sh. With the app of an older version as argument it also compares the 2626's pictures, dot by dot.
set -uo pipefail; cd "$(dirname "$0")/.."
W=$PWD/build/panel-checks; APP="$PWD/build/panel-tests/OA DICE MAFW.app/Contents/MacOS/OA DICE MAFW"; OLD=${1:+$(cd "$(dirname "$1")" && pwd)/$(basename "$1")/Contents/MacOS/OA DICE MAFW}
rm -rf "$W"; mkdir -p "$W"
run() { local h="$W/$1"; shift; mkdir -p "$h/Library/Preferences" "$h/Library/Application Support/OpenAudio DICE MAFW"; CFFIXED_USER_HOME="$h" perl -e 'alarm 60; exec @ARGV' "$@" > "$h/log" 2>&1; echo "$(basename "$h"): exit $?, $(grep -cE 'xception' "$h/log") exceptions, $(grep -E 'checks' "$h/log" | tail -1)"; grep -E "WRONG" "$h/log"; }
settings() {      # home, model, rate, meters only
  mkdir -p "$W/$1/Library/Preferences"; python3 - "$W/$1/Library/Preferences/com.m-audio.profire$2.D6C0000123456.plist" $3 $4 <<'P'
import plistlib, sys
plistlib.dump({"generalSettings": {"sampleRate": int(sys.argv[2]), "metersOnlyView": int(sys.argv[3])}}, open(sys.argv[1], "wb"))
P
}
shoot() { mkdir -p "$W/$1/out"; settings "$1" $3 $4 $5; run "$1" "$2" -PanelZoom $6 --settings "$W/$1/Library/Preferences/com.m-audio.profire$3.D6C0000123456.plist" --meters --shots "$W/$1/out"; }
way() {           # the panel writes, the test Agent loads, the emulated unit's registers are compared
  local h="$W/way-610" f; mkdir -p "$h/Library/Preferences"; CFFIXED_USER_HOME="$h" build/agent-tests/agent --emulate 610 "$h/memory" > "$h/agent.log" 2>&1 & local a=$!; sleep 1
  f="$h/Library/Preferences/com.m-audio.profire610.D6C0610000001.plist"; run way-610 "$APP" -PanelZoom 1 --settings "$f" --test-610 "$h/memory"; kill $a; wait $a 2>/dev/null
}
slot() { while [ "$(jobs -rp | wc -l)" -ge 4 ]; do sleep 0.1; done; }
way & for t in router presets status store mixer visors; do slot; run $t "$APP" --test-$t & done; slot; run 610 "$APP" --610 --test-610 &
for z in 1 1.15; do
  slot; shoot "new-2626-$z" "$APP" 2626 48000 0 $z & if [ -n "$OLD" ]; then slot; shoot "old-2626-$z" "$OLD" 2626 48000 0 $z & fi
  for r in 48000 192000; do slot; shoot "610-$r-$z" "$APP" 610 $r 0 $z & done
done
slot; shoot "610-meters-1" "$APP" 610 48000 1 1 & slot; shoot "610-meters-1.15" "$APP" 610 48000 1 1.15 & wait
[ -z "$OLD" ] || for z in 1 1.15; do for p in "$W/old-2626-$z/out/"*.png; do [ -f "$p" ] || { echo "NO PICTURES: $z"; continue; }; cmp -s "$p" "$W/new-2626-$z/out/$(basename "$p")" && echo "same: $z $(basename "$p")" || echo "DIFFERENT: $z $(basename "$p")"; done; done
