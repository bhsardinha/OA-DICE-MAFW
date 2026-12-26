#!/bin/bash
# Removes what OA DICE MAFW has installed, and M-Audio's own ProFire software (package 2.4.4 and older), which takes the same places. Needs root.
#   uninstall.sh            everything, and the panel's launch at login; rebuilds the kext caches
#   uninstall.sh --update   run by the package before it installs: the files only
#   uninstall.sh --check    lists what is still there; exit 1 if anything is
#   --progress FILE         appends "<percent>|<text>" lines (the Uninstall app shows them)      --dry-run   prints instead of doing
# This is the one list of everything ever installed: when a release renames a file, the old name stays here.
# Never touched: settings and presets in ~/Library; anything of OA BeBoB MAFW, Glue or Riddle. The folders shared with them (Application Support/OpenAudio
# and /M-Audio) go only when they are empty. The driver in memory is not unloaded: it leaves at the restart.
set -u
MODE=; PROGRESS=; DRY=
while [ $# -gt 0 ]; do case $1 in --update|--check) MODE=$1;; --progress) PROGRESS=${2:-}; shift;; --dry-run) DRY=1;; esac; shift; done
step() { if [ -n "$PROGRESS" ]; then printf '%s|%s\n' "$1" "$2" >> "$PROGRESS"; fi; if [ -n "$DRY" ]; then sleep 0.3; fi; }
X() { if [ -n "$DRY" ]; then echo "would run: $*"; else "$@"; fi; }
PB=/usr/libexec/PlistBuddy
AGENT=com.m-audio.firewire2.user-agent                       # M-Audio's label, ours too
DIR="/Library/Application Support/OpenAudio/DICE MAFW"
APPS=("/Applications/OA DICE MAFW.app"
      "/Applications/M-Audio ProFire.app" "/Applications/M-Audio ProFire 2626.app")                        # M-Audio
FILES=("/Library/Extensions/M-AudioFireWireDICE.kext" "/Library/Application Support/M-Audio/ProFire Agent.app"
       "/Library/LaunchAgents/com.m-audio.firewire2.user-agent.plist" "/Library/Audio/MIDI Drivers/M-Audio FWMIDI DICE.plugin" "$DIR"
       "/Library/LaunchAgents/com.maudio.profire.helper.plist" "/Library/PreferencePanes/M-Audio ProFirePanel.prefPane"                      # M-Audio
       "/Library/Application Support/M-Audio/LoginItemInstaller")
SYSTEM=("/System/Library/Extensions/M-AudioFireWireDICE.kext" "/System/Library/Extensions/M-Audio ProFire Kernel Extension.kext")           # M-Audio
RECEIPTS=(com.openaudio.dicemafw.pkg com.m-audio.profire.macos.installer_0)
PANEL_IDS=" com.openaudio.dice.panel com.openaudio.dice.panel-preview com.m-audio.firewire2.panel "
others() {                                                   # our driver or panel under another name
  local f id
  for f in /Library/Extensions/*.kext; do
    [ "$f" != "${FILES[0]}" ] && [ "$($PB -c 'Print :CFBundleIdentifier' "$f/Contents/Info.plist" 2>/dev/null)" = com.m-audio.driver.firewire.dice ] && echo "$f"
  done
  for f in /Applications/*.app /Applications/Utilities/*.app /Users/*/Applications/*.app; do
    id=$($PB -c 'Print :CFBundleIdentifier' "$f/Contents/Info.plist" 2>/dev/null) || continue
    case "$PANEL_IDS" in *" $id "*) echo "$f";; esac
  done
  return 0
}
if [ "$MODE" = --check ]; then
  left=0
  for f in "${APPS[@]}" "${FILES[@]}"; do if [ -e "$f" ]; then echo "still installed: $f"; left=1; fi; done
  while IFS= read -r f; do if [ -n "$f" ]; then echo "still installed: $f"; left=1; fi; done < <(others)
  exit $left
fi
[ -n "$DRY" ] || [ "$(id -u)" = 0 ] || { echo "run it with sudo" >&2; exit 1; }
CU=$(stat -f %u /dev/console 2>/dev/null); HOMEDIR=$(eval echo "~$(id -un "$CU" 2>/dev/null)")
OTHERS=$(others)

step 5 "Quitting the control panel and the Agent…"
for a in "${APPS[@]}"; do X pkill -f "$a/Contents/MacOS/"; done
[ -n "$CU" ] && X launchctl bootout "gui/$CU/$AGENT" 2>/dev/null      # it is kept alive and holds the driver
step 20 "Removing the driver, the Agent, the panel and the MIDI driver…"
for f in "${APPS[@]}" "${FILES[@]}"; do if [ -e "$f" ]; then X rm -rf "$f"; fi; done
while IFS= read -r f; do if [ -n "$f" ]; then X rm -rf "$f"; fi; done <<< "$OTHERS"
for f in "${SYSTEM[@]}"; do
  [ -e "$f" ] || continue
  case $(sw_vers -productVersion) in 10.15*) X mount -uw /;; esac
  X rm -rf "$f" 2>/dev/null; if [ -z "$DRY" ] && [ -e "$f" ]; then echo "macOS keeps $f; Apple blocks that version, so it does not load"; fi
done
for d in "/Library/Application Support/OpenAudio" "/Library/Application Support/M-Audio"; do X rm -f "$d/.DS_Store"; X rmdir "$d" 2>/dev/null; done      # only if empty
for r in "${RECEIPTS[@]}"; do X pkgutil --forget "$r" >/dev/null 2>&1; done
X killall MIDIServer 2>/dev/null
if [ "$MODE" = --update ]; then step 100 "Old files removed; settings kept"; exit 0; fi

step 50 "Removing the launch-at-login item…"
if [ -n "$CU" ] && [ -d "$HOMEDIR" ]; then X launchctl bootout "gui/$CU/com.openaudio.dice.panel" 2>/dev/null; X rm -f "$HOMEDIR/Library/LaunchAgents/com.openaudio.dice.panel.plist"; fi
P=60; TEXT="Rebuilding the kernel cache (this takes a while)…"; step $P "$TEXT"
if [ -n "$DRY" ]; then echo "would rebuild the kernel cache"
else
  if [ "$(sw_vers -productVersion | cut -d. -f1)" -ge 11 ]; then (printf 'y\n' | /usr/bin/kmutil rebuild > /tmp/oa-dice-kmutil-rebuild.log 2>&1) & else kextcache -system-caches & fi
  J=$!; while kill -0 $J 2>/dev/null; do sleep 1; if [ $P -lt 95 ]; then P=$((P + 2)); fi; step $P "$TEXT"; done; wait $J
fi
step 100 "Done. Restart the Mac to remove the driver from memory."
echo "removed; restart the Mac to remove the driver from memory"
