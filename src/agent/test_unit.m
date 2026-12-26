/* A ProFire 2626 made of memory, to test ProFireUnit.m without the interface. It knows what we have read in the real one: the sections, "load router", the
   routing in use as the peak section shows it, the return to the standalone routing. It proves what the Agent sends and when; not the sound, not the timing,
   not the driver. The layout of the sections is made up: the Agent has to follow the offsets it reads, wherever they point. */
#import "ProFireUnit.h"
#import "ProFireModel.h"
#include <stdio.h>

enum { Driver = 0xe0000000, Extended = 0xe0200000, Quads = 0x4000, Global = 0x10, External = 0x100 };
enum { Command = 0x40, Mixer = 0x80, Peak = 0x400, NewRouting = 0x600, Current = 0x1000, Standalone = 0x3000, Application = 0x3010 };

@interface ProFireUnit (Outside)
- (IOReturn)with:(IOReturn (^)(void))work;
- (IOReturn)read:(uint32_t)where to:(uint32_t *)q count:(uint32_t)n;
- (IOReturn)write:(const uint32_t *)q count:(uint32_t)n to:(uint32_t)where;
@end

@interface FakeUnit : ProFireUnit { @public uint32_t low[Quads], ext[Quads]; UInt32 generation; int routers, streams, mixerWrites, mixerQuads, stray, dead, busy; BOOL open; uint32_t biggestStep; } @end
@implementation FakeUnit
- (instancetype)init {
    if (!(self = [super initWithoutDriver:PF2626 guid:0xd6c0404fffffULL])) return nil;
    low[0] = Global; low[1] = 0x60; low[6] = External; low[7] = 4; low[Global + 0x5c / 4] = 44100; low[Global + 0x54 / 4] = 1 | 1 << 8;
    const uint32_t sections[18] = {8, 8, Command, 2, Mixer, PFMixerSize + 1, Peak, 0x100, NewRouting, 0x100, 0x3800, 0x100, Current, 0x1800, Standalone, 5, Application, 4};
    memcpy(ext, sections, sizeof sections); for (int i = 0; i < PFMixerSize; i++) ext[Mixer + 1 + i] = 0xffff;
    for (int b = 0; b < 3; b++) { uint32_t *c = ext + Current + (0x1000 + b * 0x2000) / 4; c[0] = c[1] = 1; c[2] = 10; c[2 + 0x43] = 16; }
    [self standalone]; return self;
}
- (void)standalone { for (uint32_t i = 0; i < 8; i++) { ext[Peak + i] = (0x50 | i) << 8 | 0x10 | i; ext[Peak + 8 + i] = (0x10 | i) << 8 | 0x50 | i; } }
- (IOReturn)with:(IOReturn (^)(void))work { if (dead) return kIOReturnNoDevice; if (busy) return kIOReturnExclusiveAccess; open = YES; IOReturn r = work(); open = NO; return r; }
- (UInt32)busGeneration { return generation; }
- (uint32_t *)at:(uint32_t)a count:(uint32_t)n { if (!open) stray++; uint32_t *m = a >= Extended ? ext : low, i = (a - (a >= Extended ? Extended : Driver)) / 4; if (i + n <= Quads) return m + i; stray++; return NULL; }
- (IOReturn)read:(uint32_t)a to:(uint32_t *)q count:(uint32_t)n { uint32_t *m = [self at:a count:n]; if (!m) return kIOReturnBadArgument; memcpy(q, m, n * 4); return 0; }
- (IOReturn)write:(const uint32_t *)q count:(uint32_t)n to:(uint32_t)a {
    uint32_t *m = [self at:a count:n]; if (!m) return kIOReturnBadArgument;
    uint32_t i = (uint32_t)(m - ext); BOOL allowed = m >= ext && m < ext + Quads && ((i == Command && n == 1) || (i >= Mixer && i + n <= Mixer + 1 + PFMixerSize) || (i >= NewRouting && i + n <= NewRouting + 0x100) || (i >= Standalone && i + n <= Application + 4));
    if (!allowed) { stray++; return kIOReturnNotPermitted; }           /* the firmware loader is among what is refused */
    if (i >= Mixer && i < Peak) { mixerWrites++; mixerQuads += n; for (uint32_t k = 0; k < n; k++) if (m[k] <= 0x4000 && abs((int)q[k] - (int)m[k]) > (int)biggestStep) biggestStep = abs((int)q[k] - (int)m[k]); }
    memcpy(m, q, n * 4);
    if (i == Command) {                                                 /* 0x80000000 | rate ranges | 1: anything else would be a wrong command */
        if ((*q & 0xffff) != 1 || !(*q & 0x70000)) stray++;
        routers++; int rate = low[Global + 0x5c / 4], band = rate <= 48000 ? 0 : rate <= 96000 ? 1 : 2;
        if (*q >> 16 & 1 << band) memcpy(ext + Peak, ext + NewRouting + 1, ext[NewRouting] * 4);
        m[0] &= 0x7fffffff; m[1] = 0;
    }
    return 0;
}
- (IOReturn)tellDriver:(NSString *)key value:(NSArray *)v {
    if (![key isEqual:@"MADICENewStreamConfig"]) return 0;
    streams++; for (int b = 0; b < 3; b++) { uint32_t q[0x10e]; [v[b] getBytes:q length:sizeof q]; for (int i = 0; i < 0x10e; i++) ext[Current + (0x1000 + b * 0x2000) / 4 + i] = OSSwapBigToHostInt32(q[i]); }
    return 0;
}
- (uint32_t)sourceOf:(uint32_t)dst { for (int i = 0; i < 128; i++) if ((ext[Peak + i] & 0xff) == dst) return ext[Peak + i] >> 8 & 0xff; return 0xfff; }
@end

static int bad, n;
#define CHECK(x) do { n++; if (!(x)) { bad++; printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)
static NSDictionary *with(NSDictionary *s, NSDictionary *general) { return PFMergeSettings(s, @{@"generalSettings": general}); }

int main(int argc, char **argv) { @autoreleasepool {
    if (argc < 2) return 2;
    NSDictionary *f = [NSDictionary dictionaryWithContentsOfFile:[@(argv[1]) stringByAppendingString:@"/ProFire 2626 factory settings.plist"]]; FakeUnit *u = [FakeUnit new]; uint32_t mix[PFMixerSize];
    CHECK([u sourceOf:0x50] == 0x10); [u check]; CHECK(!u.loaded && !u->routers);                      /* without settings nothing is sent */
    u.settings = f; [u check]; CHECK(u.loaded && u.locked && u->routers == 3 && u->streams == 1 && [u sourceOf:0x50] == 0x20 && [u sourceOf:0x52] == 0xb2);
    PFMakeMixer(f, PF2626, 44100, mix); CHECK(!memcmp(mix, u->ext + Mixer + 1, sizeof mix)); CHECK(u->ext[Application + 1] == 3 && u->ext[Standalone] == 12);
    int m = u->mixerWrites; [u check]; [u check]; CHECK(u->routers == 3 && u->mixerWrites == m && u->streams == 1);        /* then it only looks */

    NSDictionary *s = with(f, @{@"outputRoutingPair1": @15}); [u changeSettings:s]; [u check]; CHECK([u sourceOf:0x50] == 0xb0 && [u sourceOf:0x51] == 0xb1 && u->routers == 6 && u->mixerWrites == m && u->streams == 1 && u.loaded);
    [u changeSettings:s]; [u check]; CHECK(u->routers == 6);                                           /* the same again: nothing sent */
    NSMutableDictionary *t = [s mutableCopy]; NSMutableArray *p = [s[@"channelPairs"] mutableCopy]; p[0] = PFMergeSettings(p[0], @{@"levelL": @-20}); t[@"channelPairs"] = p; u->biggestStep = 0;
    [u changeSettings:t]; [u check]; PFMakeMixer(t, PF2626, 44100, mix); CHECK(u->routers == 6 && u->mixerWrites > m && u->biggestStep <= 0x400 && !memcmp(mix, u->ext + Mixer + 1, sizeof mix));     /* a fader leaves the router alone */

    for (int i = 0; i < 72; i++) if ((u->ext[Peak + i] & 0xff) == 0x23) u->ext[Peak + i] |= 0x800 << 16;
    uint16_t pk[PFMeters]; CHECK([u readPeaks:pk] && pk[3] == 0x800 && pk[2] == 0); for (int k = 0; k < PFMeters; k++) { for (int i = 0; i < 72; i++) u->ext[Peak + i] &= 0xffff; for (int i = 0; i < 72; i++) { uint32_t d = u->ext[Peak + i] & 0xff; if (d == (uint32_t)(k < PFMixerInputs ? 0x20 + k : 0xf0 + k - PFMixerInputs)) u->ext[Peak + i] |= 0x700 << 16; } CHECK([u readPeaks:pk] && pk[k] == 0x700); } [u check]; CHECK(u->routers == 6);                        /* a level is no difference */

    uint32_t quiet[PFMixerSize] = {0}; u->biggestStep = 0; m = u->mixerWrites; NSTimeInterval at = NSProcessInfo.processInfo.systemUptime; [u setMixer:quiet]; at = NSProcessInfo.processInfo.systemUptime - at;
    CHECK(!memcmp(quiet, u->ext + Mixer + 1, sizeof quiet) && u->biggestStep <= 0x400 && u->routers == 6 && at < 0.1); m = u->mixerWrites; [u setMixer:quiet]; CHECK(u->mixerWrites == m);      /* a mute: short, no large step, nothing twice */
    u->mixerQuads = 0; quiet[0] = 0x100; [u setMixer:quiet]; CHECK(u->mixerWrites == m + 1 && u->ext[Mixer + 1] == 0x100 && u->mixerQuads == 1);       /* a small move of one channel: one write */
    [u changeSettings:PFMergeSettings(t, @{@"masterMixPair": @{@"levelL": @-1}})]; [u check]; [u changeSettings:t]; [u check]; CHECK(!memcmp(mix, u->ext + Mixer + 1, sizeof mix));                    /* the settings have the last word */

    [u changeSettings:with(t, @{PFMuteKey: @1})]; [u check]; for (uint32_t d = 0x50; d < 0x58; d++) CHECK([u sourceOf:d] == 0xff);
    CHECK([u sourceOf:0xb0] == 0x50 && [u sourceOf:0x20] == 0x50 && u->streams == 1); [u changeSettings:t]; [u check]; CHECK([u sourceOf:0x50] == 0xb0);   /* the computer still records while muted */
    { int st = u->streams; [u changeSettings:with(t, @{PFOutputKey(3): @32, PFOutputKey(4): @31, PFInputKey(26): @29})]; [u check]; CHECK([u sourceOf:0x52] == 0xb3 && [u sourceOf:0x53] == 0xb2 && [u sourceOf:0xc9] == 0xb0 && u->streams == st && u.loaded);      /* mono routes and a loopback, the sound goes on */
      [u changeSettings:t]; [u check]; CHECK([u sourceOf:0x52] == 0xb2 && [u sourceOf:0xc9] == 0x01 && u->streams == st); }
    [u changeSettings:with(t, @{@"activeSoftwareReturns": @8})]; [u check]; CHECK(u->streams == 2); [u changeSettings:t]; [u check]; CHECK(u->streams == 3);      /* at once, both times */

    int r = u->routers; [u standalone]; [u check]; CHECK(u->routers == r); [u check]; CHECK(u->routers == r + 3 && [u sourceOf:0x50] == 0xb0);              /* lost: seen twice, then loaded */
    r = u->routers; u->busy = 1; for (int i = 0; i < 8; i++) [u check]; u->busy = 0; [u check]; CHECK(u->routers == r && u.loaded);                       /* held by another program: nothing sent again */
    r = u->routers; u->generation++; [u standalone]; [u check]; CHECK(u->routers == r + 3 && [u sourceOf:0x50] == 0xb0);                                    /* a bus reset: at once */
    r = u->routers; [u standalone]; [u changeSettings:with(t, @{@"outputRoutingPair2": @28})]; [u check]; CHECK([u sourceOf:0x50] == 0xb0 && [u sourceOf:0x52] == 0x22);   /* an edit while it is lost */
    [u standalone]; [u changeSettings:PFMergeSettings(with(t, @{@"outputRoutingPair2": @28}), @{@"masterMixPair": @{@"levelL": @-3}})]; [u check]; [u check]; [u check]; [u check]; CHECK(u.loaded && [u sourceOf:0x50] == 0xb0);   /* a fader while it is lost */
    u->low[Global + 0x5c / 4] = 96000; [u check]; CHECK([u sourceOf:0x58] == 0xfff && [u sourceOf:0x14] == 0xc0 && u.loaded);                                 /* another rate range */
    u->low[Global + 0x54 / 4] = 0; [u check]; CHECK(!u.locked && u.loaded); u->dead = 1; [u check]; CHECK(!u.loaded && !u.locked && u.gone);
    CHECK(!u->stray); printf("unit tests, on a unit made of memory: %d checks, %d wrong\n", n, bad); return bad != 0;
} }
