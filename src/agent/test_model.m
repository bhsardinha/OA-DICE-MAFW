/* Offline checks of ProFireModel.m. The expected values are worked out by hand from the port maps and docs/2626-manual-reference.md. */
#import "ProFireModel.h"
#import "ProFireSettings.h"
#include <stdio.h>
static int bad; 
#define CHECK(x) do { if (!(x)) { bad++; printf("FAILED line %d: %s\n", __LINE__, #x); } } while (0)
static uint32_t srcOf(const PFRouting *r, uint32_t dst) { for (uint32_t i = 0; i < r->count; i++) if ((r->route[i] & 0xff) == dst) return r->route[i] >> 8; return 0xfff; }
static NSDictionary *with(NSDictionary *s, NSDictionary *general) { return PFMergeSettings(s, @{@"generalSettings": general}); }

int main(int argc, char **argv) { @autoreleasepool {
    if (argc < 2) return 2;
    NSDictionary *f = [NSDictionary dictionaryWithContentsOfFile:[@(argv[1]) stringByAppendingString:@"/ProFire 2626 factory settings.plist"]];
    NSDictionary *s = [NSDictionary dictionaryWithContentsOfFile:[@(argv[1]) stringByAppendingString:@"/ProFire 610 factory settings.plist"]];
    CHECK(f && s);
    PFRouting r = PFMakeRouting(f, PF2626, 44100);
    CHECK(r.count == 26 + 26 + 18 + 2); CHECK(r.in[0] == 16 && r.in[1] == 10 && r.out[0] == 16 && r.out[1] == 10);
    CHECK(r.route[0] == 0x50b0 && r.route[7] == 0x57b7 && r.route[8] == 0x10b8 && r.route[15] == 0x17bf && r.route[16] == 0x18c0 && r.route[24] == 0x00c8);
    CHECK(srcOf(&r, 0x50) == 0x20 && srcOf(&r, 0x51) == 0x21);         /* analog out 1/2: Mixer Out */
    CHECK(srcOf(&r, 0x52) == 0xb2 && srcOf(&r, 0x57) == 0xb7);         /* analog out 3-8: returns 3-8 */
    CHECK(srcOf(&r, 0x10) == 0xb8 && srcOf(&r, 0x18) == 0xc0 && srcOf(&r, 0x00) == 0xc8);  /* ADAT A: 9, ADAT B: 17, coax: 25 */
    CHECK(srcOf(&r, 0x20) == 0x50 && srcOf(&r, 0x28) == 0x10 && srcOf(&r, 0x30) == 0xb0 && srcOf(&r, 0x31) == 0xb1);       /* mixer 17/18: returns 1/2 */
    PFRouting d = PFMakeRouting(with(f, @{@"outputRoutingPair1": @15}), PF2626, 44100); CHECK(srcOf(&d, 0x50) == 0xb0 && srcOf(&d, 0x51) == 0xb1);
    d = PFMakeRouting(with(f, @{@"outputRoutingPair1": @28, @"outputRoutingPair2": @0}), PF2626, 44100); CHECK(srcOf(&d, 0x50) == 0x22 && srcOf(&d, 0x52) == 0xfe);
    d = PFMakeRouting(with(f, @{@"activeSoftwareReturns": @2}), PF2626, 44100); CHECK(srcOf(&d, 0x52) == 0xf0 && d.out[0] == 2 && d.out[1] == 0);
    d = PFMakeRouting(with(f, @{@"opticalPortBMode": @1}), PF2626, 44100);
    CHECK(d.in[0] == 16 && d.in[1] == 4 && d.out[1] == 4 && srcOf(&d, 0x06) == 0x22 && srcOf(&d, 0x18) == 0xfff && srcOf(&d, 0xc0) == 0x06);
    r = PFMakeRouting(f, PF2626, 96000); CHECK(r.in[0] == 16 && r.in[1] == 2 && r.out[0] == 16 && r.out[1] == 2 && srcOf(&r, 0xbc) == 0x14 && srcOf(&r, 0x14) == 0xc0);
    r = PFMakeRouting(f, PF2626, 192000); CHECK(r.in[0] == 8 && r.in[1] == 6 && r.out[0] == 8 && r.out[1] == 6 && srcOf(&r, 0xc0) == 0x10 && srcOf(&r, 0xc2) == 0x12);

    /* Mono: one side swapped, one source for many, none, a loopback, the mix to the computer. The channel counts stay. */
    d = PFMakeRouting(with(f, @{PFOutputKey(3): @32, PFOutputKey(4): @31, PFOutputKey(5): @1, PFOutputKey(6): @1, PFOutputKey(7): @(PFMonoNone), PFInputKey(1): @29, PFInputKey(26): @70, PFInputKey(17): @69, PFInputKey(2): @(PFMonoNone)}), PF2626, 44100);
    r = PFMakeRouting(f, PF2626, 44100); CHECK(srcOf(&d, 0x52) == 0xb3 && srcOf(&d, 0x53) == 0xb2 && srcOf(&d, 0x54) == 0x50 && srcOf(&d, 0x55) == 0x50 && srcOf(&d, 0x56) >> 4 == 0xf && srcOf(&d, 0x57) == 0xb7);
    CHECK(srcOf(&d, 0xb0) == 0xb0 && srcOf(&d, 0xb1) >> 4 == 0xf && srcOf(&d, 0xb2) == 0x52 && srcOf(&d, 0xc0) == 0x20 && srcOf(&d, 0xc9) == 0x21 && d.count == r.count && !memcmp(d.in, r.in, sizeof r.in) && !memcmp(d.out, r.out, sizeof r.out));
    CHECK(PFOutputSource(f[@"generalSettings"], 1) == 69 && PFOutputSource(f[@"generalSettings"], 2) == 70 && PFOutputSource(f[@"generalSettings"], 3) == 31); int order[26]; CHECK(PFInputOrder(f[@"generalSettings"], 44100, order) == 26 && order[0] == 1 && order[8] == 9 && order[25] == 26);
    d = PFMakeRouting(with(f, @{PFOutputKey(1): @13}), PF2626, 96000); CHECK(srcOf(&d, 0x50) >> 4 == 0xf); CHECK(PFMonoDefaults().count == 54 && [PFSourceName(29) isEqual:@"DAW 1"] && [PFSourceName(56) isEqual:@"Aux 1 R"] && [PFSourceName(24) isEqual:@"ADAT B 8"]);
    CHECK([PFMakeChannelNames(with(f, @{PFInputKey(1): @29}), PF2626, 44100)[@"IOAudioEngineChannelNames"][@"InputChannel1"] isEqual:@"Input DAW 1"]);
    srandom(3); for (int i = 0; i < 300; i++) {                          /* whatever the settings: it fits, no destination is fed twice */
        NSMutableDictionary *g = [NSMutableDictionary dictionary]; for (NSString *k in PFMonoDefaults()) g[k] = @(random() % 100); g[@"opticalPortBMode"] = @(i & 1); d = PFMakeRouting(with(f, g), PF2626, (int[]){44100, 96000, 192000}[i % 3]); CHECK(d.count <= PFMaxRoutes);
        for (uint32_t x = 0; x < d.count; x++) for (uint32_t y = 0; y < x; y++) CHECK((d.route[x] & 0xff) != (d.route[y] & 0xff));
    }

    for (int i = 0; i < 2; i++) {                                       /* mute: every output, nothing else */
        NSDictionary *x = i ? s : f; int m = i ? PF610 : PF2626; r = PFMakeRouting(x, m, 44100); d = PFMakeRouting(with(x, @{PFMuteKey: @1}), m, 44100); int outs = 0;
        for (uint32_t j = 0; j < r.count; j++) { uint32_t b = r.route[j] >> 4 & 0xf; if (b < 2 || b == 4 || b == 5) { outs++; CHECK(d.route[j] == (0xff00 | (r.route[j] & 0xff))); } else CHECK(d.route[j] == r.route[j]); }
        CHECK(outs == (i ? 10 : 26) && !memcmp(d.in, r.in, sizeof r.in) && !memcmp(d.out, r.out, sizeof r.out));
    }

    uint32_t q[PFMixerSize]; PFMakeMixer(f, PF2626, 44100, q);
    CHECK(q[16] == 16384 && q[18 + 16] == 0 && q[17] == 0 && q[18 + 17] == 16384);                    /* returns 1/2, hard left and right, 0 dB */
    CHECK(q[0] > 11580 && q[0] < 11590 && q[18] > 11580 && q[18] < 11590);                            /* centre: -3 dB each side */
    int aux = 0; for (int i = 36; i < PFMixerSize; i++) aux += q[i] > 1; CHECK(aux == 0);
    NSMutableDictionary *m = [f mutableCopy]; NSMutableArray *p = [f[@"channelPairs"] mutableCopy]; p[0] = PFMergeSettings(p[0], @{@"soloL": @1, @"aux1L": @0}); p[8] = PFMergeSettings(p[8], @{@"muteR": @1}); m[@"channelPairs"] = p;
    PFMakeMixer(m, PF2626, 44100, q); CHECK(q[0] && !q[1] && !q[16] && !q[18 + 17] && q[36] > 11580);
    PFMakeMixer(with(m, @{@"auxMute1": @1}), PF2626, 44100, q); CHECK(!q[36]);

    uint32_t a[4], t[5]; PFMakeApplication(f, a); CHECK(a[0] == 1 && a[1] == 3);                      /* the unit read 3 after the factory reset */
    PFMakeStandalone(f, t); CHECK(t[0] == 12 && t[2] == 0 && t[4] == 1);
    PFMakeStandalone(with(f, @{@"standaloneSampleRate": @192000, @"standaloneSMUXMode": @2}), t); CHECK(t[2] == 2 && t[4] == 6);

    r = PFMakeRouting(s, PF610, 44100); CHECK(r.count == 6 + 10 + 16 + 10 && r.in[0] == 6 && r.out[0] == 10 && srcOf(&r, 0x40) == 0x20 && srcOf(&r, 0x42) == 0x22 && srcOf(&r, 0x00) == 0x28 && srcOf(&r, 0xb4) == 0x00);
    r = PFMakeRouting(s, PF610, 192000); CHECK(srcOf(&r, 0x40) == 0x20 && srcOf(&r, 0x42) == 0x22 && srcOf(&r, 0x44) == 0xb4 && srcOf(&r, 0x00) == 0xb8);
    PFMakeMixer(s, PF610, 44100, q); CHECK(q[6] == 16384 && q[18 + 7] == 16384);

    NSDictionary *n = PFMakeChannelNames(f, PF2626, 44100), *names = n[@"IOAudioEngineChannelNames"];
    CHECK(n.count == 3 && names.count == 52 && [names[@"InputChannel1"] isEqual:@"Input Analog 1"] && [names[@"InputChannel9"] isEqual:@"Input ADAT Port A 1"] && [names[@"InputChannel17"] isEqual:@"Input ADAT Port B 1"] && [names[@"InputChannel26"] isEqual:@"Input S/PDIF Coax 2"] && [names[@"OutputChannel26"] isEqual:@"Output SWReturn 26"]);
    CHECK([n[@"IOAudioEngineChannelNumberNames"][@"InputChannel10"] isEqual:@"2"] && [n[@"IOAudioEngineChannelCategoryNames"][@"InputChannel10"] isEqual:@"Input ADAT Port A"]);
    n = PFMakeChannelNames(with(f, @{@"opticalPortBMode": @1}), PF2626, 96000); CHECK([n[@"IOAudioEngineChannelNames"][@"InputChannel13"] isEqual:@"Input S/PDIF Port B 1"] && [n[@"IOAudioEngineChannelNames"][@"InputChannel15"] isEqual:@"Input S/PDIF Coax 1"]);
    CHECK([PFMakeChannelNames(s, PF610, 44100)[@"IOAudioEngineChannelNames"][@"InputChannel6"] isEqual:@"Input S/PDIF 2"]);

    CHECK(PFExternalRate((uint32_t[]){0, 1, 2, 0}, 0, 44100) == 48000 && PFExternalRate((uint32_t[]){7, 1, 9, 0}, 0, 44100) == 0);       /* coax at 48; no signal */
    CHECK(PFExternalRate((uint32_t[]){5, 1, 1, 0}, 1, 44100) == 88200 && PFExternalRate((uint32_t[]){5, 1, 2, 0}, 2, 44100) == 192000);  /* S/MUX by hand */
    CHECK(PFExternalRate((uint32_t[]){5, 1, 1, 4}, 0, 44100) == 88200 && PFExternalRate((uint32_t[]){6, 1, 1, 8}, 0, 44100) == 176400);  /* S/MUX from the user bits */
    CHECK(PFExternalRate((uint32_t[]){5, 1, 2, 0x10}, 0, 96000) == 96000 && PFExternalRate((uint32_t[]){5, 1, 2, 0x10}, 0, 48000) == 48000 && PFExternalRate((uint32_t[]){5, 1, 4, 4}, 0, 48000) == 192000 && PFExternalRate((uint32_t[]){5, 1, 0, 4}, 0, 48000) == 0);

    CHECK([PFMergeSettings(f, nil) isEqual:f]); CHECK([PFMergeSettings(f, @{@"channelPairs": @"broken"}) isEqual:f]);
    /* The settings file: two programs change different things, one after the other, both from the same old copy. */
    NSString *file = [NSTemporaryDirectory() stringByAppendingFormat:@"test_model.%d.plist", getpid()]; NSError *e;
    NSMutableArray *cp = [f[@"channelPairs"] mutableCopy]; cp[3] = PFMergeSettings(cp[3], @{@"levelL": @-6}); NSMutableDictionary *mine = [f mutableCopy]; mine[@"channelPairs"] = cp;
    NSDictionary *a1 = PFDifference(f, mine), *a2 = PFDifference(f, with(f, @{@"sampleRate": @48000, @"inputChannelOrdering": @[@3, @0, @1, @2]}));
    CHECK(!PFDifference(f, f) && [a1[@"channelPairs"][3] isEqual:@{@"levelL": @-6}] && [a1[@"channelPairs"][0] count] == 0 && !a1[@"generalSettings"] && [a2[@"generalSettings"] count] == 2);
    CHECK([PFMergeSettings(f, a1) isEqual:mine]);
    CHECK(PFChangeSettings(file, a1, &e)); NSString *stamp = PFFileStamp(file); CHECK(stamp && PFChangeSettings(file, a2, &e) && ![stamp isEqual:PFFileStamp(file)]);
    CHECK([PFMergeSettings(f, PFReadSettings(file)) isEqual:PFMergeSettings(mine, a2)]);
    [@"junk" writeToFile:file atomically:YES encoding:NSUTF8StringEncoding error:NULL]; CHECK(PFChangeSettings(file, a2, &e) && [PFReadSettings(file) isEqual:a2]);
    CHECK([[NSString stringWithContentsOfFile:[file stringByAppendingString:@".damaged"] encoding:NSUTF8StringEncoding error:NULL] isEqual:@"junk"]);
    unlink(file.fileSystemRepresentation); unlink([file stringByAppendingString:@".damaged"].fileSystemRepresentation);

    uint16_t pk[PFMeters]; int lv[PFShownMeters]; uint32_t section[72]; PFRouting pr = PFMakeRouting(f, PF2626, 44100);         /* found by destination, whatever stands around them */
    for (uint32_t i = 0; i < 72; i++) section[i] = pr.route[i] | (i >= 52 ? (i - 51) << 16 : 0xfff0000); PFFindPeaks(section, 72, pk); for (int i = 0; i < PFMeters; i++) CHECK(pk[i] == (i < PFShownMeters ? i + 1 : 0));
    for (int i = 0; i < PFMeters; i++) pk[i] = 2048; pk[1] = 0; pk[2] = 4095; PFMeterLevels(pk, f, PF2626, 0, lv); CHECK(lv[0] == -6 && lv[1] == -64 && lv[2] == 0 && lv[19] == -6);
    NSMutableDictionary *pf = [with(f, @{@"metersPostFader": @1}) mutableCopy]; NSMutableArray *pc = [f[@"channelPairs"] mutableCopy]; pc[0] = PFMergeSettings(pc[0], @{@"levelL": @-20}); pc[2] = PFMergeSettings(pc[2], @{@"muteR": @1}); pf[@"channelPairs"] = pc;
    PFMeterLevels(pk, pf, PF2626, 0, lv); CHECK(lv[0] <= -28 && lv[0] >= -30 && lv[4] <= -8 && lv[5] == -64 && lv[18] == -6);
    pr = PFMakeRouting(s, PF610, 44100); for (uint32_t i = 0; i < pr.count; i++) section[i] = pr.route[i] | (i >= 16 ? (i - 15) << 16 : 0xfff0000); PFFindPeaks(section, pr.count, pk);      /* the 610: 16 inputs, five outputs */
    for (int i = 0; i < 16; i++) CHECK(pk[i] == i + 1); CHECK(!pk[16] && !pk[17]); for (int i = 0; i < 10; i++) CHECK(pk[18 + i] == 17 + i);
    for (int i = 0; i < 10; i++) pk[18 + i] = (uint16_t)(4095 >> i / 2); for (int m = 0; m < 5; m++) { PFMeterLevels(pk, s, PF610, m, lv); CHECK(lv[18] == -6 * m && lv[19] == -6 * m); }
    NSDictionary *hi = with(s, @{@"sampleRate": @192000, @"activeMixerAt192kHz1": @3, @"activeMixerAt192kHz2": @1}); const int at192[5] = {-64, -6, -64, 0, -64}; for (int m = 0; m < 5; m++) { PFMeterLevels(pk, hi, PF610, m, lv); CHECK(lv[18] == at192[m]); }
    PFMakeMixer(hi, PF610, 192000, q); CHECK(q[12] == 16384 && q[2 * 18 + 8] == 16384 && q[3 * 18 + 9] == 16384 && !q[4 * 18 + 10]);      /* mixer78 plays returns 7/8 on the first pair, mixer34 returns 3/4 on the second */
    { NSMutableDictionary *m34 = [s[@"mixer34"] mutableCopy]; NSMutableArray *c = [m34[@"channelPairs"] mutableCopy]; c[0] = PFMergeSettings(c[0], @{@"soloL": @1}); m34[@"channelPairs"] = c; NSDictionary *one = PFMergeSettings(with(s, @{@"metersPostFader": @1}), @{@"mixer34": m34});
      for (int i = 0; i < 18; i++) pk[i] = 4095; PFMeterLevels(pk, one, PF610, 1, lv); CHECK(lv[8] == -64); PFMeterLevels(pk, one, PF610, 0, lv); CHECK(lv[6] >= -1 && lv[8] == -64 && lv[0] == -64); PFMeterLevels(pk, s, PF610, 0, lv); CHECK(lv[8] == 0); }      /* a solo belongs to its mixer */
    PFPublishPeaks(77, pk); uint16_t back[PFMeters]; CHECK(PFReadPeaks(77, back) && !memcmp(back, pk, sizeof pk) && !PFReadPeaks(78, back)); usleep(600000); CHECK(!PFReadPeaks(77, back));

    __block uint32_t got[PFMixerSize] = {0}; __block int came = 0; uint32_t *out = got; CHECK(!PFSendMixer(0x7e57, q));               /* the direct line for faders */
    @autoreleasepool { id line = PFListenForMixer(0x7e57, ^(const uint32_t *c) { memcpy(out, c, sizeof q); came++; }); PFMakeMixer(f, PF2626, 48000, q); CHECK(line && PFSendMixer(0x7e57, q)); CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false); CHECK(came == 1 && !memcmp(got, q, sizeof q));
        q[5] = 0x4001; PFSendMixer(0x7e57, q); CFRunLoopRunInMode(kCFRunLoopDefaultMode, 0.1, false); CHECK(came == 1); line = nil; }
    CHECK(!PFSendMixer(0x7e57, q));

    int models[] = {PF2626, PF610}, rates[] = {44100, 48000, 88200, 96000, 176400, 192000};       /* every table fits, and no destination is fed twice */
    for (int i = 0; i < 2; i++) for (int j = 0; j < 6; j++) {
        r = PFMakeRouting(i ? s : f, models[i], rates[j]); CHECK(r.count <= PFMaxRoutes);
        for (uint32_t x = 0; x < r.count; x++) for (uint32_t y = 0; y < x; y++) CHECK((r.route[x] & 0xff) != (r.route[y] & 0xff));
    }
    puts(bad ? "model tests FAILED" : "model tests passed"); return bad != 0;
} }
