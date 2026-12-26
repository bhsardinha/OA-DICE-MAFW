#!/usr/sbin/dtrace -s
/* What happens around a sample rate change in M-Audio's DICE driver 2.8, on macOS 10.13 with SIP off. It only watches.
     sudo dtrace -o trace.txt -s ratetrace.d LOAD_ADDRESS        the real address, not that of
                                                               kextstat (without the kernel's slide): the engine's vtable - 0x2e4d0
   dtrace cannot see into this driver (it lists no function of it; it has no UUID), so this watches Apple's IOAudioFamily and FireWire functions and prints who
   called them; tools/ratetrace.py turns the driver's addresses into names.
   Offsets in the engine object, from the x86_64 code (docs/DRIVER.md): 0xa8 state (0 stopped, 1 running, 2 paused, 3 resumed), 0x128 sub-engines in use,
   0x134 the same, put away during a pause, 0x244 users of the streams, 0x24c pauses, 0x2b0 MIDI on, 0x40b plugs connected. */
#pragma D option quiet
#pragma D option bufsize=8m
#pragma D option switchrate=10hz
dtrace:::BEGIN { t0 = timestamp; stamps = 0; printf("trace of %Y, driver at %x\n", walltimestamp, $1); }

fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine16startAudioEngineEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine15stopAudioEngineEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine16pauseAudioEngineEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine17resumeAudioEngineEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine8setStateE19_IOAudioEngineState:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine26incrementActiveUserClientsEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine26decrementActiveUserClientsEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine24beginConfigurationChangeEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine27completeConfigurationChangeEv:entry,
fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine25cancelConfigurationChangeEv:entry
/ *(uint64_t *)arg0 >= $1 && *(uint64_t *)arg0 < $1 + 0x40000 /
{
    printf("%9d us  %-14s ENGINE %-52s arg %d | state %d use %d saved %d users %d pauses %d midi %d plugs %d clients %d", (timestamp - t0) / 1000, execname, probefunc, (int)arg1,
        *(int *)(arg0 + 0xa8), *(int *)(arg0 + 0x128), *(int *)(arg0 + 0x134), *(int *)(arg0 + 0x244), *(int *)(arg0 + 0x24c), *(char *)(arg0 + 0x2b0), *(char *)(arg0 + 0x40b), *(int *)(arg0 + 0xac));
    stack(12);
}
fbt:com.apple.iokit.IOFireWireFamily:_ZN16IOFWIsochChannel5startEv:entry,
fbt:com.apple.iokit.IOFireWireFamily:_ZN16IOFWIsochChannel4stopEv:entry,
fbt:com.apple.iokit.IOFireWireFamily:_ZN16IOFWIsochChannel15allocateChannelEv:entry,
fbt:com.apple.iokit.IOFireWireFamily:_ZN16IOFWIsochChannel14releaseChannelEv:entry { printf("%9d us  %-14s STREAM %s %p", (timestamp - t0) / 1000, execname, probefunc, arg0); stack(12); }
fbt:com.apple.iokit.IOFireWireFamily:_ZN16IOFWIsochChannel15allocateChannelEv:return { printf("%9d us  %-14s STREAM %s returns %x\n", (timestamp - t0) / 1000, execname, probefunc, (int)arg1); }

fbt:com.apple.iokit.IOAudioFamily:_ZN13IOAudioEngine13takeTimeStampE*:entry / *(uint64_t *)arg0 >= $1 && *(uint64_t *)arg0 < $1 + 0x40000 / { stamps++; }
tick-1s { printf("%9d us  time stamps in this second: %d\n", (timestamp - t0) / 1000, stamps); stamps = 0; }
