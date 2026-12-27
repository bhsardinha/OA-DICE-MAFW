/* Checks of ProFireUnit.m on a unit made of memory (EmulatedUnit.h says what that proves). Arguments: the folder of the factory settings, and if there is one
   ASFireWire's report of a real 2626 (build/refs/profire610), which the emulated 2626 must equal. */
#import "EmulatedUnit.h"
#include <stdio.h>

static int bad, n;
@interface ProFireUnit (Outside)
- (IOReturn)with:(IOReturn (^)(void))work;
- (IOReturn)write:(const uint32_t *)q count:(uint32_t)n to:(uint32_t)where;
@end
#define CHECK(x) do { n++; if (!(x)) { bad++; printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)
static NSDictionary *with(NSDictionary *s, NSDictionary *general) { return PFMergeSettings(s, @{@"generalSettings": general}); }

static const uint32_t *streams(EmulatedUnit *u, int band) { return u->ext + u->current + 0x400 + band * 0x800; }
static void test610(NSDictionary *f) {
    uint32_t mix[PFMixerSize]; uint16_t pk[PFMeters]; int dB[PFShownMeters];
    for (int second = 0; second < 2; second++) for (int moved = 0; moved < 2; moved++) {
        EmulatedUnit *u = [[EmulatedUnit alloc] initWithModel:PF610 moved:moved ? 0x300 : 0]; u->listening = YES; u->secondStream = second; if (second) { u->ext[u->current + 0x400 + 0x1000 + 1] = 2; u->ext[u->current + 0x400 + 0x1000 + 2 + 0x43] = 8; u->ext[u->current + 0x400 + 0x1000 + 2 + 0x86] = 2; }
        CHECK([u sourceOf:0x40] == 0xb0 && [u sourceOf:0x00] == 0xb8 && [[u readFirmwareVersion] isEqual:@"1.0.1"]);
        u.settings = f; [u check]; CHECK(u.loaded && u.locked && u->routers == 3 && u->streams == second);       /* one stream each way: as the unit has it, so nothing to tell the driver */
        for (int p = 0; p < 5; p++) CHECK([u sourceOf:p < 4 ? 0x40 + 2 * p : 0] == (uint32_t)(0x20 + 2 * p) && [u sourceOf:p < 4 ? 0x41 + 2 * p : 1] == (uint32_t)(0x21 + 2 * p));
        PFMakeMixer(f, PF610, 48000, mix); CHECK(!memcmp(mix, u->ext + u->mixer + 1, sizeof mix) && u->ext[u->application] == 1 && u->ext[u->standalone] == 12);
        for (int b = 0; b < 2; b++) CHECK(streams(u, b)[0] == 1 && streams(u, b)[1] == 1 && streams(u, b)[2] == 6 && streams(u, b)[2 + 0x43] == 10);
        for (int i = 0; i < 4; i++) [u check]; CHECK(u->routers == 3 && u->streams == second);                 /* also when the unit insists on a second stream: told once, not every time */

        u->level[0xb0] = 4095; u->level[0xb3] = 2048; CHECK([u readPeaks:pk] && pk[6] == 4095 && pk[9] == 2048 && pk[18] == 4095 && pk[19] == 0 && pk[21] == 2048 && !pk[22]);       /* returns 1 and 4, through mixers 1/2 and 3/4 */
        PFMeterLevels(pk, f, PF610, 0, dB); CHECK(dB[6] == 0 && dB[18] == 0 && dB[19] == -64); PFMeterLevels(pk, f, PF610, 1, dB); CHECK(dB[18] == -64 && dB[19] == -6);

        NSDictionary *q = PFMergeSettings(f, @{@"mixer910": @{@"masterMixPair": @{@"muteL": @1}}}); u->biggestStep = 0; int r = u->routers; [u changeSettings:q]; [u check];
        CHECK(u->ext[u->mixer + 1 + 8 * PFMixerInputs + 14] == 0 && u->ext[u->mixer + 1 + 9 * PFMixerInputs + 15] == 0x4000 && u->routers == r && u->biggestStep <= 0x400);        /* S/PDIF's left side */
        [u changeSettings:with(f, @{PFMuteKey: @1})]; [u check]; for (uint32_t d = 0x40; d < 0x48; d++) CHECK([u sourceOf:d] == 0xff); CHECK([u sourceOf:0] == 0xff && [u sourceOf:0xb0] == 0x40); [u changeSettings:f]; [u check];

        NSDictionary *h = with(f, @{@"sampleRate": @192000, @"activeMixerAt192kHz1": @2, @"activeMixerAt192kHz2": @4}); [u changeSettings:h]; [u check]; [u setRate:192000]; u->level[0xb4] = 4095; u->level[0xb0] = 0; u->level[0xb3] = 0; [u check];
        CHECK(u.loaded && [u sourceOf:0x44] == 0x20 && [u sourceOf:0x00] == 0x22 && [u sourceOf:0x40] == 0xb0 && [u sourceOf:0x42] == 0xb2 && [u sourceOf:0x46] == 0xb6);         /* two mixers; the other outputs get the computer */
        CHECK([u readPeaks:pk]); PFMeterLevels(pk, h, PF610, 2, dB); CHECK(dB[18] == 0); PFMeterLevels(pk, h, PF610, 0, dB); CHECK(dB[18] == -64);
        [u setRate:48000]; [u changeSettings:f]; [u check]; CHECK(u.loaded && [u sourceOf:0x46] == 0x26); r = u->routers; u->generation++; [u standAlone]; [u check]; CHECK(u->routers == r + 3 && [u sourceOf:0x40] == 0x20);
        CHECK(!u->stray); uint32_t c = 0x80000005; [u with:^IOReturn { return [u write:&c count:1 to:0xe0100004]; }]; CHECK(u->stray == 1);        /* the emulator does see a firmware command */
    }
}
/* "  26   Ins1:0            <- Avs0:0" under the title of each rate range, and the table of sections */
static void compare(NSString *file) {
    NSString *t = [NSString stringWithContentsOfFile:file encoding:NSUTF8StringEncoding error:NULL]; if (!t) return;
    EmulatedUnit *u = [[EmulatedUnit alloc] initWithModel:PF2626 moved:0]; NSDictionary *blocks = @{@"AES": @0, @"ADAT": @1, @"Ins0": @4, @"Ins1": @5, @"Avs0": @0xb, @"Avs1": @0xc}; int band = -1, section = -1, entries = 0, sizes = 0;
    for (NSString *l in [t componentsSeparatedByString:@"\n"]) {
        char d[16], s[16]; int k, dc, sc; unsigned at, size; char name[32];
        if ([l hasPrefix:@"EAP "]) band = [l hasPrefix:@"EAP CURRENT ROUTER"] ? ([l containsString:@"low"] ? 0 : [l containsString:@"middle"] ? 1 : 2) : -1;
        if ([l hasPrefix:@"general space"]) section = 0; if ([l hasPrefix:@"extension space"]) section = 100;
        if (sscanf(l.UTF8String, "  %31s offset=0x%x (%*x B) size=0x%x", name, &at, &size) == 3 && section >= 0) { int i = section % 100; const uint32_t *q = section < 100 ? u->low : u->ext; CHECK(q[2 * i] == at && q[2 * i + 1] == size); section++; sizes++; }
        if (band >= 0 && sscanf(l.UTF8String, " %d %15[^:]:%d <- %15[^:]:%d", &k, d, &dc, s, &sc) == 5) { uint32_t e = u->ext[u->current + band * 0x800 + 1 + k]; entries++;
            CHECK(e == (uint32_t)(([blocks[@(s)] intValue] << 4 | sc) << 8 | [blocks[@(d)] intValue] << 4 | dc)); }
    }
    CHECK(entries == 52 + 36 + 10 && sizes == 14); for (int b = 0; b < 3; b++) CHECK(u->ext[u->current + b * 0x800] == (b == 0 ? 52u : b == 1 ? 36u : 10u));
    printf("the emulated 2626 against a real one's report: %d routes, %d sections\n", entries, sizes);
}

int main(int argc, char **argv) { @autoreleasepool {
    if (argc < 2) return 2;
    NSDictionary *f = [NSDictionary dictionaryWithContentsOfFile:[@(argv[1]) stringByAppendingString:@"/ProFire 2626 factory settings.plist"]]; EmulatedUnit *u = [[EmulatedUnit alloc] initWithModel:PF2626 moved:0x300]; [u setRate:44100]; [u standAlone]; for (int i = 0; i < PFMixerSize; i++) u->ext[u->mixer + 1 + i] = 0xffff; uint32_t mix[PFMixerSize];
    CHECK([u sourceOf:0x50] == 0x10); [u check]; CHECK(!u.loaded && !u->routers);                      /* without settings nothing is sent */
    u.settings = f; [u check]; CHECK(u.loaded && u.locked && u->routers == 3 && u->streams == 1 && [u sourceOf:0x50] == 0x20 && [u sourceOf:0x52] == 0xb2);
    PFMakeMixer(f, PF2626, 44100, mix); CHECK(!memcmp(mix, u->ext + u->mixer + 1, sizeof mix)); CHECK(u->ext[u->application + 1] == 3 && u->ext[u->standalone] == 12);
    int m = u->mixerWrites; [u check]; [u check]; CHECK(u->routers == 3 && u->mixerWrites == m && u->streams == 1);        /* then it only looks */

    NSDictionary *s = with(f, @{@"outputRoutingPair1": @15}); [u changeSettings:s]; [u check]; CHECK([u sourceOf:0x50] == 0xb0 && [u sourceOf:0x51] == 0xb1 && u->routers == 6 && u->mixerWrites == m && u->streams == 1 && u.loaded);
    [u changeSettings:s]; [u check]; CHECK(u->routers == 6);                                           /* the same again: nothing sent */
    NSMutableDictionary *t = [s mutableCopy]; NSMutableArray *p = [s[@"channelPairs"] mutableCopy]; p[0] = PFMergeSettings(p[0], @{@"levelL": @-20}); t[@"channelPairs"] = p; u->biggestStep = 0;
    [u changeSettings:t]; [u check]; PFMakeMixer(t, PF2626, 44100, mix); CHECK(u->routers == 6 && u->mixerWrites > m && u->biggestStep <= 0x400 && !memcmp(mix, u->ext + u->mixer + 1, sizeof mix));     /* a fader leaves the router alone */

    for (int i = 0; i < 72; i++) if ((u->ext[u->peak + i] & 0xff) == 0x23) u->ext[u->peak + i] |= 0x800 << 16;
    uint16_t pk[PFMeters]; CHECK([u readPeaks:pk] && pk[3] == 0x800 && pk[2] == 0); for (int k = 0; k < PFShownMeters; k++) { for (int i = 0; i < 72; i++) u->ext[u->peak + i] &= 0xffff; for (int i = 0; i < 72; i++) { uint32_t d = u->ext[u->peak + i] & 0xff; if (d == (uint32_t)(k < PFMixerInputs ? 0x20 + k : 0xf0 + k - PFMixerInputs)) u->ext[u->peak + i] |= 0x700 << 16; } CHECK([u readPeaks:pk] && pk[k] == 0x700); } [u check]; CHECK(u->routers == 6);                        /* a level is no difference */

    uint32_t quiet[PFMixerSize] = {0}; u->biggestStep = 0; m = u->mixerWrites; NSTimeInterval at = NSProcessInfo.processInfo.systemUptime; [u setMixer:quiet]; at = NSProcessInfo.processInfo.systemUptime - at;
    if (at >= 0.1) printf("the mute took %.0f ms\n", at * 1000); CHECK(!memcmp(quiet, u->ext + u->mixer + 1, sizeof quiet) && u->biggestStep <= 0x400 && u->routers == 6 && at < 0.1); m = u->mixerWrites; [u setMixer:quiet]; CHECK(u->mixerWrites == m);      /* a mute: short, no large step, nothing twice */
    u->mixerQuads = 0; quiet[0] = 0x100; [u setMixer:quiet]; CHECK(u->mixerWrites == m + 1 && u->ext[u->mixer + 1] == 0x100 && u->mixerQuads == 1);       /* a small move of one channel: one write */
    [u changeSettings:PFMergeSettings(t, @{@"masterMixPair": @{@"levelL": @-1}})]; [u check]; [u changeSettings:t]; [u check]; CHECK(!memcmp(mix, u->ext + u->mixer + 1, sizeof mix));                    /* the settings have the last word */

    [u changeSettings:with(t, @{PFMuteKey: @1})]; [u check]; for (uint32_t d = 0x50; d < 0x58; d++) CHECK([u sourceOf:d] == 0xff);
    CHECK([u sourceOf:0xb0] == 0x50 && [u sourceOf:0x20] == 0x50 && u->streams == 1); [u changeSettings:t]; [u check]; CHECK([u sourceOf:0x50] == 0xb0);   /* the computer still records while muted */
    { int st = u->streams; [u changeSettings:with(t, @{PFOutputKey(3): @32, PFOutputKey(4): @31, PFInputKey(26): @29})]; [u check]; CHECK([u sourceOf:0x52] == 0xb3 && [u sourceOf:0x53] == 0xb2 && [u sourceOf:0xc9] == 0xb0 && u->streams == st && u.loaded);      /* mono routes and a loopback, the sound goes on */
      [u changeSettings:t]; [u check]; CHECK([u sourceOf:0x52] == 0xb2 && [u sourceOf:0xc9] == 0x01 && u->streams == st); }
    [u changeSettings:with(t, @{@"activeSoftwareReturns": @8})]; [u check]; CHECK(u->streams == 2); [u changeSettings:t]; [u check]; CHECK(u->streams == 3);      /* at once, both times */

    int r = u->routers; [u standAlone]; [u check]; CHECK(u->routers == r); [u check]; CHECK(u->routers == r + 3 && [u sourceOf:0x50] == 0xb0);              /* lost: seen twice, then loaded */
    r = u->routers; u->busy = 1; for (int i = 0; i < 8; i++) [u check]; u->busy = 0; [u check]; CHECK(u->routers == r && u.loaded);                       /* held by another program: nothing sent again */
    r = u->routers; u->generation++; [u standAlone]; [u check]; CHECK(u->routers == r + 3 && [u sourceOf:0x50] == 0xb0);                                    /* a bus reset: at once */
    r = u->routers; [u standAlone]; [u changeSettings:with(t, @{@"outputRoutingPair2": @28})]; [u check]; CHECK([u sourceOf:0x50] == 0xb0 && [u sourceOf:0x52] == 0x22);   /* an edit while it is lost */
    [u standAlone]; [u changeSettings:PFMergeSettings(with(t, @{@"outputRoutingPair2": @28}), @{@"masterMixPair": @{@"levelL": @-3}})]; [u check]; [u check]; [u check]; [u check]; CHECK(u.loaded && [u sourceOf:0x50] == 0xb0);   /* a fader while it is lost */
    u->low[u->global + 0x5c / 4] = 96000; [u check]; CHECK([u sourceOf:0x58] == 0xfff && [u sourceOf:0x14] == 0xc0 && u.loaded);                                 /* another rate range */
    u->low[u->global + 0x54 / 4] = 0; [u check]; CHECK(!u.locked && u.loaded); u->dead = 1; [u check]; CHECK(!u.loaded && !u.locked && u.gone);
    CHECK(!u->stray); test610([NSDictionary dictionaryWithContentsOfFile:[@(argv[1]) stringByAppendingString:@"/ProFire 610 factory settings.plist"]]); if (argc > 2) compare(@(argv[2]));
    printf("unit tests, on a unit made of memory: %d checks, %d wrong\n", n, bad); return bad != 0;
} }
