#import "ProFireUnit.h"
#import "ProFireModel.h"
#import <IOKit/IOCFPlugIn.h>
#import <IOKit/firewire/IOFireWireLib.h>

enum { DriverSpace = 0xe0000000, ExtendedSpace = 0xe0200000 };
/* Quadlet numbers of the section offsets at the start of the extended space. */
enum { SecCommand = 2, SecMixer = 4, SecPeak = 6, SecNewRouting = 8, SecCurrent = 12, SecStandalone = 14, SecApplication = 16 };
enum { LoadRouter = 1 };                        /* the only command used here; 4 and 5 are the flash ones */
enum { StreamConfigQuads = 0x438 / 4, StreamConfigStride = 0x43 };

static int bandOf(int rate) { return rate <= 48000 ? 0 : rate <= 96000 ? 1 : 2; }
static const int bandRate[3] = {44100, 96000, 176400};

@implementation ProFireUnit {
    io_service_t _driver, _node; IOCFPlugInInterface **_plug; IOFireWireLibDeviceRef _dev;
    uint32_t _global, _external, _sec[18]; BOOL _layoutKnown, _compareAll; NSDate *_streamsSet; UInt32 _generation; int _mismatches, _failures, _skip, _band;
    NSDictionary *_settings; PFRouting _sent[3]; uint32_t _mix[PFMixerSize]; BOOL _mixKnown; int _liveCount; double _liveTime, _liveMost; BOOL _changed;            /* _sent: the last table loaded for each rate range */
}

static NSNumber *property(io_service_t s, CFStringRef key) {
    id v = CFBridgingRelease(IORegistryEntryCreateCFProperty(s, key, NULL, 0)); return [v isKindOfClass:NSNumber.class] ? v : nil;
}

- (instancetype)initWithDriver:(io_service_t)driver {
    if (!(self = [super init])) return nil;
    _driver = driver; IOObjectRetain(driver);
    _model = property(driver, CFSTR("Model_ID")).intValue; _guid = property(driver, CFSTR("GUID")).unsignedLongLongValue;
    if ((_model != PF2626 && _model != PF610) || property(driver, CFSTR("Vendor_ID")).intValue != 0xd6c) return nil;
    if (IORegistryEntryGetParentEntry(driver, kIOServicePlane, &_node) || !IOObjectConformsTo(_node, "IOFireWireDevice")) return nil;
    _name = _model == PF2626 ? @"ProFire 2626" : @"ProFire 610"; _band = -1; _compareAll = YES;
    return self;
}
- (instancetype)initWithoutDriver:(int)model guid:(uint64_t)guid { if ((self = [super init])) { _model = model; _guid = guid; _name = model == PF2626 ? @"ProFire 2626" : @"ProFire 610"; _band = -1; _compareAll = YES; } return self; }
- (void)updateSettings:(NSDictionary *)s { _settings = [s copy]; }
- (void)dealloc { if (_node) IOObjectRelease(_node); if (_driver) IOObjectRelease(_driver); }
- (NSDictionary *)settings { return _settings; }
- (void)setSettings:(NSDictionary *)s { _settings = [s copy]; _compareAll = YES; _streamsSet = nil; _failures = _skip = 0; }
- (void)changeSettings:(NSDictionary *)s { _settings = [s copy]; _changed = YES; _streamsSet = nil; _failures = _skip = 0; }

#pragma mark - FireWire

/* The connection exists only during `work`. Apple's IOFireWireUserClient::clientDied resets the bus when a program dies with one open. */
- (IOReturn)with:(IOReturn (^)(void))work {
    SInt32 score; IOReturn r = IOCreatePlugInInterfaceForService(_node, kIOFireWireLibTypeID, kIOCFPlugInInterfaceID, &_plug, &score);
    if (r) return r;
    (*_plug)->QueryInterface(_plug, CFUUIDGetUUIDBytes(kIOFireWireDeviceInterfaceID), (void **)&_dev);
    if (!_dev) r = kIOReturnNoResources;
    else if (!(r = (*_dev)->Open(_dev))) { r = work(); (*_dev)->Close(_dev); }
    if (_dev) (*_dev)->Release(_dev);
    IODestroyPlugInInterface(_plug); _dev = NULL; _plug = NULL;
    return r;
}
/* What follows down to tellDriver: is all that touches the outside; test_unit.m puts a unit made of memory in its place. */
- (UInt32)busGeneration { UInt32 g = 0; (*_dev)->GetBusGeneration(_dev, &g); return g; }
- (IOReturn)tellDriver:(NSString *)key value:(id)value { return IORegistryEntrySetCFProperty(_driver, (__bridge CFStringRef)key, (__bridge CFTypeRef)value); }
static FWAddress at(uint32_t low) { FWAddress a; memset(&a, 0, sizeof a); a.addressHi = 0xffff; a.addressLo = low; return a; }
- (IOReturn)read:(uint32_t)where to:(uint32_t *)q count:(uint32_t)n {
    for (uint32_t i = 0; i < n; i += 128) {                              /* 512 bytes at a time, as the original */
        uint32_t k = MIN(128u, n - i); UInt32 size = k * 4; FWAddress a = at(where + i * 4);
        IOReturn r = (*_dev)->Read(_dev, _node, &a, q + i, &size, kFWDontFailOnReset, 0);
        if (r) return r;
        if (size != k * 4) return kIOReturnUnderrun;
    }
    for (uint32_t i = 0; i < n; i++) q[i] = OSSwapBigToHostInt32(q[i]);
    return kIOReturnSuccess;
}
- (IOReturn)write:(const uint32_t *)q count:(uint32_t)n to:(uint32_t)where {
    uint32_t b[128];
    for (uint32_t i = 0; i < n; i += 128) {
        uint32_t k = MIN(128u, n - i); for (uint32_t j = 0; j < k; j++) b[j] = OSSwapHostToBigInt32(q[i + j]);
        UInt32 size = k * 4; FWAddress a = at(where + i * 4); IOReturn r = (*_dev)->Write(_dev, _node, &a, b, &size, kFWDontFailOnReset, 0);
        if (r) return r;
        if (size != k * 4) return kIOReturnUnderrun;
    }
    return kIOReturnSuccess;
}
- (uint32_t)section:(int)s { return ExtendedSpace + _sec[s] * 4; }

- (IOReturn)readLayout {
    uint32_t d[8]; IOReturn r = [self read:DriverSpace to:d count:8]; if (r) return r;
    if ((r = [self read:ExtendedSpace to:_sec count:18])) return r;
    for (int i = 0; i < 18; i += 2) if (!_sec[i] || _sec[i] > 0x4000 || !_sec[i + 1]) return kIOReturnUnsupported;   /* a unit in its bootloader, or not a DICE */
    if (_sec[SecNewRouting + 1] < PFMaxRoutes + 1 || _sec[SecMixer + 1] < PFMixerSize + 1 || !d[0] || d[0] > 0x4000) return kIOReturnUnsupported;
    _global = DriverSpace + d[0] * 4; _external = d[6] && d[6] <= 0x4000 && d[7] >= 4 ? DriverSpace + d[6] * 4 : 0; _layoutKnown = YES;
    return kIOReturnSuccess;
}

/* The firmware version, as -[MXDICEFireWireDevice(Firmware) runningFirmwareVersion]. The loader's command register also takes the commands that delete,
   create, upload and reset an image (1, 2, 3, 5). This is the only place that writes to it, and always with the question 10,
   GET_RUNNING_IMAGE_VINFO in FFADO's dice_firmware_loader.h. Keep it so: no parameter, no other command. */
- (NSString *)readFirmwareVersion {
    __block NSString *version = nil;
    IOReturn r = [self with:^IOReturn {
        const uint32_t command = DriverSpace + 0x100004, reply = DriverSpace + 0x10002c, question = 0x80000000 | 10; uint32_t c[2], v[7]; IOReturn e;
        if (!self->_layoutKnown && (e = [self readLayout])) return e;    /* not in the bootloader */
        if ((e = [self read:command to:c count:1])) return e;
        if (c[0] & 0x80000000) return kIOReturnBusy;
        if ((e = [self write:&question count:1 to:command])) return e;
        for (int i = 0; ; i++) {
            usleep(50000); if ((e = [self read:command to:c count:2])) return e;
            if (!(c[0] & 0x80000000)) break;
            if (i == 20) return kIOReturnTimeout;
        }
        if (c[1]) return kIOReturnDeviceError;
        if ((e = [self read:reply to:v count:7])) return e;              /* product, vendor (8 bytes), major, minor and bug fix as four digits, two more */
        if (v[0] != (uint32_t)self->_model || v[3] > 99 || v[4] > 9999) { NSLog(@"%@: unexpected version answer %x %x %x", self->_name, v[0], v[3], v[4]); return kIOReturnUnsupported; }
        version = [NSString stringWithFormat:v[4] % 100 ? @"%u.%u.%u" : @"%u.%u", v[3], v[4] / 100, v[4] % 100];
        return kIOReturnSuccess;
    }];
    if (r) NSLog(@"%@: firmware version not read, %#x", _name, r);
    return version;
}

#pragma mark - What the unit should hold

- (IOReturn)rate:(int *)rate {
    uint32_t q = 0; IOReturn r = [self read:_global + 0x5c to:&q count:1];
    if (!r && (q < 30000 || q > 200000)) r = kIOReturnNotReady;
    *rate = (int)q; return r;
}
/* The peak section names, for each meter, the route it measures: that is the routing in use. */
- (IOReturn)routing:(const PFRouting *)want isActive:(BOOL *)same {
    uint32_t p[PFMaxRoutes]; IOReturn r = [self read:[self section:SecPeak] to:p count:want->count]; if (r) return r;
    *same = YES; for (uint32_t i = 0; i < want->count; i++) if ((p[i] & 0xffff) != want->route[i]) *same = NO;
    return r;
}
- (IOReturn)loadRouting:(const PFRouting *)want band:(int)band {
    uint32_t t[PFMaxRoutes + 1] = {want->count}, c[2] = {0x80000000 | 0x10000u << band | LoadRouter}; memcpy(t + 1, want->route, want->count * 4);
    IOReturn r = [self write:t count:want->count + 1 to:[self section:SecNewRouting]]; if (r) return r;
    if ((r = [self write:c count:1 to:[self section:SecCommand]])) return r;
    for (int i = 0; i < 100; i++) {                                     /* a second at most; soon at first, as a mute must not wait */
        usleep(i < 10 ? 1000 : 11000);
        if ((r = [self read:[self section:SecCommand] to:c count:2])) return r;
        if (!(c[0] & 0x80000000)) return c[1] ? kIOReturnDeviceError : kIOReturnSuccess;
    }
    return kIOReturnTimeout;
}
/* In steps, from what the unit has now, so that a change makes no click. No step is larger than the original's 0x400 (-[MXDICEFireWireDevice mixerTimer]),
   but it took one every 10 ms and wrote the whole table: silence to 0 dB in 160 ms and more, which was heard as a fade. Here a step takes about 1 ms, only the
   part of each block with a change is written, as a transfer's time grows with its size, and the curve starts and ends gently. */
- (IOReturn)loadMixer:(const uint32_t *)want changed:(BOOL *)changed {
    uint32_t where = [self section:SecMixer] + 4, from[PFMixerSize], q[PFMixerSize]; BOOL whole = NO; IOReturn r; *changed = NO;
    if (!_mixKnown) { if ((r = [self read:where to:_mix count:PFMixerSize])) return r; for (int i = 0; i < PFMixerSize; i++) if (_mix[i] > 0x4000) { _mix[i] = 0; whole = YES; } }
    _mixKnown = NO; int most = 0, lo[3], hi[3]; for (int b = 0; b < 3; b++) { lo[b] = whole ? 0 : 128; hi[b] = whole ? MIN(128, PFMixerSize - b * 128) : 0; }   /* known again when all of it has been written */
    for (int i = 0; i < PFMixerSize; i++) { int d = abs((int)want[i] - (int)_mix[i]); if (d) { lo[i / 128] = MIN(lo[i / 128], i % 128); hi[i / 128] = MAX(hi[i / 128], i % 128 + 1); } most = MAX(most, d); }
    int steps = MAX(1, (most * 3 / 2 + 0x3ff) / 0x400); memcpy(from, _mix, sizeof from);
    if (most || whole) *changed = YES; else steps = 0;
    for (int s = 1; s <= steps; s++) {
        uint64_t start = clock_gettime_nsec_np(CLOCK_UPTIME_RAW); double x = (double)s / steps, y = x * x * (3 - 2 * x);
        for (int i = 0; i < PFMixerSize; i++) q[i] = s == steps ? want[i] : (uint32_t)lround(from[i] + ((double)want[i] - from[i]) * y);
        for (int b = 0; b < 3; b++) if (hi[b] > lo[b] && (r = [self write:q + b * 128 + lo[b] count:hi[b] - lo[b] to:where + (b * 128 + lo[b]) * 4])) return r;
        uint64_t took = clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - start; if (s < steps && took < 1000000) usleep((useconds_t)((1000000 - took) / 1000));
    }
    memcpy(_mix, want, sizeof _mix); _mixKnown = YES; return kIOReturnSuccess;
}
- (void)setMixer:(const uint32_t *)want {
    if (_gone || !_loaded || _compareAll) return;                       /* the settings will bring it */
    NSTimeInterval start = NSProcessInfo.processInfo.systemUptime;
    IOReturn r = [self with:^IOReturn { BOOL changed; return self.busGeneration == self->_generation ? [self loadMixer:want changed:&changed] : kIOReturnNotReady; }];
    if (r && r != kIOReturnExclusiveAccess) _mixKnown = NO;
    double ms = 1000 * (NSProcessInfo.processInfo.systemUptime - start); _liveCount++; _liveTime += ms; _liveMost = MAX(_liveMost, ms);
}
- (NSString *)liveReport { if (!_liveCount) return nil; NSString *s = [NSString stringWithFormat:@"mixer: %d live changes, %.1f ms each, %.1f ms at most", _liveCount, _liveTime / _liveCount, _liveMost]; _liveCount = 0; _liveTime = _liveMost = 0; return s; }
- (IOReturn)differs:(BOOL *)d at:(uint32_t)where from:(const uint32_t *)want count:(uint32_t)n {
    uint32_t q[PFMixerSize]; IOReturn r = [self read:where to:q count:n]; *d = !r && memcmp(q, want, n * 4); return r;
}

/* -[MXDICEFireWireDevice writeDICERoutingTable]: the kext sets the streams; it is told only when the channel counts change. */
- (IOReturn)streamConfigs:(NSArray **)configs change:(BOOL *)change {
    NSMutableArray *all = [NSMutableArray array]; *change = NO;
    for (int b = 0; b < 3; b++) {
        uint32_t q[StreamConfigQuads]; IOReturn r = [self read:[self section:SecCurrent] + 0x1000 + b * 0x2000 to:q count:StreamConfigQuads]; if (r) return r;
        PFRouting want = PFMakeRouting(_settings, _model, bandRate[b]);
        uint32_t tx = want.in[1] ? 2 : 1, rx = want.out[1] ? 2 : 1, ch[4] = {want.in[0], want.in[1], 0, 0}; ch[tx] = want.out[0]; if (rx == 2) ch[tx + 1] = want.out[1];
        BOOL same = q[0] == tx && q[1] == rx; for (uint32_t i = 0; i < tx + rx; i++) if (q[2 + i * StreamConfigStride] != ch[i]) same = NO;
        if (!same) {
            *change = YES; q[0] = tx; q[1] = rx;
            for (uint32_t i = 0; i < tx + rx; i++) { q[2 + i * StreamConfigStride] = ch[i]; q[3 + i * StreamConfigStride] = i == 0 || i == tx; }   /* MIDI is in the first stream each way */
        }
        for (int i = 0; i < StreamConfigQuads; i++) q[i] = OSSwapHostToBigInt32(q[i]);
        [all addObject:[NSData dataWithBytes:q length:sizeof q]];
    }
    *configs = all; return kIOReturnSuccess;
}

#pragma mark - Keeping it so

/* all: the unit may have lost anything. Otherwise the routing it was sent last is known, and only a different one is sent. */
- (IOReturn)load:(int)rate all:(BOOL)all {
    IOReturn r; BOOL d; uint32_t mix[PFMixerSize], app[4], alone[5]; NSMutableArray *did = [NSMutableArray array];
    if (all) _mixKnown = NO;
    for (int n = 0; n < 3; n++) {                                       /* the rate range in use first: it is the one that is heard */
        int b = (bandOf(rate) + n) % 3; PFRouting t = PFMakeRouting(_settings, _model, bandRate[b]); if (!all && !memcmp(&t, &_sent[b], sizeof t)) continue;
        if ((r = [self loadRouting:&t band:b])) { NSLog(@"%@: routing %d kHz refused, %#x", _name, bandRate[b] / 1000, r); return r; }
        _sent[b] = t; if (![did containsObject:@"routing"]) [did addObject:@"routing"];
    }
    /* After the routing, as in the original. The kext stops the audio to do this, so never twice within 30 s. */
    NSArray *configs; BOOL change; if ((r = [self streamConfigs:&configs change:&change])) return r;
    if (change && _streamsSet && -_streamsSet.timeIntervalSinceNow < 30) NSLog(@"%@: the stream channels did not stay as set", _name);
    else if (change) {
        _streamsSet = [NSDate date];
        if ((r = [self tellDriver:@"MADICENewStreamConfig" value:configs])) NSLog(@"%@: the driver refused the stream channels, %#x", _name, r);
        else [did addObject:@"stream channels"];
    }
    PFMakeApplication(_settings, app); PFMakeStandalone(_settings, alone); PFMakeMixer(_settings, _model, rate, mix);
    if ((r = [self differs:&d at:[self section:SecApplication] from:app count:4])) return r;
    if (d) { if ((r = [self write:app count:4 to:[self section:SecApplication]])) return r; [did addObject:@"knob and optical port"]; }
    if ((r = [self differs:&d at:[self section:SecStandalone] from:alone count:5])) return r;
    if (d) { if ((r = [self write:alone count:5 to:[self section:SecStandalone]])) return r; [did addObject:@"standalone"]; }
    if ((r = [self loadMixer:mix changed:&d])) return r;
    if (d) [did addObject:@"mixer"];
    if (all || ![did isEqual:@[@"mixer"]]) { if (did.count) NSLog(@"%@: loaded %@", _name, [did componentsJoinedByString:@", "]); }      /* no line for every step of a fader */
    return kIOReturnSuccess;
}

/* -[MXDICEFireWireDevice clockSourceCheckTimer]: with an external clock the kext must be told the rate that arrives */
- (IOReturn)followExternalClock:(int)rate {
    NSDictionary *g = _settings[@"generalSettings"]; if (!_external || !g[@"syncSource"] || [g[@"syncSource"] intValue] == 12) return kIOReturnSuccess;
    uint32_t q[4], status; IOReturn r = [self read:_external to:q count:4]; if (r) return r;
    if ((r = [self read:_global + 0x54 to:&status count:1])) return r;
    int now = PFExternalRate(q, [g[@"SMUXMode"] intValue], rate);
    if (now && (now != rate || (status & 3) != 1)) [self tellDriver:@"MAExternalSyncProperty" value:@(now)];
    return kIOReturnSuccess;
}

- (void)check {
    if (!_settings || _gone) { _loaded = _locked = NO; return; }
    if (_skip > 0) { _skip--; return; }
    IOReturn r = [self with:^IOReturn {
        IOReturn e; int rate; uint32_t status; UInt32 generation = 0;
        if (!self->_layoutKnown && (e = [self readLayout])) return e;
        if ((e = [self rate:&rate]) || (e = [self followExternalClock:rate]) || (e = [self read:self->_global + 0x54 to:&status count:1])) return e;
        self->_locked = status & 1;
        generation = self.busGeneration;
        int band = bandOf(rate); PFRouting want = PFMakeRouting(self->_settings, self->_model, bandRate[band]); BOOL same;
        if ((e = [self routing:&want isActive:&same])) return e;
        BOOL all = self->_compareAll || generation != self->_generation || band != self->_band;
        if (!all && !self->_changed && same) { self->_mismatches = 0; self->_loaded = YES; return kIOReturnSuccess; }
        /* The table changes in steps when the unit switches rate or falls back: act on the second look. */
        if (!all && !self->_changed && ++self->_mismatches < 2) return kIOReturnSuccess;
        self->_loaded = NO; if ((e = [self load:rate all:all || !self->_changed])) return e;
        if ((e = [self routing:&want isActive:&same])) return e;
        if (!same) return kIOReturnNotReady;
        self->_compareAll = self->_changed = NO; self->_loaded = YES; self->_generation = generation; self->_band = band; self->_mismatches = 0;
        return kIOReturnSuccess;
    }];
    if (!r) { _failures = 0; return; }
    if (r == kIOReturnExclusiveAccess) return;                          /* another program is reading the unit: nothing is lost, look again next time */
    _loaded = _locked = NO;
    if (r == kIOReturnNoDevice || r == kIOReturnNotAttached) { _gone = YES; return; }
    _compareAll = YES; _mixKnown = NO;
    if (++_failures == 1 || _failures == 5) NSLog(@"%@: %#x, trying again", _name, r);
    if (_failures >= 5) _skip = 15;
}

- (BOOL)readPeaks:(uint16_t *)peak {
    if (_gone || !_loaded || !_layoutKnown) return NO;
    /* Only the part of the table that holds the meters: a reading's time grows with its size (tools/peakrate.c). */
    const PFRouting *t = &_sent[_band]; uint32_t lo = PFMaxRoutes, hi = 0; uint16_t one[PFMeters];
    for (uint32_t i = 0; i < t->count; i++) { uint32_t e = t->route[i] | 1 << 16; PFFindPeaks(&e, 1, one); for (int k = 0; k < PFMeters; k++) if (one[k]) { lo = MIN(lo, i); hi = i + 1; } }
    if (hi <= lo) return NO;
    return ![self with:^IOReturn { uint32_t p[PFMaxRoutes]; IOReturn e = [self read:[self section:SecPeak] + lo * 4 to:p count:hi - lo]; if (!e) PFFindPeaks(p, hi - lo, peak); return e; }];
}

- (BOOL)reportDifferences {
    IOReturn r = [self with:^IOReturn {
        IOReturn e; int rate; if ((e = [self readLayout]) || (e = [self rate:&rate])) return e;
        PFRouting want = PFMakeRouting(self->_settings, self->_model, bandRate[bandOf(rate)]);
        uint32_t p[PFMaxRoutes], mix[PFMixerSize], app[4], alone[5], q[PFMixerSize]; int n = 0;
        if ((e = [self read:[self section:SecPeak] to:p count:want.count])) return e;
        printf("%s, %016llx, %d Hz: %u routes, computer gets %u+%u, sends %u+%u\n", self->_name.UTF8String, self->_guid, rate, want.count, want.in[0], want.in[1], want.out[0], want.out[1]);
        for (uint32_t i = 0; i < want.count; i++) printf("%04x%s%s", want.route[i], (p[i] & 0xffff) == want.route[i] ? " " : (n++, "*"), i % 16 == 15 ? "\n" : "");
        printf("\nrouting: %d entries differ (*) from the ones in use\n", n);
        PFMakeApplication(self->_settings, app); PFMakeStandalone(self->_settings, alone); PFMakeMixer(self->_settings, self->_model, rate, mix);
        if ((e = [self read:[self section:SecApplication] to:q count:4])) return e;
        printf("application: %x %x %x %x, unit has %x %x %x %x\n", app[0], app[1], app[2], app[3], q[0], q[1], q[2], q[3]);
        if ((e = [self read:[self section:SecStandalone] to:q count:5])) return e;
        printf("standalone: %x %x %x %x %x, unit has %x %x %x %x %x\n", alone[0], alone[1], alone[2], alone[3], alone[4], q[0], q[1], q[2], q[3], q[4]);
        if ((e = [self read:[self section:SecMixer] + 4 to:q count:PFMixerSize])) return e;
        n = 0; for (int i = 0; i < PFMixerSize; i++) n += q[i] != mix[i];
        printf("mixer: %d of %d coefficients differ; first wanted %x, unit has %x\n", n, PFMixerSize, mix[0], q[0]);
        NSArray *c; BOOL change; if ((e = [self streamConfigs:&c change:&change])) return e;
        printf("stream channels: %s\n", change ? "differ: loading them would stop the audio for a moment" : "same");
        return kIOReturnSuccess;
    }];
    if (r) printf("%s: read failed, %#x\n", _name.UTF8String, r);
    return !r;
}
@end
