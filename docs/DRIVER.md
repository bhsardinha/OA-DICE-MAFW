# The driver, fault by fault

What was wrong in M-Audio's ProFire driver, and what version 2.8.2 changes. Every change is made by [`src/kext-patch/patch.py`](../src/kext-patch/patch.py), which starts from the 2.5 driver in M-Audio's 2.4.4 package, checks its SHA-256, and stops if anything is not where it expects it. Addresses are those of the x86_64 code.

The package holds two copies of the driver, 2.5 and 2.6, with the same machine code. The "2.7" that circulates online is that code again with another version number: it gets past Apple's block, with the faults below still inside.

| Fault | What you saw | Correction |
|---|---|---|
| Null pointers are freed | the Mac panics at startup, or when the driver is unloaded | a check before every `delete` |
| The driver is started for every M-Audio unit | the way into the startup panic | it is matched by model |
| A stop during a rate change is only half done | silence that does not go away by itself | the stop clears its mark |
| Apple's exclude list | the driver does not load | version above 2.6 |

## 1. Freeing null pointers

In standard C++ `delete` on a null pointer does nothing, so code often skips the check. In the macOS 10.13 kernel it is a panic:

> Attempting to lookup/free an address not allocated via kalloc! (… addr: 0)

Two places were caught by crash reports:

| | At startup | On unload |
|---|---|---|
| Function | `m_audio_D_FWAudioDevice::free()` | `~m_audio_D_FW32BitNumberProp()` |
| Call | 0x1417 | 0xa6ca |
| Why the pointer is null | only `initHardware` fills it, and that runs after a unit is accepted | the property was made without its optional helper |

The same habit is all over the driver: 77 calls to `delete` and 10 to `delete[]`. All 87 now go through a small function placed in the empty space after the file's load commands:

```
test rdi, rdi      ; null?
je   done          ; yes: nothing to do
jmp  delete        ; no: free it, as before
done: ret
```

## 2. Started for the wrong interface

Apple's FireWire matching compares only the maker and the unit's own number. So macOS offers this driver every M-Audio FireWire interface, a FireWire 1814 for example. The driver looks at the model, refuses, and is freed at once, before `initHardware` ever ran: exactly the case above. That chain was read in the code and fits the startup report.

Each entry in `Info.plist` now also asks for the `Model_ID` of its interface. The null check covers the case in any event.

## 3. Silence after a sample rate change

1. When the last program stops, macOS notes a position at which the engine should stop.
2. If the sample rate changes before that is settled, macOS resumes the engine and stops it right away.
3. M-Audio's `FWDiscreteEngine::stopAudioEngine` (0xdaec) then sets the state to "stopped", but leaves the "in use" mark of the streams set.
4. The next start (`ActivateSubEngine`, 0xd9a4) sees "in use", reports success, and opens no streams. The interface looks fine and nothing plays.

The correction clears the audio bit of that mark in step 3; the MIDI bit stays. It is 14 new bytes at 0x8b0 and 13 changed ones at 0xdb0d. Changing between 44.1 and 48 kHz with music playing went from failing within one or two changes to ten out of ten.

[`tools/ratechange.c`](../tools/ratechange.c) repeats the test on your interface, and [`tools/ratetrace.d`](../tools/ratetrace.d) records what the engine does meanwhile.

## 4. Version and packaging

- **Version 2.8.2.** Apple's `AppleKextExcludeList` refuses this driver up to 2.6, without a stated reason.
- **x86_64 only.** The 32-bit half is gone.
- **Two editions.** On newer macOS versions, two reserved slots of Apple's `IOAudioEngine` class have become real methods. The `--modern` edition names them; the code is the same. The installer picks the edition that links on your Mac.

## Make it yourself

```
python3 src/kext-patch/patch.py OFFICIAL_2.5_KEXT OUT.kext [--modern]
```

| SHA-256 of the executable | |
|---|---|
| Input, x86_64 part of 2.5 | `6902b82defcbf3e697566f88d4f9df9f54c1ef225d8865a3e55d42d6e13a1ba9` |
| 2.8.2 | `549cfcb394b047e48bc1f440cef25100ae0113a395082bd24f6a64035abaa3d4` |
| 2.8.2, `--modern` | `a22e9b8d7d08bb33d160814576031ebab79ae1abfa2f35a73a1a7b66a0620fa7` |
