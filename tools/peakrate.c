/* How fast can the 2626's peak meters be read, and how does the unit keep them? It only reads: there is no write call in this file.
   clang -O2 -o build/tools/peakrate tools/peakrate.c -framework IOKit -framework CoreFoundation
   build/tools/peakrate [seconds per rate]      best while music plays. The unit is opened and closed for each reading, as the Agent does. */
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/firewire/IOFireWireLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

enum { N = 128 };
static IOFireWireLibDeviceRef dev; static io_object_t svc; static IOCFPlugInInterface **plug;
static double now(void) { return clock_gettime_nsec_np(CLOCK_UPTIME_RAW) / 1e6; }
static IOReturn start(void) {
    SInt32 sc; IOReturn r = IOCreatePlugInInterfaceForService(svc, kIOFireWireLibTypeID, kIOCFPlugInInterfaceID, &plug, &sc); if (r) return r;
    (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOFireWireDeviceInterfaceID), (void **)&dev); if (!dev) return kIOReturnNoResources;
    if ((r = (*dev)->Open(dev))) { (*dev)->Release(dev); IODestroyPlugInInterface(plug); } return r;
}
static void stop(void) { (*dev)->Close(dev); (*dev)->Release(dev); IODestroyPlugInInterface(plug); }
static IOReturn rd(UInt32 at, UInt32 *q, UInt32 n) {
    FWAddress a; memset(&a, 0, sizeof a); a.addressHi = 0xffff; a.addressLo = at; UInt32 size = n * 4; IOReturn r = (*dev)->Read(dev, svc, &a, q, &size, kFWDontFailOnReset, 0);
    for (UInt32 i = 0; i < n; i++) q[i] = OSSwapBigToHostInt32(q[i]); return r ? r : size == n * 4 ? 0 : kIOReturnUnderrun;
}
static int loudest(const UInt32 *q) { int m = 0; for (int i = 0; i < N; i++) { int v = q[i] >> 16 & 0xfff; if (v > m) m = v; } return m; }

/* What usleep(3000) really takes here. */
static double pause_ms(void) { static double p; if (!p) { double t = now(); for (int i = 0; i < 60; i++) usleep(3000); p = (now() - t) / 60; } return p; }

int main(int argc, char **argv) {
    int seconds = argc > 1 ? atoi(argv[1]) : 4; io_iterator_t it; IOServiceGetMatchingServices(kIOMasterPortDefault, IOServiceMatching("IOFireWireDevice"), &it);
    while ((svc = IOIteratorNext(it))) { CFTypeRef p = IORegistryEntryCreateCFProperty(svc, CFSTR("Model_ID"), NULL, 0); int v = 0; if (p) { CFNumberGetValue(p, kCFNumberIntType, &v); CFRelease(p); } if (v == 16) break; IOObjectRelease(svc); }
    if (!svc) { puts("no ProFire 2626"); return 1; }
    UInt32 sec[18], q[N], q2[N]; IOReturn r = start(); if (r) { printf("open: %#x\n", r); return 1; }
    r = rd(0xe0200000, sec, 18); UInt32 peak = 0xe0200000 + sec[6] * 4;
    /* Pairs of readings at once, then a pause: a second value far below the first means that reading clears the peak. */
    printf("loudest entry, two readings at once every 100 ms:"); for (int i = 0; !r && i < 12; i++) { if (!(r = rd(peak, q, N))) r = rd(peak, q2, N); printf(" %d/%d", loudest(q), loudest(q2)); usleep(100000); } puts(""); stop();
    if (r) { printf("read: %#x\n", r); return 1; }
    /* What the size of a reading costs, the unit kept open. */
    static const UInt32 sizes[] = {128, 72, 26, 8, 1}; if (!start()) { for (int k = 0; k < 5; k++) { double t = now(); int ok = 0; for (int i = 0; i < 60; i++) { ok += !rd(peak, q, sizes[k]); usleep(3000); } printf("%u entries: %.2f ms each, %d of 60 read\n", sizes[k], (now() - t) / 60 - pause_ms(), ok); } stop(); }
    for (int rate = 15; rate <= 60; rate *= 2) {
        int n = rate * seconds, ok = 0, busy = 0, bad = 0, same = 0, last = -1; double open = 0, read = 0, close = 0, most = 0, t0 = now();
        for (int i = 0; i < n; i++) {
            double wait = t0 + i * 1000.0 / rate - now(); if (wait > 0) usleep((useconds_t)(wait * 1000));
            double a = now(); r = start(); double b = now(); if (r) { if (r == kIOReturnExclusiveAccess) busy++; else bad++; continue; }
            r = rd(peak, q, N); double c = now(); stop(); double d = now(); if (r) { bad++; continue; }
            ok++; open += b - a; read += c - b; close += d - c; if (d - a > most) most = d - a; int l = loudest(q); same += l == last; last = l;
        }
        if (ok) printf("%2d a second: %d read, %d busy, %d failed; open %.2f + read %.2f + close %.2f ms, longest %.1f; took %.2f s of %d; loudest unchanged %d times\n", rate, ok, busy, bad, open / ok, read / ok, close / ok, most, (now() - t0) / 1000, seconds, same);
    }
    return 0;
}
