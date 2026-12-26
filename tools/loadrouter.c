/* Makes a ProFire 2626 use its computer routing for 44.1/48 kHz, the way the ProFire Agent does
 * (-writeRoutingLayout:selector:sampleRate:): write the table to "new routing", then command 0x10001.
 * The table is the one the unit itself reports as its current configuration, unchanged.
 * It changes the unit's memory only. The flash commands (4 = load, 5 = store) are not in this file.
 * Run without arguments to look; "go" to write. */
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/firewire/IOFireWireLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

static IOFireWireLibDeviceRef dev;
static io_object_t svc;
static IOCFPlugInInterface **plug;
/* Leave cleanly: Apple's IOFireWireUserClient::clientDied resets the bus when a program just exits. */
static void leave(void) { if (dev) { (*dev)->Close(dev); (*dev)->Release(dev); dev = 0; } if (plug) { IODestroyPlugInInterface(plug); plug = 0; } }
static FWAddress at(UInt32 off) { FWAddress a; memset(&a, 0, sizeof a); a.addressHi = 0xffff; a.addressLo = 0xe0200000 + off; return a; }
static IOReturn rd(UInt32 off, UInt32 *q, UInt32 n) {
    FWAddress a = at(off); UInt32 z = n * 4; IOReturn r = (*dev)->Read(dev, svc, &a, q, &z, kFWDontFailOnReset, 0);
    if (!r && z != n * 4) r = kIOReturnUnderrun;
    for (UInt32 i = 0; i < n; i++) q[i] = OSSwapBigToHostInt32(q[i]);
    return r;
}
static IOReturn wr(UInt32 off, const UInt32 *q, UInt32 n) {
    UInt32 b[128]; for (UInt32 i = 0; i < n; i++) b[i] = OSSwapHostToBigInt32(q[i]);
    FWAddress a = at(off); UInt32 z = n * 4; IOReturn r = (*dev)->Write(dev, svc, &a, b, &z, kFWDontFailOnReset, 0);
    return !r && z != n * 4 ? kIOReturnUnderrun : r;
}
static void active(const char *t) { UInt32 p[24]; if (rd(0x4e8, p, 24)) { puts("peak read failed"); return; } printf("%s:", t); for (int i = 0; i < 24; i++) printf(" %04x", p[i] & 0xffff); puts(""); }

int main(int argc, char **argv) {
    CFMutableDictionaryRef m = IOServiceMatching("IOFireWireDevice"); int v = 0xd6c, k = 16; CFNumberRef n;
    n = CFNumberCreate(0, kCFNumberIntType, &v); CFDictionarySetValue(m, CFSTR("Vendor_ID"), n); CFRelease(n);
    io_iterator_t it; IOServiceGetMatchingServices(0, m, &it);
    while ((svc = IOIteratorNext(it))) {                          /* only a 2626: the match itself ignores the model */
        int id = 0; CFNumberRef x = IORegistryEntryCreateCFProperty(svc, CFSTR("Model_ID"), 0, 0);
        if (x) { CFNumberGetValue(x, kCFNumberIntType, &id); CFRelease(x); } if (id == k) break; IOObjectRelease(svc);
    }
    if (!svc) { puts("no ProFire 2626"); return 1; }
    SInt32 sc; IOReturn r; atexit(leave);
    if ((r = IOCreatePlugInInterfaceForService(svc, kIOFireWireLibTypeID, kIOCFPlugInInterfaceID, &plug, &sc))) { printf("plug-in %#x\n", r); return 1; }
    (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOFireWireDeviceInterfaceID), (void **)&dev);
    if (!dev || (r = (*dev)->Open(dev))) { printf("open %#x\n", r); return 1; }

    UInt32 s[18], t[129], c[2];
    if ((r = rd(0, s, 18)) || s[2] * 4 != 0x5c || s[6] * 4 != 0x4e8 || s[8] * 4 != 0x6e8 || s[12] * 4 != 0xd24) { printf("unexpected layout, stopping (%#x)\n", r); return 1; }
    if ((r = rd(0xd24, t, 1)) || t[0] == 0 || t[0] > 128) { printf("bad table, stopping (%#x, %u)\n", r, t[0]); return 1; }
    if ((r = rd(0xd24, t, t[0] + 1))) { printf("table read %#x\n", r); return 1; }
    printf("current configuration, 44.1/48 kHz: %u entries, first %04x\n", t[0], t[1]);
    active("active before");
    if (argc < 2 || strcmp(argv[1], "go")) { puts("nothing written"); return 0; }

    if ((r = wr(0x6e8, t, t[0] + 1))) { printf("table write %#x\n", r); return 1; }
    c[0] = 0x80010001; if ((r = wr(0x5c, c, 1))) { printf("command write %#x\n", r); return 1; }
    int i; for (i = 0; i < 20; i++) { usleep(100000); if (!(r = rd(0x5c, c, 2)) && !(c[0] & 0x80000000)) break; }
    printf("command %s, result %#x\n", i < 20 ? "done" : "TIMED OUT", c[1]);
    active("active after "); usleep(3000000); active("3 s later   "); return i < 20 && !c[1] ? 0 : 1;
}
