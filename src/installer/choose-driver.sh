#!/bin/bash
# Which edition of the driver links on this Mac? Prints "classic" or "modern"; exit 1 and the reason on stderr if neither does. Changes nothing but the owner
# of the two copies next to it. Up to macOS 10.15 kextutil tells. Later, `kmutil libraries` lists what the kernel offers (its exit status is 0 even with names
# missing), and the modern edition is the one for kernels that have the two methods in MODERN.
cd "$(dirname "$0")" && cd "$(pwd -P)" || exit 1       # the Installer runs this in /tmp, a link: kmutil finds no extension through it
K=M-AudioFireWireDICE.kext
/usr/sbin/chown -R root:wheel drivers 2>/dev/null; /bin/chmod -R go-w drivers
if [ "$(/usr/bin/sw_vers -productVersion | /usr/bin/cut -d. -f1)" -lt 11 ]; then
  /usr/bin/kextutil -t -n "drivers/classic/$K" >&2 || { echo "the driver does not link on this macOS" >&2; exit 1; }
  echo classic; exit 0
fi
HAVE=$(/usr/bin/kmutil libraries -p "$PWD/drivers/modern/$K" -a x86_64 -z 2>/dev/null | /usr/bin/awk '/ in \//{print $1}' | LC_ALL=C /usr/bin/sort -u)
[ -n "$HAVE" ] || { echo "kmutil could not read the driver, so it was not tried:" >&2; /usr/bin/kmutil libraries -p "$PWD/drivers/modern/$K" -a x86_64 -z 2>&1 | /usr/bin/tail -2 >&2; exit 1; }
MISSING=$(LC_ALL=C /usr/bin/comm -23 imports.txt <(echo "$HAVE"))
[ -s imports.txt ] && [ -z "$MISSING" ] || { echo "the driver does not link on this macOS; the kernel does not have:" >&2; echo "$MISSING" | /usr/bin/head -20 >&2; exit 1; }
for m in __ZN13IOAudioEngine27calculateSampleTimeoutHiResEyjP21IOAudioEnginePositionPy __ZN13IOAudioEngine22useHiResSampleIntervalEv; do    # MODERN
  /usr/bin/grep -qx "$m" <<< "$HAVE" || { echo classic; exit 0; }
done
echo modern
