/* Experiment: change the ProFire's sample rate with the sound paused. Takes the device for itself (hog mode), so that other programs stop, changes the rate,
   plays silence itself until the driver really runs, and only then lets the others back.
   ratechange            look only: rate, who runs, default output
   ratechange RATE       do it
   ratechange series N   no pause, no hog mode: 44.1 and 48 kHz in turn, N changes, each with a check that the driver runs; ends at the first failure
   clang -O2 -Wall tools/ratechange.c -framework CoreAudio -framework CoreFoundation -o build/tools/ratechange */
#include <CoreAudio/CoreAudio.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static double t0; static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e9; }
#define SAY(...) do { printf("%6.3f  ", now() - t0); printf(__VA_ARGS__); puts(""); fflush(stdout); } while (0)
static AudioObjectPropertyAddress at(UInt32 s) { AudioObjectPropertyAddress a = {s, kAudioObjectPropertyScopeGlobal, 0}; return a; }
static OSStatus get(AudioObjectID o, UInt32 s, void *v, UInt32 n) { AudioObjectPropertyAddress a = at(s); return AudioObjectGetPropertyData(o, &a, 0, NULL, &n, v); }
static OSStatus set(AudioObjectID o, UInt32 s, const void *v, UInt32 n) { AudioObjectPropertyAddress a = at(s); return AudioObjectSetPropertyData(o, &a, 0, NULL, n, v); }
static AudioObjectID output(void) { AudioObjectID d = 0; get(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice, &d, 4); return d; }
static double rate(AudioObjectID d) { Float64 r = 0; get(d, kAudioDevicePropertyNominalSampleRate, &r, 8); return r; }
static UInt32 running(AudioObjectID d) { UInt32 r = 0; get(d, kAudioDevicePropertyDeviceIsRunningSomewhere, &r, 4); return r; }

static AudioObjectID find(void) {
    static AudioObjectID all[128]; AudioObjectPropertyAddress a = at(kAudioHardwarePropertyDevices); UInt32 n = sizeof all;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, NULL, &n, all)) return 0;
    for (UInt32 i = 0; i < n / 4; i++) {
        CFStringRef u = NULL; if (get(all[i], kAudioDevicePropertyDeviceUID, &u, sizeof u) || !u) continue;
        Boolean ours = CFStringHasPrefix(u, CFSTR("m_audio_D_FWDICEEngine:")); CFRelease(u); if (ours) return all[i];
    }
    return 0;
}
static _Atomic int calls; static _Atomic double sample;
static OSStatus silence(AudioObjectID d, const AudioTimeStamp *n, const AudioBufferList *in, const AudioTimeStamp *it, AudioBufferList *out, const AudioTimeStamp *ot, void *me) {
    for (UInt32 i = 0; i < out->mNumberBuffers; i++) memset(out->mBuffers[i].mData, 0, out->mBuffers[i].mDataByteSize);
    calls++; sample = ot->mSampleTime; return 0;
}
/* Does the driver's time move? Silence for half a second, and the rate it is really played at. */
static int runs(AudioObjectID d) {
    AudioDeviceIOProcID p = NULL; calls = 0; OSStatus e = AudioDeviceCreateIOProcID(d, silence, NULL, &p); if (e) { SAY("no IO proc: %d", (int)e); return 0; }
    double from = now(); e = AudioDeviceStart(d, p); if (e) SAY("start: error %d after %.1f s", (int)e, now() - from);
    while (!e && calls < 5 && now() - from < 4) usleep(5000);
    int ok = !e && calls >= 5;
    if (ok) { double s = sample, t = now(); usleep(500000); double hz = (sample - s) / (now() - t); SAY("the driver runs: first sound after %.2f s, about %.0f Hz", t - from, hz); ok = hz > rate(d) * 0.9 && hz < rate(d) * 1.1; }
    else SAY("the driver does not run");
    AudioDeviceStop(d, p); AudioDeviceDestroyIOProcID(d, p); return ok;
}
static int change(AudioObjectID d, double r) {
    Float64 v = r; OSStatus e = set(d, kAudioDevicePropertyNominalSampleRate, &v, 8); if (e) { SAY("rate refused: %d", (int)e); return 0; }
    for (int i = 0; i < 300 && rate(d) != r; i++) usleep(10000);
    SAY("rate is %.0f", rate(d)); usleep(300000); return rate(d) == r;       /* the unit's clock locks again */
}
int main(int n, char **arg) {
    t0 = now(); AudioObjectID d = find(); if (!d) { puts("no ProFire"); return 1; }
    pid_t hog = -1; get(d, kAudioDevicePropertyHogMode, &hog, 4); AudioObjectID out = output();
    SAY("device %u, %.0f Hz, running %u, hog %d, default output %u", d, rate(d), running(d), hog, out); if (n < 2) return 0;
    if (!strcmp(arg[1], "series") && n > 2) {
        int good = 0, many = atoi(arg[2]); if (hog != -1) { puts("another program holds the device"); return 1; }
        if (!runs(d)) { puts("the driver does not run before the first change"); return 1; }
        for (int i = 1; i <= many; i++) {
            double to = rate(d) == 48000 ? 44100 : 48000; SAY("change %d of %d: to %.0f, others playing: %u", i, many, to, running(d));
            if (!change(d, to) || !runs(d)) { printf("FAILED at change %d\n", i); return 1; }
            good++; sleep(2);                                                  /* the Agent and the players settle */
        }
        SAY("%d changes, all good; %.0f Hz, default output %u", good, rate(d), output()); return 0;
    }
    double want = atof(arg[1]), had = rate(d); if (want != 44100 && want != 48000) { puts("44100 or 48000 only"); return 1; }
    if (want == had) { puts("already there"); return 0; }
    if (hog != -1) { puts("another program holds the device"); return 1; }
    alarm(60);                                                              /* whatever hangs: when this program ends, the device is free again */
    pid_t me = getpid(); OSStatus e = set(d, kAudioDevicePropertyHogMode, &me, 4); get(d, kAudioDevicePropertyHogMode, &hog, 4); if (e || hog != getpid()) { SAY("not paused: %d, hog %d. Nothing changed.", (int)e, hog); return 1; }
    for (int i = 0; i < 200 && running(d); i++) usleep(10000);
    SAY("paused: running %u, default output %u", running(d), output());
    int ok = 0; for (int try = 1; try <= 3 && !ok; try++) { if (try > 1) { SAY("try %d", try); change(d, had); } ok = change(d, want) && runs(d); }
    pid_t none = -1; e = set(d, kAudioDevicePropertyHogMode, &none, 4); SAY("released: %d", (int)e);
    usleep(300000); if (output() != out) { SAY("default output had moved to %u, back to %u", output(), out); set(kAudioObjectSystemObject, kAudioHardwarePropertyDefaultOutputDevice, &out, 4); }
    for (int i = 0; i < 6; i++) { SAY("running %u, %.0f Hz, default output %u", running(d), rate(d), output()); usleep(500000); }
    puts(ok ? "OK" : "FAILED"); return !ok;
}
