#import "ProFireModel.h"
#include <math.h>

typedef struct { uint32_t first, last, block, channel; } PortMap;
/* Router pair numbers (channel counts in pairs), at 0x179e0, 0x17a70, 0x17b10 and 0x17c68 of the original. */
static const PortMap out48[]  = {{1, 4, 5, 0}, {5, 12, 1, 0}, {13, 13, 0, 0}, {14, 14, 0, 3}, {15, 22, 11, 0}, {23, 27, 12, 0}, {35, 35, 2, 0}, {28, 34, 2, 1}, {0}};
static const PortMap out96[]  = {{1, 4, 5, 0}, {5, 6, 1, 0}, {9, 10, 1, 2}, {13, 13, 0, 0}, {14, 14, 0, 3}, {15, 22, 11, 0}, {23, 27, 12, 0}, {35, 35, 2, 0}, {28, 34, 2, 1}, {0}};
static const PortMap out192[] = {{1, 4, 5, 0}, {5, 5, 1, 0}, {9, 9, 1, 1}, {13, 13, 0, 0}, {14, 14, 0, 3}, {15, 22, 11, 0}, {23, 27, 12, 0}, {35, 35, 2, 0}, {28, 34, 2, 1}, {0}};
static const PortMap out610[] = {{1, 2, 4, 0}, {13, 13, 0, 0}, {15, 19, 11, 0}, {35, 35, 2, 0}, {28, 32, 2, 1}, {0}};
/* Mixer source numbers, at 0x17bb0. */
static const PortMap mixerIn[] = {{1, 8, 5, 0}, {9, 24, 1, 0}, {25, 26, 0, 0}, {27, 28, 0, 6}, {29, 44, 11, 0}, {45, 54, 12, 0}, {0}};

/* ChooseBlockAndChannelFromMixPointMap */
static BOOL lookUp(const PortMap *m, uint32_t n, uint32_t *block, uint32_t *channel) {
    for (; m->first; m++) if (n >= m->first && n <= m->last) { *block = m->block; *channel = n - m->first + m->channel; return YES; }
    return NO;
}
static int num(NSDictionary *d, NSString *key) { return [d[key] intValue]; }
static uint32_t adatChannels(int rate) { return rate <= 48000 ? 8 : rate <= 96000 ? 4 : 2; }
static void add(PFRouting *r, uint32_t src, uint32_t dst) { if (r->count < PFMaxRoutes) r->route[r->count++] = src << 8 | dst; }

/* -[MXDeviceModel validateMixPointsForSampleRate:]: is this pair in use at this rate? */
static BOOL pairIsValid(NSDictionary *g, uint32_t pair, int rate) {
    BOOL to96 = rate <= 96000, to48 = rate <= 48000, spdif = num(g, @"opticalPortBMode") != 0, b = num(g, @"activeInputsOpticalPortB") != 0;
    if (pair == 0) return YES;
    if (pair <= 4) return num(g, @"activeInputsAnalog") != 0;
    if (pair <= 8)  return num(g, @"activeInputsOpticalPortA") != 0 && (pair == 5 || (pair == 6 ? to96 : to48));
    if (pair <= 12) return b && !spdif && (pair == 9 || (pair == 10 ? to96 : to48));
    if (pair == 13) return num(g, @"activeInputsCoaxSPDIF") != 0;
    if (pair == 14) return b && spdif;
    if (pair == 15) return YES;
    if (pair <= 27) return num(g, @"activeSoftwareReturns") > (int)(pair - 15) * 2 && (pair < 22 || (pair < 24 ? to96 : to48));
    return pair == 28 || pair == 35 || (pair < 35 && to96);
}

/* Mono, ours: the unit routes single channels, M-Audio's settings know pairs. A source is numbered 2 * pair - 1 and 2 * pair, which for 1 to 54 is also the
   mixer's own numbering. The pair's setting holds as long as the channel's own (PFOutputKey, PFInputKey) is 0. */
NSString *PFOutputKey(int channel) { return [NSString stringWithFormat:@"openAudioOutput%d", channel]; }
NSString *PFInputKey(int channel) { return [NSString stringWithFormat:@"openAudioInput%d", channel]; }
NSDictionary *PFMonoDefaults(void) {
    NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (int i = 1; i <= PFMonoOutputs; i++) d[PFOutputKey(i)] = @0; for (int i = 1; i <= PFMonoInputs; i++) d[PFInputKey(i)] = @0; return d;
}
static int monoSource(int v) { return v > 0 && v <= PFMonoSources ? v : 0; }
int PFOutputSource(NSDictionary *g, int channel) {
    int own = num(g, PFOutputKey(channel)), pair = num(g, [NSString stringWithFormat:@"outputRoutingPair%d", (channel + 1) / 2]); return own ? monoSource(own) : monoSource(pair ? 2 * pair - (channel & 1) : 0);
}
/* The unit's inputs in the user's order, as M-Audio's software gives them to the computer. */
int PFInputOrder(NSDictionary *g, int rate, int source[PFMonoInputs]) {
    BOOL spdif = num(g, @"opticalPortBMode") != 0; int adat = adatChannels(rate), n = 0; const int first[4] = {1, 9, spdif ? 27 : 17, 25};
    const int count[4] = {num(g, @"activeInputsAnalog") ? 8 : 0, num(g, @"activeInputsOpticalPortA") ? adat : 0, num(g, @"activeInputsOpticalPortB") ? (spdif ? 2 : adat) : 0, num(g, @"activeInputsCoaxSPDIF") ? 2 : 0};
    for (NSNumber *o in g[@"inputChannelOrdering"]) { unsigned p = o.unsignedIntValue; if (p < 4) for (int c = 0; c < count[p] && n < PFMonoInputs; c++) source[n++] = first[p] + c; }
    return n;
}
BOOL PFSourceIsValid(NSDictionary *g, int source, int rate) { return pairIsValid(g, (source + 1) / 2, rate); }
NSString *PFSourceName(int s) {
    if (s < 1 || s > PFMonoSources) return @"None";
    NSString *side = s & 1 ? @"L" : @"R"; if (s <= 8) return [NSString stringWithFormat:@"Analog %d", s]; if (s <= 24) return [NSString stringWithFormat:@"ADAT %@ %d", s <= 16 ? @"A" : @"B", (s - 9) % 8 + 1];
    if (s <= 28) return [NSString stringWithFormat:@"S/PDIF %@ %@", s <= 26 ? @"Coax" : @"Optical", side]; if (s <= 54) return [NSString stringWithFormat:@"DAW %d", s - 28];
    return s <= 68 ? [NSString stringWithFormat:@"Aux %d %@", (s - 53) / 2, side] : [@"Mixer Out " stringByAppendingString:side];
}
/* OutputEntryForOutputRoutingPair, one side of it; 0xf0 and 0xfe are the original's two kinds of silence */
static uint32_t sourceEntry(NSDictionary *g, int source, int rate, uint32_t side) {
    uint32_t v = (source + 1) / 2, block = 0xf, channel = 0;
    if (pairIsValid(g, v, rate)) {
        if (!lookUp(rate <= 48000 ? out48 : rate <= 96000 ? out96 : out192, v, &block, &channel)) block = channel = 0xf;
        else if (block == 0xb || block == 0xc) block = 0xb + (v > (rate <= 96000 ? 22 : 18));
    }
    /* Kept as in the original: above 96 kHz the second stream's channel is not counted from 0 again. */
    return ((block << 4 | channel << 1) & 0xff) | (block == 0xf ? side : (uint32_t)(source - 1) & 1);
}
/* -[MXProFire2626Device assignRouterInputChannels:sampleRate:]: to the computer; any source may stand in for the unit's input */
static void inputs2626(PFRouting *r, NSDictionary *g, int rate) {
    int source[PFMonoInputs], count = PFInputOrder(g, rate, source); uint32_t stream = 0, n = 0, limit = rate <= 96000 ? 16 : 8;
    for (int i = 0; i < count; i++) {
        int own = num(g, PFInputKey(i + 1)); add(r, sourceEntry(g, own ? monoSource(own) : source[i], rate, i & 1), (0xb + stream) << 4 | n);
        r->in[stream] = ++n; if (stream == 0 && n >= limit) { stream = 1; n = 0; }
    }
}
static void outputPair(PFRouting *r, NSDictionary *g, int rate, int pairNumber, uint32_t dstBlock, uint32_t dstChannel) {
    for (uint32_t s = 0; s < 2; s++) add(r, sourceEntry(g, PFOutputSource(g, 2 * pairNumber - 1 + s), rate, s), dstBlock << 4 | (dstChannel + s));
}

/* -[MXProFire2626Device assignRouterOutputChannels:sampleRate:] */
static void outputs2626(PFRouting *r, NSDictionary *g, int rate) {
    uint32_t adat = adatChannels(rate);
    for (uint32_t c = 0; c < 8; c += 2) outputPair(r, g, rate, 1 + c / 2, 5, c);
    for (uint32_t c = 0; c < adat; c += 2) outputPair(r, g, rate, 5 + c / 2, 1, c);
    if (num(g, @"opticalPortBMode")) outputPair(r, g, rate, 14, 0, 6);
    else for (uint32_t c = 0; c < adat; c += 2) outputPair(r, g, rate, 9 + c / 2, 1, adat + c);
    outputPair(r, g, rate, 13, 0, 0);
}

/* InputMixPointToKernelRouterEntry */
static void mixerInput(PFRouting *r, NSDictionary *g, int rate, uint32_t source, uint32_t input) {
    uint32_t block = 0xf, channel = 0;
    if (!pairIsValid(g, (source + 1) / 2, rate)) source = 0;
    if (!lookUp(mixerIn, source, &block, &channel)) { block = 0xf; channel = 0; }
    else if (block == 1 && source > 16) channel -= 8 - adatChannels(rate);
    add(r, block << 4 | channel, input < 16 ? 0x20 | input : 0x30 | (input - 16));
}

/* -[MXProFire610Device assignRouter...]: fixed inputs and mixer inputs; at 176.4 and 192 kHz only two mixers exist */
static void routing610(PFRouting *r, NSDictionary *g, int rate) {
    for (uint32_t c = 0; c < 4; c++) add(r, 0x40 | c, 0xb0 | c);
    for (uint32_t c = 0; c < 2; c++) add(r, c, 0xb4 + c);
    BOOL high = rate > 96000;
    for (int p = 0; p < 5; p++) {
        uint32_t v = [g[[NSString stringWithFormat:high ? @"outputRoutingPair176kHz%d" : @"outputRoutingPair%d", p + 1]] unsignedIntValue], block = 0xf, channel = 0xf;
        if (high && p == num(g, @"activeMixerAt192kHz1")) v = 35;
        if (high && p == num(g, @"activeMixerAt192kHz2")) v = 28;
        lookUp(out610, v, &block, &channel);
        uint32_t src = (block << 4 | channel << 1) & 0xff, dst = p == 4 ? 0 : 0x40 | p * 2;
        add(r, src, dst); add(r, src | 1, dst + 1);
    }
    for (uint32_t c = 0; c < 4; c++) add(r, 0x40 | c, 0x20 | c);
    for (uint32_t c = 0; c < 2; c++) add(r, c, 0x24 + c);
    for (uint32_t c = 0; c < 10; c++) add(r, 0xb0 | c, 0x26 + c);
    for (uint32_t c = 0; c < 10; c++) add(r, 0x20 | c, 0xf0 | c);
    r->in[0] = 6; r->out[0] = 10;
}

static PFRouting routing(NSDictionary *settings, int model, int rate) {
    PFRouting r = {0}; NSDictionary *g = settings[@"generalSettings"];
    if (model == PF610) { routing610(&r, g, rate); return r; }
    inputs2626(&r, g, rate); outputs2626(&r, g, rate);
    uint32_t i = 0;
    for (NSDictionary *pair in settings[@"channelPairs"]) {
        if (i >= PFMixerInputs) break;
        mixerInput(&r, g, rate, [pair[@"mixerSourceL"] unsignedIntValue], i++); mixerInput(&r, g, rate, [pair[@"mixerSourceR"] unsignedIntValue], i++);
    }
    add(&r, 0x20, 0xf0); add(&r, 0x21, 0xf1);                         /* the mixer's main output to nowhere, so that it has a meter */
    /* -[MXProFire2626Device updateChannelCountsForStreamConfig:layout:sampleRate:] */
    BOOL spdif = num(g, @"opticalPortBMode") != 0; uint32_t most = rate <= 48000 ? (spdif ? 20 : 26) : rate <= 96000 ? (spdif ? 16 : 18) : 14;
    uint32_t returns = MIN((uint32_t)MAX(num(g, @"activeSoftwareReturns"), 0), most), stream = rate <= 96000 ? 16 : 8;
    r.out[0] = MIN(returns, stream); r.out[1] = returns - r.out[0];
    return r;
}

PFRouting PFMakeRouting(NSDictionary *settings, int model, int rate) {
    PFRouting r = routing(settings, model, rate);
    if (num(settings[@"generalSettings"], PFMuteKey)) for (uint32_t i = 0; i < r.count; i++) {
        uint32_t block = r.route[i] >> 4 & 0xf; if (block == 0 || block == 1 || block == 4 || block == 5) r.route[i] = 0xff00 | (r.route[i] & 0xff);   /* S/PDIF, ADAT, analog; not the mixer, not the computer */
    }
    return r;
}

/* MXCalculatePanKnobGain, in dB */
static void panGain(int pan, float *left, float *right) {
    pan = MAX(-127, MIN(127, pan)); double a = (pan + 127.0) / 254.0 * M_PI_2;
    *left = 20 * log10(cos(a)); *right = 20 * log10(sin(a));
}
static uint32_t gain(float dB) { return dB >= -84 ? (uint32_t)(pow(10, dB / 20) * 16384) : 0; }

void PFFindPeaks(const uint32_t *section, uint32_t count, uint16_t peak[PFMeters]) {
    memset(peak, 0, PFMeters * sizeof *peak);
    for (uint32_t i = 0; i < count; i++) {
        uint32_t d = section[i] & 0xff; int m = d >> 4 == 2 ? (int)d - 0x20 : d == 0x30 || d == 0x31 ? (int)d - 0x20 : d >= 0xf0 && d < 0xf0 + 2 * PF610Mixers ? (int)d - 0xf0 + PFMixerInputs : -1;
        if (m >= 0) peak[m] = section[i] >> 16 & 0xfff;
    }
}
/* -[MXProFire2626Device peakMeterAtIndex:forMixer:], the 610's and -[MXDeviceModel applyPostFaderScalingToSample:...]. Mixer Out is always as the unit measures it. */
void PFMeterLevels(const uint16_t peak[PFMeters], NSDictionary *settings, int model, int mixer, int dB[PFShownMeters]) {
    NSDictionary *general = settings[@"generalSettings"]; NSArray *pairs = (model == PF610 ? settings[PFMixerName(mixer)] : settings)[@"channelPairs"]; int slot = PFMixerSlot(general, model, mixer, num(general, @"sampleRate")); BOOL post = num(settings[@"generalSettings"], @"metersPostFader") > 0, anySolo = NO;
    for (NSDictionary *p in pairs) if (num(p, @"soloL") > 0 || num(p, @"soloR") > 0) anySolo = YES;
    for (int i = 0; i < PFShownMeters; i++) {
        int p0 = i < PFMixerInputs ? i : i + 2 * slot, level = slot < 0 && i >= PFMixerInputs ? 0 : peak[p0]; double v = level ? ceil(20 * log10(level / 4095.0)) : -64;
        if (post && i < PFMixerInputs && i / 2 < (int)pairs.count) {
            NSDictionary *p = pairs[i / 2]; BOOL r = i & 1; float g[2]; panGain(num(p, r ? @"panR" : @"panL"), &g[0], &g[1]);
            v += g[r] + [p[r ? @"levelR" : @"levelL"] floatValue];
            if (num(p, r ? @"muteR" : @"muteL") || (anySolo && !num(p, r ? @"soloR" : @"soloL"))) v = -64;
        }
        dB[i] = (int)MAX(-64, MIN(0, v));
    }
}

NSString *PFMixerName(int m) { return @[@"mixer12", @"mixer34", @"mixer56", @"mixer78", @"mixer910"][MAX(0, MIN(PF610Mixers - 1, m))]; }
int PFMixerCount(int model) { return model == PF610 ? PF610Mixers : 1; }
int PFMixerSlot(NSDictionary *g, int model, int m, int rate) {
    if (model != PF610 || rate <= 96000) return m;
    return m == num(g, @"activeMixerAt192kHz1") ? 0 : m == num(g, @"activeMixerAt192kHz2") ? 1 : -1;
}

/* -[MXDICEFireWireDevice adjustLevelAtMixerOutPair:channel:masterPaiSettings:channelPairSettings:mixerName:] */
static void mixPair(NSDictionary *mixer, int outPair, uint32_t *q) {
    NSDictionary *m = mixer[@"masterMixPair"]; NSArray *pairs = mixer[@"channelPairs"]; BOOL anySolo = NO;
    for (NSDictionary *p in pairs) if (num(p, @"soloL") > 0 || num(p, @"soloR") > 0) anySolo = YES;
    for (int i = 0; i < PFMixerInputs && i / 2 < (int)pairs.count; i++) {
        NSDictionary *p = pairs[i / 2]; BOOL r = i & 1; float left, right; uint32_t l = 0, h = 0;
        if (!num(p, r ? @"muteR" : @"muteL") && (!anySolo || num(p, r ? @"soloR" : @"soloL"))) {
            float level = [p[r ? @"levelR" : @"levelL"] floatValue];
            panGain(num(p, r ? @"panR" : @"panL"), &left, &right);
            l = gain([m[@"levelL"] floatValue] + level + left); h = gain([m[@"levelR"] floatValue] + level + right);
        }
        q[outPair * 2 * PFMixerInputs + i] = num(m, @"muteL") ? 0 : l;
        q[(outPair * 2 + 1) * PFMixerInputs + i] = num(m, @"muteR") ? 0 : h;
    }
}

void PFMakeMixer(NSDictionary *settings, int model, int rate, uint32_t q[PFMixerSize]) {
    memset(q, 0, PFMixerSize * sizeof *q); NSDictionary *g = settings[@"generalSettings"];
    if (model == PF610) {                                               /* -[MXDICEFireWireDevice adjustLevelForMixer:channel:] */
        for (int i = 0; i < PF610Mixers; i++) { int out = PFMixerSlot(g, model, i, rate); NSDictionary *m = settings[PFMixerName(i)]; if (out >= 0 && m) mixPair(m, out, q); }
        return;
    }
    mixPair(settings, 0, q);
    NSArray *pairs = settings[@"channelPairs"];
    for (int aux = 1; aux <= 7; aux++) {                                /* -[MXDICEFireWireDevice adjustAuxSend:forMixerChannel:] */
        if (num(g, [NSString stringWithFormat:@"auxMute%d", aux])) continue;
        for (int i = 0; i < PFMixerInputs && i / 2 < (int)pairs.count; i++) {
            NSDictionary *p = pairs[i / 2]; float left, right, level = [p[[NSString stringWithFormat:@"aux%d%@", aux, i & 1 ? @"R" : @"L"]] intValue];
            panGain(num(p, i & 1 ? @"panR" : @"panL"), &left, &right);
            q[aux * 2 * PFMixerInputs + i] = gain(level + left); q[(aux * 2 + 1) * PFMixerInputs + i] = gain(level + right);
        }
    }
}

/* -[MXDICEFireWireDevice writeFW2626AppSpecificSpace]; the original sends it to the 610 too */
void PFMakeApplication(NSDictionary *settings, uint32_t q[4]) {
    NSDictionary *g = settings[@"generalSettings"]; memset(q, 0, 16);
    NSArray *knob = @[@"masterVolumeKnobAnalogOut1_2", @"masterVolumeKnobAnalogOut3_4", @"masterVolumeKnobAnalogOut5_6", @"masterVolumeKnobAnalogOut7_8"];
    for (int i = 0; i < 4; i++) if (num(g, knob[i])) q[0] |= 1u << i;
    if (num(g, @"opticalPortBMode")) q[0] |= 0x10;
    if (num(g, @"standaloneOpticalPortBMode")) q[1] |= 1;
    if (num(g, @"standaloneConverterMode") == 0) q[1] |= 2;
}

/* -[MXDICEFireWireDevice writeDICEStandaloneSpace] */
void PFMakeStandalone(NSDictionary *settings, uint32_t q[5]) {
    static const int rates[7] = {32000, 44100, 48000, 88200, 96000, 176400, 192000};
    NSDictionary *g = settings[@"generalSettings"]; int rate = num(g, @"standaloneSampleRate");
    memset(q, 0, 20); q[0] = num(g, @"standaloneSyncSource"); q[2] = num(g, @"standaloneSMUXMode"); q[4] = 1;
    for (int i = 0; i < 7; i++) if (rates[i] == rate) q[4] = i;
}

/* -[MXDICEFireWireDevice generateCoreAudioChannelNamesForSampleRate:] with inputPortChannelConfigurationForSampleRate: */
NSDictionary<NSString *, NSDictionary *> *PFMakeChannelNames(NSDictionary *settings, int model, int rate) {
    NSDictionary *g = settings[@"generalSettings"]; NSMutableDictionary *names = [NSMutableDictionary dictionary], *numbers = [NSMutableDictionary dictionary], *groups = [NSMutableDictionary dictionary];
    __block int channel = 0;
    void (^port)(NSString *, int) = ^(NSString *name, int count) {
        for (int i = 1; i <= count; i++) {
            NSString *k = [NSString stringWithFormat:@"InputChannel%d", ++channel];
            names[k] = [NSString stringWithFormat:@"Input %@ %d", name, i]; numbers[k] = @(i).stringValue; groups[k] = [@"Input " stringByAppendingString:name];
        }
    };
    if (model == PF610) { port(@"Analog", 4); port(@"S/PDIF", 2); }
    else {
        BOOL spdif = num(g, @"opticalPortBMode") != 0; int adat = adatChannels(rate);
        for (NSNumber *o in g[@"inputChannelOrdering"]) switch (o.intValue) {
            case 0: port(@"Analog", num(g, @"activeInputsAnalog") ? 8 : 0); break;
            case 1: port(@"ADAT Port A", num(g, @"activeInputsOpticalPortA") ? adat : 0); break;
            case 2: port(spdif ? @"S/PDIF Port B" : @"ADAT Port B", num(g, @"activeInputsOpticalPortB") ? (spdif ? 2 : adat) : 0); break;
            case 3: port(@"S/PDIF Coax", num(g, @"activeInputsCoaxSPDIF") ? 2 : 0); break;
        }
    }
    if (model == PF2626) for (int i = 1; i <= channel; i++) if (num(g, PFInputKey(i))) {
        NSString *k = [NSString stringWithFormat:@"InputChannel%d", i], *name = PFSourceName(num(g, PFInputKey(i))); names[k] = [@"Input " stringByAppendingString:name]; numbers[k] = @(i).stringValue; groups[k] = @"Input Matrix";
    }
    for (int i = 1; i <= 26; i++) {
        NSString *k = [NSString stringWithFormat:@"OutputChannel%d", i];
        names[k] = [NSString stringWithFormat:@"Output SWReturn %d", i]; numbers[k] = @(i).stringValue; groups[k] = @"Output SWReturn";
    }
    return @{@"IOAudioEngineChannelNames": names, @"IOAudioEngineChannelNumberNames": numbers, @"IOAudioEngineChannelCategoryNames": groups};
}

/* -[MXDICEFireWireDevice clockSourceCheckTimer]: an ADAT input names the rate of one S/MUX lane, so it is multiplied */
int PFExternalRate(const uint32_t q[4], int smuxMode, int currentRate) {
    static const int rates[7] = {32000, 44100, 48000, 88200, 96000, 176400, 192000};
    if (q[2] > 6) return 0;
    int rate = rates[q[2]], times = 1; uint32_t user = q[3] & 0xff;
    if (q[0] == 5 || q[0] == 6) {
        if (smuxMode == 1) times = 2; else if (smuxMode == 2) times = 4;
        else if (user & 0x10) times = currentRate > 48000 ? 2 : 1;
        else if ((user & 0xc) == 8) times = 4; else if ((user & 0xc) == 4) times = 2;
    }
    rate *= times;
    for (int i = 0; i < 7; i++) if (rates[i] == rate) return rate;
    return 0;
}

static id merge(id base, id over) {
    if ([base isKindOfClass:NSDictionary.class] && [over isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *d = [base mutableCopy];
        for (id k in over) d[k] = d[k] ? merge(d[k], over[k]) : over[k];
        return d;
    }
    if ([base isKindOfClass:NSArray.class] && [over isKindOfClass:NSArray.class] && [[base firstObject] isKindOfClass:NSDictionary.class]) {
        NSMutableArray *a = [base mutableCopy];
        for (NSUInteger i = 0; i < a.count && i < [over count]; i++) a[i] = merge(a[i], over[i]);
        return a;
    }
    /* a value of another kind than the factory's is a damaged file: keep the factory's */
    if ([base isKindOfClass:NSDictionary.class] || [base isKindOfClass:NSArray.class]) return [over isKindOfClass:NSArray.class] && [base isKindOfClass:NSArray.class] ? over : base;
    return [over isKindOfClass:NSDictionary.class] || [over isKindOfClass:NSArray.class] ? base : over;
}
NSDictionary *PFMergeSettings(NSDictionary *factory, NSDictionary *saved) { return saved ? merge(factory, saved) : factory; }

static NSString *unitsFile(void) { return [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/OpenAudio DICE MAFW/Units.plist"]; }
NSDictionary *PFKnownUnits(void) {
    NSMutableDictionary *all = [NSMutableDictionary dictionary]; NSDictionary *d = [NSDictionary dictionaryWithContentsOfFile:unitsFile()];
    for (NSString *k in d) if ([d[k] isKindOfClass:NSDictionary.class] && [d[k][@"firmware"] isKindOfClass:NSString.class]) all[k] = d[k];
    return all;
}
BOOL PFNoteUnit(uint64_t guid, NSString *name, NSString *firmware) {
    NSMutableDictionary *all = [PFKnownUnits() mutableCopy]; all[[NSString stringWithFormat:@"%llX", guid]] = @{@"name": name, @"firmware": firmware, @"read": [NSDate date]};
    [NSFileManager.defaultManager createDirectoryAtPath:unitsFile().stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL];
    return [all writeToFile:unitsFile() atomically:YES];
}
NSString *PFLastFirmware(int model) { return model == PF2626 ? @"1.0.10" : model == PF610 ? @"1.0.1" : nil; }
NSString *PFFirmwareText(NSString *v, int model) {
    if (!v) return nil;
    NSComparisonResult c = [v compare:PFLastFirmware(model) ?: v options:NSNumericSearch];
    return c == NSOrderedSame ? [v stringByAppendingString:@" (latest)"] : c == NSOrderedAscending ? [v stringByAppendingFormat:@" (M-Audio's last is %@)", PFLastFirmware(model)] : v;
}
