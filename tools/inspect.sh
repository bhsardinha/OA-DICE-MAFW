#!/bin/bash
# inspect.sh: what is in a folder of originals. Reads only; loads and installs nothing.
# usage: tools/inspect.sh FOLDER    Prints SHA-256 of every file, then version, architectures and device matching of every bundle.
# On macOS 11 or later it also prints how many kernel symbols each kext finds here and any it does not (kmutil libraries).
set -u
[ -d "${1:-}" ] || { echo "usage: $0 FOLDER" >&2; exit 2; }
echo "## Files"
find "$1" -type f ! -name .DS_Store -exec shasum -a 256 {} +
find "$1" -type d \( -name '*.kext' -o -name '*.app' -o -name '*.plugin' -o -name '*.prefPane' \) -print0 | while IFS= read -r -d '' b; do
  p="$b/Contents/Info.plist"; [ -f "$p" ] || continue
  echo; echo "## $b"
  for k in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do printf '%s: ' $k; /usr/libexec/PlistBuddy -c "Print :$k" "$p" 2>/dev/null || echo -; done
  x=$(/usr/libexec/PlistBuddy -c 'Print :CFBundleExecutable' "$p" 2>/dev/null) && [ -f "$b/Contents/MacOS/$x" ] && lipo -info "$b/Contents/MacOS/$x"
  case "$b" in *.kext)
    /usr/libexec/PlistBuddy -c 'Print :IOKitPersonalities' "$p" 2>/dev/null
    command -v kmutil >/dev/null && { echo "-- kmutil libraries"; kmutil libraries -p "$b" 2>&1 | awk '/ in \/System/{n++; next} {print substr($0,1,300)} END{print n+0, "symbols found"}'; } ;;
  esac
done
exit 0
