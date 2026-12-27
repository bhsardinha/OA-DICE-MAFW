#!/bin/bash
# Builds everything and makes build/installer/OA-DICE-MAFW-<VERSION>.pkg and .dmg (the package and the Uninstall application). Installs nothing.
# They hold M-Audio's files (driver, MIDI plug-in, images, nibs), so they never go into git. The firmware files stay out: the build stops if one gets in.
set -euo pipefail; cd "$(dirname "$0")/../.."
V=$(cat VERSION); O=build/installer; R=$O/root; S=$O/scripts; K=M-AudioFireWireDICE.kext; PB=/usr/libexec/PlistBuddy; EXE=Contents/MacOS/M-AudioFireWireDICEU
P=originals/official-2.4.4/expanded/com.m-audio.profire.macos.installer_0.pkg/Payload; [ -d "$P" ] || { echo "M-Audio's package is not in originals/"; exit 1; }
CLASSIC=549cfcb394b047e48bc1f440cef25100ae0113a395082bd24f6a64035abaa3d4; MODERN=a22e9b8d7d08bb33d160814576031ebab79ae1abfa2f35a73a1a7b66a0620fa7       # the 2.8.2 that was tried on the units
rm -rf $O; mkdir -p "$R/Library/Application Support/M-Audio" "$R/Library/Application Support/OpenAudio/DICE MAFW" "$R/Library/LaunchAgents" "$R/Library/Audio/MIDI Drivers" $R/Applications $S/drivers/{classic,modern} $O/resources $O/dmg $O/icons; KIT=src/installer/oakit      # the look of every OpenAudio disk image

src/agent/build.sh > $O/agent.log 2>&1 || { tail -5 $O/agent.log; exit 1; }
src/panel/build.sh > $O/panel.log 2>&1 || { tail -5 $O/panel.log; exit 1; }
python3 src/kext-patch/patch.py "$P/System/Library/Extensions/$K" $S/drivers/classic/$K; python3 src/kext-patch/patch.py "$P/System/Library/Extensions/$K" $S/drivers/modern/$K --modern
for x in "classic $CLASSIC" "modern $MODERN"; do set -- $x; [ "$(shasum -a 256 $S/drivers/$1/$K/$EXE | cut -d' ' -f1)" = $2 ] || { echo "the $1 driver is not the tested one"; exit 1; }; done
nm -u $S/drivers/modern/$K/$EXE | awk '{print $NF}' | grep -v -E '_RESERVED|calculateSampleTimeoutHiRes|useHiResSampleInterval' | LC_ALL=C sort -u > $S/imports.txt; [ "$(wc -l < $S/imports.txt)" -gt 400 ]

ditto "build/agent/ProFire Agent.app" "$R/Library/Application Support/M-Audio/ProFire Agent.app"; cp src/agent/com.m-audio.firewire2.user-agent.plist $R/Library/LaunchAgents/
ditto "build/panel/OA DICE MAFW.app" "$R/Applications/OA DICE MAFW.app"; ditto "$P/Library/Audio/MIDI Drivers/M-Audio FWMIDI DICE.plugin" "$R/Library/Audio/MIDI Drivers/M-Audio FWMIDI DICE.plugin"
cp src/installer/uninstall.sh "$R/Library/Application Support/OpenAudio/DICE MAFW/"; cp src/installer/{preinstall,postinstall,choose-driver.sh,uninstall.sh} $S/; chmod 755 $S/*.sh $S/p*install
chmod -R u+w,go-w $R; find $O -name .DS_Store -delete; xattr -cr $R $S
if find $O -iname "*.mpffw" | grep .; then echo "firmware in the package"; exit 1; fi

pkgbuild --analyze --root $R $O/components.plist > /dev/null; N=$(grep -c RootRelativeBundlePath $O/components.plist)      # every bundle stays at its path, whatever its version
for ((i = 0; i < N; i++)); do for kv in "BundleIsRelocatable bool false" "BundleIsVersionChecked bool false" "BundleOverwriteAction string overwrite"; do
  set -- $kv; $PB -c "Delete :$i:$1" $O/components.plist 2>/dev/null || true; $PB -c "Add :$i:$1 $2 $3" $O/components.plist; done; done
pkgbuild --root $R --component-plist $O/components.plist --identifier com.openaudio.dicemafw.pkg --version "$V" --install-location / --ownership recommended --scripts $S $O/component.pkg > /dev/null
D=$($PB -c 'Print :CFBundleVersion' $S/drivers/modern/$K/Contents/Info.plist); for f in distribution.xml.in resources/welcome.html resources/conclusion.html; do sed "s/@VERSION@/$V/g; s/@DRIVER@/$D/g" src/installer/$f > $O/${f%.in}; done
productbuild --distribution $O/distribution.xml --resources $O/resources --package-path $O "$O/dmg/OA-DICE-MAFW-$V.pkg" > /dev/null

U="$O/dmg/Uninstall OA DICE MAFW.app"; mkdir -p "$U/Contents/MacOS" "$U/Contents/Resources"; cp src/installer/uninstall.sh "$U/Contents/Resources/"
$KIT/python $KIT/icon.py badge src/panel/AppIcon.png $O/icons; cp $O/icons/UninstallIcon.icns "$U/Contents/Resources/"
clang -fobjc-arc -O2 -Wall -Wno-deprecated-declarations -arch x86_64 -mmacosx-version-min=10.13 -framework Cocoa src/installer/Uninstaller.m -o "$U/Contents/MacOS/Uninstall OA DICE MAFW"
for kv in "CFBundleExecutable Uninstall OA DICE MAFW" "CFBundleName Uninstall OA DICE MAFW" "CFBundleIdentifier com.openaudio.dice.uninstaller" "CFBundleIconFile UninstallIcon" "CFBundlePackageType APPL" "CFBundleShortVersionString $V" "CFBundleVersion 1" "LSMinimumSystemVersion 10.13" "NSPrincipalClass NSApplication"; do
  $PB -c "Add :${kv%% *} string ${kv#* }" "$U/Contents/Info.plist" > /dev/null; done
codesign -s - -f "$U" 2>/dev/null
mv "$O/dmg/OA-DICE-MAFW-$V.pkg" $O/
$KIT/python $KIT/dmg.py src/installer/dmg.json --version "$V" --icon src/panel/AppIcon.png --pkg "$O/OA-DICE-MAFW-$V.pkg" --uninstaller "$U" --out "$O/OA-DICE-MAFW-$V.dmg"
ls -l $O/*.dmg $O/OA-*.pkg
