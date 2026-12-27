#import "EmulatedUnit.h"

enum { Driver = 0xe0000000, Extended = 0xe0200000, Loader = 0xe0100000 };
enum { ClockSelect = 0x4c / 4, Enable = 0x50 / 4, Status = 0x54 / 4, ExtendedStatus = 0x58 / 4, Rate = 0x5c / 4, Version = 0x60 / 4, Capabilities = 0x64 / 4, SourceNames = 0x68 / 4 };

@implementation EmulatedUnit { uint32_t _loader[2]; }
static int bandOf(uint32_t rate) { return rate <= 48000 ? 0 : rate <= 96000 ? 1 : 2; }
static int indexOf(int rate) { static const int rates[7] = {32000, 44100, 48000, 88200, 96000, 176400, 192000}; for (int i = 0; i < 7; i++) if (rates[i] == rate) return i; return 2; }
static void text(uint32_t *q, const char *s, size_t most) { memset(q, 0, most); memcpy(q, s, MIN(strlen(s), most - 1)); }      /* a DICE keeps text with the first letter in the low byte */
- (uint32_t *)routerOf:(int)band { return ext + current + band * 0x800; }
- (uint32_t *)streamsOf:(int)band { return ext + current + 0x400 + band * 0x800; }
static void routes(uint32_t *t, uint32_t src, uint32_t dst, int n) { for (int i = 0; i < n; i++) t[++t[0]] = (src + i) << 8 | (dst + i); }

- (instancetype)initWithModel:(int)model moved:(uint32_t)by {
    if (!(self = [super initWithoutDriver:model guid:model == PF610 ? 0xd6c0610000001ULL : 0xd6c0404fffffULL])) return nil;
    BOOL small = model == PF610;
    const uint32_t general[10] = {0x0a, 0x5a, 0x64, 0x8e, 0xf2, 0x11a, 0x20c, 4, 0, 0};                                                /* READ, both */
    memcpy(low, general, sizeof general); global = 0x0a; external = 0x20c; uint32_t *g = low + global;
    g[0] = 0xffc00001; g[2] = 0x40; text(g + 3, small ? "FW610" : "FW2626", 64); g[Enable] = 1; g[ExtendedStatus] = 0x40; g[Version] = 0x01000400;     /* READ, both */
    g[Capabilities] = 0x13f9007f; text(g + SourceNames, "SPDIF\\AES34\\AES56\\TOS\\AES_ANY\\ADAT\\ADAT_AUX\\Word Clock\\Unused\\Unused\\Unused\\Unused\\Internal\\\\", 256);
    low[external] = 12; low[external + 1] = 1; low[external + 2] = 2; low[external + 3] = 0x10;                       /* READ on the 2626 */

    const uint32_t sections[18] = {0x13, 4, 0x17, 2, 0x19, 0x121, 0x13a, 0x80, 0x1ba, 0x81, 0x23b, 0x10e, 0x349, 0x1800, 0x1b49, 0x10, 0x1b59, 4};      /* READ on the 2626, DEDUCED for the 610 */
    for (int i = 0; i < 18; i++) ext[i] = sections[i] + (i % 2 ? 0 : by);
    command = ext[2]; mixer = ext[4]; peak = ext[6]; newRouting = ext[8]; current = ext[12]; standalone = ext[14]; application = ext[16];
    for (int b = 0; b < 3; b++) {                                       /* the routing the unit comes with: 2626 READ; 610 CODE, FFADO's default without its mixer */
        uint32_t *t = [self routerOf:b], *c = [self streamsOf:b]; int adat = b == 0 ? 16 : 8;
        if (small) { routes(t, 0x40, 0xb0, 4); routes(t, 0, 0xb4, 2); routes(t, 0xb0, 0x40, 8); routes(t, 0xb8, 0, 2); }
        else if (b == 2) { routes(t, 0x50, 0x10, 4); routes(t, 0x10, 0x50, 4); routes(t, 0, 0, 2); }
        else { routes(t, 0x50, 0xb0, 8); routes(t, 0, 0xb8, 2); routes(t, 0x10, 0xc0, adat); routes(t, 0xb0, 0x50, 8); routes(t, 0xb8, 0, 2); routes(t, 0xc0, 0x10, adat); }
        c[0] = c[1] = small ? 1 : 2; const uint32_t channels[4] = {small ? 6 : b == 2 ? 8 : 10, small ? 10 : b == 2 ? 6 : adat, b == 2 ? 8 : 10, b == 2 ? 6 : adat};
        for (uint32_t i = 0; i < c[0] + c[1]; i++) { c[2 + i * 0x43] = channels[i]; c[3 + i * 0x43] = i == 0 || i == c[0]; }
    }
    ext[standalone] = small ? 12 : 5; ext[standalone + 1] = 0; ext[standalone + 2] = small ? 0 : 1; ext[standalone + 4] = 2;       /* 2626 READ, one owner's settings */
    [self setRate:48000]; return self;
}
- (void)setRate:(int)rate {
    uint32_t *g = low + global; int i = indexOf(rate); g[Rate] = (uint32_t)rate; g[ClockSelect] = 12 | i << 8; g[Status] = 1 | i << 8;
    uint32_t *t = [self routerOf:bandOf(g[Rate])]; memcpy(ext + peak, t + 1, t[0] * 4);
}
/* The converter tables: the 2626's as read from a unit; the 610's as its guide says (page 24): analog in 1-2 to analog out 1-2 and to S/PDIF, S/PDIF in to analog out 3-4. */
- (void)standAlone {
    if (self.model == PF610) { static const uint32_t t[6] = {0x4040, 0x4141, 0x4000, 0x4101, 0x0042, 0x0143}; memset(ext + peak, 0xff, 128 * 4); memcpy(ext + peak, t, sizeof t); return; }
    for (int i = 0; i < 8; i++) { ext[peak + i] = (0x50u | i) << 8 | 0x10 | i; ext[peak + 8 + i] = (0x10u | i) << 8 | 0x50 | i; }
}
- (uint32_t)sourceOf:(uint32_t)dst { for (int i = 0; i < 128; i++) if ((ext[peak + i] & 0xff) == dst) return ext[peak + i] >> 8 & 0xff; return 0xfff; }

/* Every meter shows its route's source. A mixer output is the sum of its inputs; from 176.4 kHz on only two pairs work (CODE: M-Audio's own note in the 610's panel). */
- (void)measure {
    uint16_t in[PFMixerInputs] = {0}; uint32_t all = low[global + Rate] > 96000 ? 4 : PFMixerOutputs;
    for (int i = 0; i < PFMixerInputs; i++) { uint32_t s = [self sourceOf:0x20 + i]; if (s < 0x100) in[i] = level[s]; }
    for (uint32_t i = 0; i < 128; i++) {
        uint32_t *e = ext + peak + i, s = *e >> 8 & 0xff, v = level[s];
        if (s >> 4 == 2) { double sum = 0; for (int k = 0; k < PFMixerInputs; k++) sum += in[k] * (ext[mixer + 1 + (s & 0xf) * PFMixerInputs + k] / 16384.0); v = (s & 0xf) < all ? (uint32_t)MIN(4095, lround(sum)) : 0; }
        *e = (*e & 0xffff) | v << 16;
    }
}

- (IOReturn)with:(IOReturn (^)(void))work { if (dead) return kIOReturnNoDevice; if (busy) return kIOReturnExclusiveAccess; open = YES; IOReturn r = work(); open = NO; return r; }
- (UInt32)busGeneration { return generation; }
- (uint32_t *)at:(uint32_t)a count:(uint32_t)n { if (!open) stray++; uint32_t *m = a >= Extended ? ext : low, i = (a - (a >= Extended ? Extended : Driver)) / 4; if (i + n <= EmuQuads) return m + i; stray++; return NULL; }
- (IOReturn)read:(uint32_t)a to:(uint32_t *)q count:(uint32_t)n {
    if (a == Loader + 4 && n <= 2) { memcpy(q, _loader, n * 4); return 0; }
    if (a == Loader + 0x2c && n == 7) { const uint32_t v[7] = {(uint32_t)self.model, 0, 0xd6c, 1, self.model == PF610 ? 1 : 10, 0, 0}; memcpy(q, v, sizeof v); return 0; }       /* 2626 READ; 610: the version in M-Audio's package */
    uint32_t *m = [self at:a count:n]; if (!m) return kIOReturnBadArgument;
    if (listening && m < ext + peak + 128 && m + n > ext + peak) [self measure];
    memcpy(q, m, n * 4); return 0;
}
- (IOReturn)write:(const uint32_t *)q count:(uint32_t)n to:(uint32_t)a {
    if (a == Loader + 4 && n == 1 && *q == (0x80000000 | 10)) { _loader[0] = 10; _loader[1] = 0; return 0; }          /* the question for the version; every other command there changes the firmware */
    uint32_t *m = [self at:a count:n]; if (!m) return kIOReturnBadArgument;
    uint32_t i = (uint32_t)(m - ext); BOOL allowed = m >= ext && m < ext + EmuQuads && ((i == command && n == 1) || (i > mixer && i + n <= mixer + 1 + PFMixerSize) || (i >= newRouting && i + n <= newRouting + 0x81)
        || (i >= standalone && i + n <= standalone + 0x10) || (i >= application && i + n <= application + 4));
    if (!allowed) { stray++; return kIOReturnNotPermitted; }
    if (i > mixer && i <= mixer + PFMixerSize) { mixerWrites++; mixerQuads += n; for (uint32_t k = 0; k < n; k++) if (m[k] <= 0x4000 && abs((int)q[k] - (int)m[k]) > (int)biggestStep) biggestStep = abs((int)q[k] - (int)m[k]); }
    memcpy(m, q, n * 4);
    if (i == command) {                                                 /* 0x80000000 | rate ranges | 1: anything else would be a wrong command, the flash ones included */
        if ((*q & 0xffff) != 1 || !(*q & 0x70000)) stray++;
        routers++; for (int b = 0; b < 3; b++) if (*q >> 16 & 1 << b) memcpy([self routerOf:b], ext + newRouting, (ext[newRouting] + 1) * 4);
        int b = bandOf(low[global + Rate]); if (*q >> 16 & 1 << b) memcpy(ext + peak, [self routerOf:b] + 1, ext[newRouting] * 4);
        m[0] &= 0x7fffffff; m[1] = 0;
    }
    return 0;
}
- (IOReturn)tellDriver:(NSString *)key value:(NSArray *)v {
    if (![key isEqual:@"MADICENewStreamConfig"]) return 0;
    streams++;
    for (int b = 0; b < 3; b++) { uint32_t q[0x10e], *c = [self streamsOf:b]; [v[b] getBytes:q length:sizeof q]; for (int i = 0; i < 0x10e; i++) c[i] = OSSwapBigToHostInt32(q[i]); if (b == 2 && secondStream) { c[1] = 2; c[2 + 0x43] = 8; c[2 + 2 * 0x43] = 2; } }
    return 0;
}
@end
