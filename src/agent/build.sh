#!/bin/bash
# Builds build/agent/ProFire Agent.app and runs the offline tests. The factory settings come from the owner's M-Audio package and stay out of git.
set -euo pipefail
cd "$(dirname "$0")/../.."
devices="originals/official-2.4.4/expanded/com.m-audio.profire.macos.installer_0.pkg/Payload/Library/Application Support/M-Audio/ProFire Agent.app/Contents/Resources/Devices"
app="build/agent/ProFire Agent.app"; flags=(-fobjc-arc -O2 -Wall -Wextra -Werror -Wno-deprecated-declarations -arch x86_64 -mmacosx-version-min=10.13)
[ -f "$devices/ProFire 2626 factory settings.plist" ] || { echo "M-Audio's package is not in originals/" >&2; exit 1; }
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources/Devices"
clang "${flags[@]}" -o build/agent/test_model src/agent/ProFire{Model,Settings}.m src/agent/test_model.m -framework Foundation
build/agent/test_model "$devices"
clang "${flags[@]}" -o build/agent/test_unit src/agent/ProFire{Model,Unit}.m src/agent/{EmulatedUnit,test_unit}.m -framework Foundation -framework IOKit
report="build/refs/profire610/asfw-2626-report.txt"; [ -f "$report" ] || report=""      # a real 2626's, from the internet
build/agent/test_unit "$devices" ${report:+"$report"}
clang "${flags[@]}" -o "$app/Contents/MacOS/ProFire Agent" src/agent/{main,ProFireUnit,ProFireAudio,ProFireModel,ProFireSettings}.m -framework AppKit -framework CoreAudio -framework IOKit
mkdir -p build/agent-tests/Devices; cp "$devices"/*"factory settings.plist" build/agent-tests/Devices/      # the Agent on a unit made of memory, for the panel's tests; never in the package
clang "${flags[@]}" -DPF_TESTS -o build/agent-tests/agent src/agent/{main,EmulatedUnit,ProFireUnit,ProFireAudio,ProFireModel,ProFireSettings}.m -framework AppKit -framework CoreAudio -framework IOKit
cp src/agent/Info.plist "$app/Contents/"
/usr/libexec/PlistBuddy -c "Set :CFBundleShortVersionString $(cat VERSION)" "$app/Contents/Info.plist"      # About shows it
cp "$devices/ProFire 2626 factory settings.plist" "$devices/ProFire 610 factory settings.plist" "$app/Contents/Resources/Devices/"
echo "built $app"
