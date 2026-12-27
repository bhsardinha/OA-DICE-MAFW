#!/bin/bash
# tools/emulate.sh [610|2626]: the panel with an interface made of memory, to look at and play with. No sound; the levels are invented.
# It has its own home folder, notifications and shared memory: a real interface, its Agent and the user's settings are not touched. Quit the panel to end it.
# Needs src/panel/build.sh --tests and src/agent/build.sh. What is changed stays in build/emulated for the next time.
set -euo pipefail; cd "$(dirname "$0")/.."
m=${1:-610}; case $m in 610) g=D6C0610000001;; 2626) g=D6C0404FFFFF;; *) echo "610 or 2626" >&2; exit 2;; esac
H=$PWD/build/emulated/$m; mkdir -p "$H/Library/Preferences" "$H/Library/Application Support"; export CFFIXED_USER_HOME="$H"
build/agent-tests/agent --emulate $m "$H/memory" --play > "$H/agent.log" 2>&1 & a=$!; trap 'kill $a 2>/dev/null' EXIT; sleep 1
"build/panel-tests/OA DICE MAFW.app/Contents/MacOS/OA DICE MAFW" --settings "$H/Library/Preferences/com.m-audio.profire$m.$g.plist" > "$H/panel.log" 2>&1
