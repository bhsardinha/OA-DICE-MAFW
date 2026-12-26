#!/bin/bash
# Runs our uninstall.sh and that of OA BeBoB MAFW on made-up file trees, in every order, and checks that each leaves the other alone. Touches nothing outside its
# temporary folder: every absolute path in the copies is moved into it, the system's tools are replaced by empty ones, and a sandbox forbids other writes.   usage: test-coexistence.sh [BEBOB_uninstall.sh]
set -u; H=$(cd "$(dirname "$0")" && pwd); B=${1:-$H/../../../openaudio-fw1814/openaudio-mafw-bebob/scripts/uninstall.sh}; T=$(cd "$(mktemp -d)" && pwd -P); trap 'rm -rf "$T"' EXIT; R=$T/root; n=0; bad=0
[ -f "$B" ] || { echo "no BeBoB uninstall.sh"; exit 1; }
mkdir "$T/bin"; for c in launchctl pkill killall kextcache pkgutil sudo mount; do printf '#!/bin/bash\nexit 0\n' > "$T/bin/$c"; done; printf '#!/bin/bash\necho 0\n' > "$T/bin/id"; printf '#!/bin/bash\necho 14.8.9\n' > "$T/bin/sw_vers"; printf '#!/bin/bash\necho nobody\n' > "$T/bin/stat"; printf '#!/bin/bash\nexit 0\n' > "$T/bin/kmutil"; chmod +x "$T"/bin/*
# Two barriers: no absolute path may stay in the copies, and the macOS sandbox lets them write only inside the temporary folder.
move() { sed -E "s#(^|[\"' (=~])/(Library|Applications|Users|System)([/\"' ;)]|\$)#\1$R/\2\3#g; s#(^|[\"' (=~])/(Library|Applications|Users|System)([/\"' ;)]|\$)#\1$R/\2\3#g; s#/usr/bin/kmutil#$T/bin/kmutil#g; s#/tmp/#$T/#g" "$1" > "$2"
  if sed 's/#.*//' "$2" | grep -nE "(^|[^A-Za-z0-9_.*-])/(Library|Applications|Users|System|tmp)" | grep -v "^[0-9]*:.*$R" ; then echo "a path was not moved"; exit 1; fi; }
printf '(version 1)(allow default)(deny file-write*)(allow file-write* (subpath "%s") (literal "/dev/null") (literal "/dev/tty"))' "$T" > "$T/fence"
sandbox-exec -f "$T/fence" touch "$H/fence-test" 2>/dev/null; if [ -e "$H/fence-test" ]; then rm "$H/fence-test"; echo "the fence does not hold"; exit 1; fi
move "$H/uninstall.sh" "$T/dice.sh"; move "$B" "$T/bebob.sh"
app() { mkdir -p "$R$1/Contents/MacOS"; /usr/libexec/PlistBuddy -c "Add :CFBundleIdentifier string $2" "$R$1/Contents/Info.plist" > /dev/null; }
f() { mkdir -p "$(dirname "$R$1")"; echo x > "$R$1"; }
S="/Library/Application Support"
DICE=("/Applications/OA DICE MAFW.app" "/Library/Extensions/M-AudioFireWireDICE.kext" "$S/M-Audio/ProFire Agent.app" "/Library/LaunchAgents/com.m-audio.firewire2.user-agent.plist" "/Library/Audio/MIDI Drivers/M-Audio FWMIDI DICE.plugin" "$S/OpenAudio/DICE MAFW")
BEBOB=("/Applications/OA BeBoB MAFW.app" "/Library/Extensions/OpenAudioBeBoBMAFW.kext" "/Library/PrivilegedHelperTools/com.openaudio.bebobmafw.helper" "/Library/LaunchDaemons/com.openaudio.bebobmafw.helper.plist" "/Library/Audio/MIDI Drivers/MAudioFireWireMIDI.plugin" "$S/M-Audio/DeviceIcons" "$S/OpenAudio/uninstall.sh" "$S/OpenAudio/launchpad.sh")
OLD=("/Applications/M-Audio ProFire.app" "/Library/LaunchAgents/com.maudio.profire.helper.plist" "/Library/PreferencePanes/M-Audio ProFirePanel.prefPane")
KEEP=("/Applications/OpenAudio Riddle.app" "/Users/me/Library/Preferences/com.m-audio.profire2626.X.plist" "/Users/me/Library/Application Support/OpenAudio DICE MAFW/Presets/a.plist" "/Library/Audio/MIDI Drivers/Line6MIDI.plugin")
dice() { app "${DICE[0]}" com.openaudio.dice.panel; app "${DICE[1]}" com.m-audio.driver.firewire.dice; app "${DICE[2]}" com.m-audio.firewire2.user-agent; f "${DICE[3]}"; app "${DICE[4]}" com.m-audio.firewire.midi.dice; f "${DICE[5]}/uninstall.sh"; }
bebob() { app "${BEBOB[0]}" com.openaudio.bebobmafw.panel; app "${BEBOB[1]}" com.openaudio.OpenAudioBeBoBMAFW; f "${BEBOB[2]}"; f "${BEBOB[3]}"; app "${BEBOB[4]}" com.m-audio.midi; f "${BEBOB[5]}/FW 1814.png"; f "${BEBOB[6]}"; f "${BEBOB[7]}"; }
old() { app "${OLD[0]}" com.m-audio.firewire2.panel; f "${OLD[1]}"; app "${OLD[2]}" com.m-audio.prefpane; }
start() { rm -rf "$R"; mkdir -p "$R"/{Applications/Utilities,Users/me/Applications,Library/Extensions}; app "${KEEP[0]}" com.openaudio.riddle; f "${KEEP[1]}"; f "${KEEP[2]}"; app "${KEEP[3]}" com.line6.midi; }
is() { n=$((n + 1)); if ! eval "$2"; then bad=$((bad + 1)); echo "WRONG $1"; fi; }
all() { local x; for x in "$@"; do [ -e "$R$x" ] || { echo "   missing: $x"; return 1; }; done; }
none() { local x; for x in "$@"; do [ ! -e "$R$x" ] || { echo "   left: $x"; return 1; }; done; }
run() { PATH="$T/bin:$PATH" sandbox-exec -f "$T/fence" bash "$T/$1.sh" ${2:-} > "$T/log" 2>&1; }
for m in --update ""; do W=${m:-full}
  start; dice; bebob; old; run dice $m; is "dice $W: ours and M-Audio's old files gone" 'none "${DICE[@]}" "${OLD[@]}"'; is "dice $W: BeBoB whole" 'all "${BEBOB[@]}"'; is "dice $W: the rest" 'all "${KEEP[@]}"'; is "dice $W: check is clean" 'run dice --check'
  run bebob $m; is "then bebob $W: gone" 'none "${BEBOB[@]}"'; is "and the shared folders with it" 'none "$S/OpenAudio" "$S/M-Audio"'; is "the rest" 'all "${KEEP[@]}"'
  start; dice; bebob; run bebob $m; is "bebob $W: gone" 'none "${BEBOB[@]}"'; is "bebob $W: DICE whole" 'all "${DICE[@]}"'; is "bebob $W: the rest" 'all "${KEEP[@]}"'; is "bebob $W: its check does not mind DICE" 'run bebob --check || { cat "$T/log"; false; }'
  run dice $m; is "then dice $W: gone" 'none "${DICE[@]}"'; is "and the shared folders with it" 'none "$S/OpenAudio" "$S/M-Audio"'
done
start; old; run dice --update; is "only M-Audio's: gone" 'none "${OLD[@]}"'; start; run dice; is "a clean Mac: nothing happens" 'all "${KEEP[@]}"'
start; dice; app "/Library/Extensions/Copy.kext" com.m-audio.driver.firewire.dice; app "/Users/me/Applications/Old.app" com.openaudio.dice.panel-preview; is "check finds copies" '! run dice --check'; run dice --update; is "copies gone" 'none "/Library/Extensions/Copy.kext" "/Users/me/Applications/Old.app"'
start; dice; bebob; run dice "--dry-run"; is "a dry run removes nothing" 'all "${DICE[@]}" "${BEBOB[@]}"'
echo "coexistence: $n checks, $bad wrong"; exit $((bad != 0))
