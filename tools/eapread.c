/* Print the router, stream setup and mixer a DICE unit is using now. It only reads: there is no write call in this file.
   clang -o build/tools/eapread tools/eapread.c -framework IOKit -framework CoreFoundation
   The layout is TCAT's "extended application protocol", as the open drivers for Linux (FFADO, snd-dice) describe it. */
#include <IOKit/IOKitLib.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/firewire/IOFireWireLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

static IOFireWireLibDeviceRef dev; static io_object_t svc; static IOCFPlugInInterface **plug;
/* Leave cleanly: Apple's IOFireWireUserClient::clientDied resets the bus when a program just exits. */
static void leave(void) { if (dev) { (*dev)->Close(dev); (*dev)->Release(dev); dev = 0; } if (plug) { IODestroyPlugInInterface(plug); plug = 0; } }

static UInt32 base = 0xe0200000;
static IOReturn rd(UInt32 off, UInt32 *out, UInt32 n) {          /* n quadlets at 0xffff:base + off */
    for (UInt32 i = 0; i < n; i++) {
        FWAddress a; memset(&a, 0, sizeof a); a.addressHi = 0xffff; a.addressLo = base + off + 4 * i;
        UInt32 v = 0; IOReturn r = (*dev)->ReadQuadlet(dev, svc, &a, &v, kFWDontFailOnReset, 0);
        if (r) return r;
        out[i] = OSSwapBigToHostInt32(v);
    }
    return 0;
}

static const char *src(int b) { static const char *n[16] = {"aes", "adat", "mixer", "?3", "analog0", "analog1", "?6", "?7", "?8", "?9", "arm", "computer0", "computer1", "?d", "?e", "mute"}; return n[b]; }
static const char *dst(int b) { static const char *n[16] = {"aes", "adat", "mixerA", "mixerB", "analog0", "analog1", "?6", "?7", "?8", "?9", "arm", "computer0", "computer1", "?d", "?e", "mute"}; return n[b]; }

/* Clock, isochronous streams, peak meters and application space, a few times: run it while something plays. */
static void live(void) {
    UInt32 d[10], g[26], x[80], s[18];
    base = 0xe0000000; if (rd(0, d, 10)) return;
    for (int i = 0; i < 5; i++) printf("driver section %d offset %#x size %#x\n", i, d[2 * i] * 4, d[2 * i + 1] * 4);
    if (!rd(d[0] * 4, g, 26)) printf("owner %08x %08x, last notification %#x\n", g[0], g[1], g[2]);
    if (!rd(d[0] * 4, g, 26)) printf("clock select %#x, enable %u, status %#x, extended %#x, rate %u, version %#x\n", g[19], g[20], g[21], g[22], g[23], g[24]);
    for (int t = 0; t < 2; t++) {
        UInt32 o = d[2 + 2 * t] * 4; if (rd(o, x, 2)) continue;
        UInt32 n = x[0], z = x[1]; printf("%s: %u streams of %#x\n", t ? "from computer (unit receives)" : "to computer (unit sends)", n, z * 4);
        for (UInt32 k = 0; k < n && k < 4; k++) if (!rd(o + 8 + k * z * 4, x, 4)) printf("  stream %u: %d %d %d %d\n", k, (int)x[0], (int)x[1], (int)x[2], (int)x[3]);
    }
    base = 0xe0200000; rd(0, s, 18);
    if (!rd(s[16] * 4, x, 4)) printf("application space: %08x %08x %08x %08x\n", x[0], x[1], x[2], x[3]);
    for (int k = 0; k < 6; k++) {
        UInt32 q[64]; if (rd(s[6] * 4, q, 64)) { puts("peaks: read failed"); break; }
        printf("peaks"); for (int i = 0; i < 64; i++) if (q[i] >> 16 & 0xfff) printf(" [%d] %s:%d<-%s:%d=%#x", i, dst(q[i] >> 4 & 15), q[i] & 15, src(q[i] >> 12 & 15), q[i] >> 8 & 15, q[i] >> 16); puts("");
        usleep(150000);
    }
}

/* Every quadlet of the sections the unit itself lists, as "address value", for the unit made of memory (src/agent/test_unit.m). Nothing outside them:
   the firmware loader at 0xe0100000 is not read. The output holds the unit's GUID and names: keep it in build/. */
static void dump(void) {
    static const struct { UInt32 base, sections; } space[2] = {{0xe0000000, 5}, {0xe0200000, 9}};
    for (int k = 0; k < 2; k++) {
        UInt32 h[18], v; base = space[k].base; if (rd(0, h, space[k].sections * 2)) { puts("read failed"); return; }
        for (UInt32 i = 0; i < space[k].sections * 2; i++) printf("%08x %08x\n", base + i * 4, h[i]);
        for (UInt32 i = 0; i < space[k].sections; i++) for (UInt32 j = 0; j < h[2 * i + 1] && j < 0x2000 && h[2 * i] < 0x4000; j += 128) {   /* in blocks: one by one took 12 s, and the Agent cannot open the unit meanwhile */
            UInt32 q[128], n = h[2 * i + 1] - j < 128 ? h[2 * i + 1] - j : 128, size = n * 4, at = (h[2 * i] + j) * 4; FWAddress a; memset(&a, 0, sizeof a); a.addressHi = 0xffff; a.addressLo = base + at;
            if ((*dev)->Read(dev, svc, &a, q, &size, kFWDontFailOnReset, 0) || size != n * 4) { printf("# section %u stops at %08x\n", i, base + at); break; }
            for (UInt32 x = 0; x < n; x++) if ((v = OSSwapBigToHostInt32(q[x]))) printf("%08x %08x\n", base + at + x * 4, v);
        }
    }
}

/* What moves in the unit while somebody turns its volume knob? Compares the registers with the first reading, for some seconds, and prints each change.
   Left out: the peak levels, which always move, and the routing tables. The unit is let go between two readings, for the Agent. */
static void watch(int seconds) {
    static const struct { UInt32 base; int section; } part[] = {{0xe0000000, 0}, {0xe0000000, 1}, {0xe0000000, 2}, {0xe0000000, 3}, {0xe0000000, 4}, {0xe0200000, 0}, {0xe0200000, 1}, {0xe0200000, 2}, {0xe0200000, 7}, {0xe0200000, 8}};
    enum { Parts = sizeof part / sizeof *part, Most = 512 }; static UInt32 was[Parts][Most], at[Parts], size[Parts]; static char known[Parts][Most / 128];
    for (int i = 0; i < Parts; i++) { UInt32 h[2]; base = part[i].base; if (!rd(part[i].section * 8, h, 2) && h[0] < 0x4000) { at[i] = h[0] * 4; size[i] = h[1] < Most ? h[1] : Most; } }
    int passes = 0, busy = 0, changes = 0, failed = 0; time_t end = time(NULL) + seconds; printf("turn the knob now, all the way down and up, for %d s\n", seconds); fflush(stdout);
    for (int open = 1; time(NULL) < end; usleep(60000)) {
        if (!open && (*dev)->Open(dev)) { busy++; continue; }
        for (int i = 0; i < Parts; i++) for (UInt32 j = 0; j < size[i]; j += 128) {
            UInt32 q[128], n = size[i] - j < 128 ? size[i] - j : 128, bytes = n * 4; FWAddress a; memset(&a, 0, sizeof a); a.addressHi = 0xffff; a.addressLo = part[i].base + at[i] + j * 4;
            if ((*dev)->Read(dev, svc, &a, q, &bytes, kFWDontFailOnReset, 0) || bytes != n * 4) { failed++; continue; }
            for (UInt32 x = 0; x < n; x++) { UInt32 v = OSSwapBigToHostInt32(q[x]), *w = &was[i][j + x]; if (known[i][j / 128] && v != *w && changes++ < 200) printf("%5.1f s  %08x: %08x to %08x\n", (double)seconds - (end - time(NULL)), a.addressLo + x * 4, *w, v); *w = v; }
            known[i][j / 128] = 1;
        }
        fflush(stdout); passes++; (*dev)->Close(dev); open = 0;
    }
    int blocks = 0; for (int i = 0; i < Parts; i++) for (int j = 0; j < Most / 128; j++) blocks += known[i][j];
    printf("%d readings of %d blocks, %d blocks failed, unit busy %d times, %d changes\n", passes, blocks, failed, busy, changes); (*dev)->Open(dev);
}

int main(int argc, char **argv) {
    CFMutableDictionaryRef m = IOServiceMatching("IOFireWireDevice"); int id = 16;
    io_iterator_t it; IOServiceGetMatchingServices(kIOMasterPortDefault, m, &it);
    while ((svc = IOIteratorNext(it))) {
        CFTypeRef p = IORegistryEntryCreateCFProperty(svc, CFSTR("Model_ID"), NULL, 0); int v = 0;
        if (p) { CFNumberGetValue(p, kCFNumberIntType, &v); CFRelease(p); }
        if (v == id) break;
        IOObjectRelease(svc);
    }
    if (!svc) { puts("no ProFire 2626"); return 1; }
    atexit(leave); SInt32 sc; IOReturn r;
    if ((r = IOCreatePlugInInterfaceForService(svc, kIOFireWireLibTypeID, kIOCFPlugInInterfaceID, &plug, &sc))) { printf("plug-in %#x\n", r); return 1; }
    (*plug)->QueryInterface(plug, CFUUIDGetUUIDBytes(kIOFireWireDeviceInterfaceID), (void **)&dev);
    if (!dev) { puts("no interface"); return 1; }

    if ((r = (*dev)->Open(dev))) { printf("open: %#x\n", r); return 1; }    /* as the ProFire Agent does for each access */

    if (argc > 1 && !strcmp(argv[1], "live")) { live(); return 0; }
    if (argc > 1 && !strcmp(argv[1], "dump")) { dump(); return 0; }
    if (argc > 1 && !strcmp(argv[1], "watch")) { watch(argc > 2 ? atoi(argv[2]) : 20); return 0; }
    UInt32 s[18];                                                  /* nine sections: offset, size, in quadlets */
    if ((r = rd(0, s, 18))) { printf("read: %#x\n", r); return 1; }
    const char *nm[9] = {"capability", "command", "mixer", "peak", "new routing", "new stream", "current config", "standalone", "application"};
    for (int i = 0; i < 9; i++) printf("%-15s offset %#07x size %#x\n", nm[i], s[2 * i] * 4, s[2 * i + 1] * 4);
    UInt32 cur = s[12] * 4, mix = s[4] * 4, q[300];
    static const struct { const char *n; UInt32 o; } rate[3] = {{"low (44.1, 48)", 0}, {"mid (88.2, 96)", 0x2000}, {"high (176.4, 192)", 0x4000}};
    for (int k = 0; k < 3; k++) {
        if ((r = rd(cur + rate[k].o, q, 1))) { printf("router: %#x\n", r); continue; }
        UInt32 n = q[0]; printf("\nrouter %s: %u entries\n", rate[k].n, n); if (n > 128) continue;
        if (rd(cur + rate[k].o + 4, q, n)) continue;
        for (UInt32 i = 0; i < n; i++) { int d = q[i] & 255, c = q[i] >> 8 & 255; printf("  %s:%d <- %s:%d%s", dst(d >> 4), d & 15, src(c >> 4), c & 15, i % 4 == 3 ? "\n" : ""); }
        puts("");
        if (!rd(cur + rate[k].o + 0x1000, q, 2)) printf("streams: to computer %u, from computer %u\n", q[0], q[1]);
    }
    if (!rd(mix + 4, q, 288)) {
        puts("\nmixer, not zero (output <- input: value, 0x4000 = 0 dB):"); int c = 0;
        for (int o = 0; o < 16; o++) for (int i = 0; i < 18; i++) if (q[o * 18 + i]) { printf("  %d<-%d:%#x", o, i, q[o * 18 + i]); if (++c % 8 == 0) puts(""); }
        printf("\n%d of 288\n", c);
    }
    return 0;
}
