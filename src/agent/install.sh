#!/bin/bash
# Development install of the built Agent, for this Mac: sudo src/agent/install.sh | sudo src/agent/install.sh remove
# It stops if another Agent (M-Audio's own, i386) is there. The settings files in ~/Library/Preferences are never touched.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"; built="$here/../../build/agent/ProFire Agent.app"
app="/Library/Application Support/M-Audio/ProFire Agent.app"; job=/Library/LaunchAgents/com.m-audio.firewire2.user-agent.plist
[ "$(id -u)" = 0 ] || { echo "run with sudo" >&2; exit 1; }
user=$(stat -f %u /dev/console)
if [ -e "$app" ] && ! file "$app/Contents/MacOS/ProFire Agent" | grep -q x86_64; then echo "M-Audio's own Agent is installed; not touching it" >&2; exit 1; fi
[ "${1:-}" = remove ] || [ -x "$built/Contents/MacOS/ProFire Agent" ] || { echo "build it first" >&2; exit 1; }
launchctl bootout "gui/$user/com.m-audio.firewire2.user-agent" 2>/dev/null || true
rm -rf "$app" "$job"
[ "${1:-}" = remove ] && { echo removed; exit 0; }
mkdir -p "$(dirname "$app")"
ditto "$built" "$app"; cp "$here/com.m-audio.firewire2.user-agent.plist" "$job"
chown -R root:wheel "$app" "$job"; chmod -R go-w "$app"; chmod 644 "$job"
sleep 1; launchctl bootstrap "gui/$user" "$job"; echo installed
