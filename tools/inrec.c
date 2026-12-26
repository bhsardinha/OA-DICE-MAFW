/* Records the ProFire's inputs for some seconds, changes no setting, and says what came in: level of each channel, gaps in the sample time, and how alike two channels are.
     inrec SECONDS [LEFT RIGHT OUT.wav]      channels from 1; the pair goes to a 32-bit float stereo file
   macOS asks once for the microphone; without that permission everything is silent. */
#include <CoreAudio/CoreAudio.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <unistd.h>
#define CH 64
static float *buf[CH]; static long have[CH], room; static int channels, gaps, overloads; static double next = -1, first = -1, last;
static OSStatus io(AudioDeviceID d, const AudioTimeStamp *now, const AudioBufferList *in, const AudioTimeStamp *t, AudioBufferList *out, const AudioTimeStamp *ot, void *x) {
    if (!in) return 0; int c = 0; long n = 0;
    for (UInt32 b = 0; b < in->mNumberBuffers; b++) {
        int k = in->mBuffers[b].mNumberChannels; float *p = in->mBuffers[b].mData; if (!k || !p) continue; n = in->mBuffers[b].mDataByteSize / 4 / k;
        for (int i = 0; i < k && c < CH; i++, c++) for (long f = 0; f < n && have[c] < room; f++) buf[c][have[c]++] = p[f * k + i];
    }
    channels = c; if (next >= 0 && fabs(t->mSampleTime - next) > 0.5) gaps++; next = t->mSampleTime + n; if (first < 0) first = t->mSampleTime; last = next; return 0;
}
static OSStatus over(AudioObjectID d, UInt32 n, const AudioObjectPropertyAddress *a, void *x) { overloads++; return 0; }
int main(int n, char **arg) {
    if (n != 2 && n != 5) { fputs("usage: inrec SECONDS [LEFT RIGHT OUT.wav]\n", stderr); return 1; }
    AudioObjectPropertyAddress a = {kAudioHardwarePropertyDevices, kAudioObjectPropertyScopeGlobal, 0}; AudioDeviceID ids[64], d = 0; UInt32 s = sizeof ids;
    if (AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, 0, 0, &s, ids)) return 1;
    for (UInt32 i = 0; i < s / sizeof *ids; i++) { CFStringRef m = 0; UInt32 z = sizeof m; a.mSelector = kAudioObjectPropertyName; if (!AudioObjectGetPropertyData(ids[i], &a, 0, 0, &z, &m) && m) { if (CFStringFind(m, CFSTR("ProFire"), 0).location != kCFNotFound) d = ids[i]; CFRelease(m); } }
    if (!d) { puts("no ProFire"); return 1; }
    double rate = 0; s = sizeof rate; a.mSelector = kAudioDevicePropertyNominalSampleRate; AudioObjectGetPropertyData(d, &a, 0, 0, &s, &rate);
    int sec = atoi(arg[1]); if (sec < 1 || sec > 600) return 1; room = (long)(rate * (sec + 1)); for (int c = 0; c < CH; c++) buf[c] = calloc(room, 4);
    a.mSelector = kAudioDeviceProcessorOverload; AudioObjectAddPropertyListener(d, &a, over, 0);
    AudioDeviceIOProcID p; OSStatus e = AudioDeviceCreateIOProcID(d, io, 0, &p); if (!e) e = AudioDeviceStart(d, p); if (e) { printf("start: error %d\n", (int)e); return 1; }
    sleep(sec); AudioDeviceStop(d, p); AudioDeviceDestroyIOProcID(d, p);
    printf("%.0f Hz, %d input channels, %.2f s, gaps %d, overloads %d\n", rate, channels, (last - first) / rate, gaps, overloads); int any = 0;
    for (int c = 0; c < channels; c++) { double q = 0, m = 0, dc = 0; long same = 0, run = 0, clip = 0; for (long f = 0; f < have[c]; f++) { double v = buf[c][f]; q += v * v; dc += v; if (fabs(v) > m) m = fabs(v); if (fabs(v) >= 0.999) clip++; run = f && v == buf[c][f - 1] ? run + 1 : 0; if (run > same) same = run; }
        if (m == 0) continue; any = 1; printf("ch %2d  peak %6.1f dB  rms %6.1f dB  dc %+.5f  full scale %ld  longest frozen run %ld samples\n", c + 1, 20 * log10(m), 10 * log10(q / have[c]), dc / have[c], clip, same); }
    if (!any) puts("every channel is exactly zero: probably no permission for the microphone");
    if (n == 5) { int l = atoi(arg[2]) - 1, r = atoi(arg[3]) - 1; if (l < 0 || r < 0 || l >= channels || r >= channels) return 1; double x = 0, y = 0, z = 0; long k = have[l] < have[r] ? have[l] : have[r]; for (long f = 0; f < k; f++) { x += buf[l][f] * buf[r][f]; y += buf[l][f] * buf[l][f]; z += buf[r][f] * buf[r][f]; }
        printf("likeness of %d and %d: %.3f\n", l + 1, r + 1, x / sqrt(y * z + 1e-30)); FILE *f = fopen(arg[4], "wb"); if (!f) return 1; UInt32 R = rate, B = 8 * k, h[] = {'FFIR', 36 + B, 'EVAW', ' tmf', 16, 0x20003, R, R * 8, 0x200008, 'atad', B}; fwrite(h, 1, 44, f); for (long i = 0; i < k; i++) { fwrite(buf[l] + i, 4, 1, f); fwrite(buf[r] + i, 4, 1, f); } fclose(f); }
    return 0;
}
