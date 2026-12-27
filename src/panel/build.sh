#!/bin/bash
# Builds "build/panel/OA DICE MAFW.app": our code plus the nibs, images and device files from the owner's copy of the original. Never commit the result.
# The firmware files (*.mpffw) stay out on purpose: this panel cannot write firmware.
set -e; cd "$(dirname "$0")/../.."
O=build/panel; FLAGS=(); [ "${1:-}" = --tests ] && { O=build/panel-tests; FLAGS=(-DMX_TESTS); shift; }     # with the offline checks and pictures; never in the package
ORIGINAL=${1:-"originals/official-2.4.4/expanded/com.m-audio.profire.macos.installer_0.pkg/Payload/Applications/M-Audio ProFire.app"}
DONE="$O/OA DICE MAFW.app"; APP="$O/new/OA DICE MAFW.app"; R="$APP/Contents/Resources"
[ -d "$ORIGINAL/Contents/Resources" ] || { echo "original panel not found: $ORIGINAL"; exit 1; }
rm -rf "$O/new"; mkdir -p "$APP/Contents/MacOS" "$R"
( cd "$ORIGINAL/Contents/Resources" && tar cf - --exclude '*.mpffw' --exclude 'FirmwareUpgrade.nib' --exclude 'DebugInspector.nib' --exclude application.icns . ) | tar xf - -C "$R"
chmod -R u+w "$R"; cp src/panel/Info.plist "$APP/Contents/Info.plist"; [ -z "${FLAGS[*]-}" ] || /usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier com.openaudio.dice.panel.test" "$APP/Contents/Info.plist"      # macOS keeps preferences by this name, whatever the home folder
cp src/panel/FAQ.html src/panel/Presets.plist src/panel/AppIcon.icns "$R/"; mkdir "$R/Routing guides"; cp docs/routing/*.pdf "$R/Routing guides/"
clang -fobjc-arc -O2 -Wall -Wno-deprecated-declarations -arch x86_64 -mmacosx-version-min=10.13 -framework Cocoa -framework IOKit -Wl,-dead_strip ${FLAGS[@]+"${FLAGS[@]}"} \
  src/panel/*.m src/agent/ProFire{Model,Settings}.m -o "$APP/Contents/MacOS/OA DICE MAFW"
codesign -s - -f "$APP" 2>/dev/null
rm -rf "$DONE"; mv "$APP" "$DONE"; rmdir "$O/new"; echo "$DONE"      # whole or not at all: someone may be installing it
