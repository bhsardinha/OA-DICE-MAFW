/* ProFire Agent, 64-bit. Rebuilt from M-Audio's ProFire Agent 2.4.4.
   It loads the saved settings into each ProFire and puts them back when the unit loses them (docs/TECHNICAL.md).
     ProFire Agent                      run, as launchd starts it
     ProFire Agent --firmware           ask each unit for its firmware version, print and note it
     ProFire Agent --look [settings]    print what it would load and what the unit has; writes nothing */
#import <AppKit/AppKit.h>
#import "ProFireModel.h"
#import "ProFireSettings.h"
#import "ProFireUnit.h"
#import "ProFireAudio.h"
#ifdef PF_TESTS
#import "EmulatedUnit.h"
/* CoreAudio's part for a unit made of memory. */
@interface EmulatedAudio : ProFireAudio @property EmulatedUnit *unit; @end
@implementation EmulatedAudio { int _source; }
- (NSDictionary *)current { return @{@"syncSource": @(_source ?: 12), @"sampleRate": @((int)_unit->low[_unit->global + 0x5c / 4])}; }
- (void)apply:(NSDictionary *)w { if (w[@"syncSource"]) _source = [w[@"syncSource"] intValue]; if (w[@"sampleRate"] && ![w[@"sampleRate"] isEqual:self.current[@"sampleRate"]]) [_unit setRate:[w[@"sampleRate"] intValue]]; }
- (void)setNames:(NSDictionary *)names { (void)names; }
@end
#endif

static NSString *const PanelID = @"com.m-audio.firewire2.panel";

static NSString *settingsPath(ProFireUnit *u) { return PFSettingsPath(u.name, u.guid); }
static NSDictionary *settingsFor(ProFireUnit *u, NSString *path) {
    NSDictionary *factory = PFReadSettings([NSBundle.mainBundle pathForResource:[u.name stringByAppendingString:@" factory settings"] ofType:@"plist" inDirectory:@"Devices"]);
    if (!factory) { NSLog(@"%@: no factory settings in the application", u.name); return nil; }
    return PFMergeSettings(factory, PFReadSettings(path ?: settingsPath(u)));
}

/* Keeps the file, the unit and the system in step. The file's values go to the unit and the system when the unit appears, when the original panel ends
   and when the file changes: our panel only writes the file and never the unit. A change made in the system (Audio MIDI Setup, a DAW) goes to the file. */
@interface Follower : NSObject
- (instancetype)initWithUnit:(ProFireUnit *)unit audio:(ProFireAudio *)audio;
- (void)reload;
- (void)fileChanged;
- (void)tick;
@property (readonly) ProFireUnit *unit;
@end
static NSString *noteFirmware(ProFireUnit *u) {
    NSString *v = [u readFirmwareVersion]; if (!v) return nil;
    if (!PFNoteUnit(u.guid, u.name, v)) NSLog(@"%@: firmware version not saved", u.name);
    return PFFirmwareText(v, u.model);
}
@implementation Follower { ProFireAudio *_audio; NSDictionary *_saved, *_seen; NSString *_stamp; id _listener; uint32_t _live[PFMixerSize]; BOOL _liveWaits; int _wait, _asked; BOOL _firmwareKnown; }
- (instancetype)initWithUnit:(ProFireUnit *)u audio:(ProFireAudio *)a { if ((self = [super init])) { _unit = u; _audio = a; [self unmute]; [self reload]; [self listen]; } return self; }
/* A mute is for now, never for next time: it must not make a unit silent that has just been connected. */
- (void)unmute { if ([PFReadSettings(settingsPath(_unit))[@"generalSettings"][PFMuteKey] intValue]) [self save:@{PFMuteKey: @0}]; }
- (BOOL)save:(NSDictionary *)general {
    NSError *e; if (PFChangeSettings(settingsPath(_unit), @{@"generalSettings": general}, &e)) return YES;
    NSLog(@"settings not saved: %@", e.localizedDescription); return NO;
}
/* Only the newest position counts, however many have come in meanwhile. */
- (void)listen {
    __weak Follower *weak = self; _listener = PFListenForMixer(_unit.guid, ^(const uint32_t *q) {
        Follower *me = weak; if (!me) return;
        memcpy(me->_live, q, sizeof me->_live); if (me->_liveWaits) return;
        me->_liveWaits = YES; [me performSelector:@selector(moveMixer) withObject:nil afterDelay:0 inModes:@[NSRunLoopCommonModes]];
    });
    if (!_listener) NSLog(@"%@: no direct line for the panel, changes come through the file", _unit.name);
}
- (void)moveMixer { _liveWaits = NO; [_unit setMixer:_live]; }
- (void)reload { _stamp = PFFileStamp(settingsPath(_unit)); _unit.settings = settingsFor(_unit, nil); _saved = PFReadSettings(settingsPath(_unit))[@"generalSettings"]; if (![_saved isKindOfClass:NSDictionary.class]) _saved = nil; _seen = nil; _wait = -1; }
- (void)readFile {
    NSString *stamp = PFFileStamp(settingsPath(_unit)); if (!stamp || [stamp isEqual:_stamp]) return;
    _stamp = stamp; if (_wait < 0) { [self reload]; return; }             /* the first values are not in the system yet */
    NSDictionary *s = settingsFor(_unit, nil), *d = PFDifference(_unit.settings, s)[@"generalSettings"]; if (!s || [s isEqual:_unit.settings]) return;
    NSMutableDictionary *system = [NSMutableDictionary dictionary]; for (NSString *k in @[@"syncSource", @"opticalPortBMode", @"sampleRate"]) if (d[k]) system[k] = d[k];
    if (system[@"opticalPortBMode"]) _unit.settings = s; else [_unit changeSettings:s];
    /* Nothing seen yet, so once this has settled the file gets what the system really took. */
    if (system.count) { [_audio apply:system]; _wait = 3; _seen = @{}; }
}
- (void)checkUnit { [self readFile]; [_unit check]; PFNoteState(_unit.guid, _unit.loaded, _unit.locked); }
- (void)fileChanged { [self checkUnit]; }
- (void)tick {
    [self checkUnit]; NSString *moves = _unit.liveReport; if (moves) NSLog(@"%@", moves);
    NSDictionary *now = _audio.current; if (!now || !_unit.settings) return;
    if (_wait < 0) { [_audio apply:_saved]; _wait = 3; return; }         /* only what the file really says: factory values never change the system */
    if (_wait > 0) { _wait--; return; }                                   /* let the change settle */
    int rate = [now[@"sampleRate"] intValue];
    if (![now isEqual:_seen]) {
        NSDictionary *g = _unit.settings[@"generalSettings"]; BOOL port = now[@"opticalPortBMode"] && [g[@"opticalPortBMode"] intValue] != [now[@"opticalPortBMode"] intValue], other = NO;
        for (NSString *k in now) if ([g[k] intValue] != [now[k] intValue]) other = YES;
        if (other) {
            NSDictionary *s = PFMergeSettings(_unit.settings, @{@"generalSettings": now});
            if (port) _unit.settings = s; else [_unit updateSettings:s];
            /* A file is written only for a change seen in the system, never because it refused the file's values. */
            if (_seen && [self save:now]) NSLog(@"%@: saved clock source %@, %@ Hz, optical port B %@", _unit.name, now[@"syncSource"], now[@"sampleRate"], now[@"opticalPortBMode"] ?: @"-");
        }
        _seen = now;
    }
    [_audio setNames:PFMakeChannelNames(_unit.settings, _unit.model, rate)];
    if (!_firmwareKnown && _asked < 3) { _asked++; NSString *f = noteFirmware(_unit); if (f) { _firmwareKnown = YES; NSLog(@"%@: firmware %@", _unit.name, f); } }   /* last: the sound comes first */
}
@end

@interface Agent : NSObject <NSApplicationDelegate>
#ifdef PF_TESTS
@property EmulatedUnit *emulated; @property NSString *dump; @property BOOL playing;
#endif
@end
@implementation Agent {
    NSMutableDictionary<NSNumber *, Follower *> *_units; NSTimer *_timer; IONotificationPortRef _port; io_iterator_t _found, _lost; dispatch_source_t _term; BOOL _quiet;
    NSTimer *_meters; NSString *_metersFor; NSTimeInterval _metersUntil, _metersFrom, _readingTime; int _readings; id<NSObject> _awake;
}
static void found(void *me, io_iterator_t it) { [(__bridge Agent *)me found:it]; }
static void lost(void *me, io_iterator_t it) { [(__bridge Agent *)me lost:it]; }
static NSNumber *idOf(io_service_t s) { uint64_t i = 0; IORegistryEntryGetRegistryEntryID(s, &i); return @(i); }

- (void)found:(io_iterator_t)it {
    for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) {
        ProFireUnit *u = [[ProFireUnit alloc] initWithDriver:s]; if (!u) continue;
        _units[idOf(s)] = [[Follower alloc] initWithUnit:u audio:[[ProFireAudio alloc] initWithDriver:s]];
        NSLog(@"%@ %llX connected, %@", u.name, u.guid, [NSFileManager.defaultManager fileExistsAtPath:settingsPath(u)] ? @"saved settings" : @"factory settings");
    }
}
- (void)lost:(io_iterator_t)it {
    for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) { ProFireUnit *u = _units[idOf(s)].unit; if (u) { NSLog(@"%@ disconnected", u.name); PFNoteState(u.guid, NO, NO); } [_units removeObjectForKey:idOf(s)]; }
}
- (void)settingsChanged:(NSNotification *)n { if (!_quiet) for (Follower *f in _units.allValues) if ([n.object isEqual:settingsPath(f.unit)]) [f fileChanged]; }
/* The panel shows the mixer: read its meters until it has not asked for 3 s. The unit keeps the highest peak since the last reading, so the first one is
   from before and is not shown. */
- (void)metersWanted:(NSNotification *)n {
    BOOL ours = NO; for (Follower *f in _units.allValues) if ([n.object isEqual:[NSString stringWithFormat:@"%llX", f.unit.guid]]) ours = YES;
    if (_quiet || !ours) return;
    _metersUntil = NSProcessInfo.processInfo.systemUptime + 3; _metersFor = n.object; if (_meters) return;
    _readings = 0; _readingTime = 0; _metersFrom = NSProcessInfo.processInfo.systemUptime;
    _awake = [NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiatedAllowingIdleSystemSleep | NSActivityLatencyCritical reason:@"live meters"];      /* or macOS may stretch a background program's timers */
    _meters = [NSTimer scheduledTimerWithTimeInterval:1 / 60.0 target:self selector:@selector(readMeters) userInfo:nil repeats:YES];
}
- (void)readMeters {
    NSTimeInterval now = NSProcessInfo.processInfo.systemUptime; uint16_t peak[PFMeters];
    if (_quiet || now > _metersUntil) { [_meters invalidate]; _meters = nil; if (_awake) [NSProcessInfo.processInfo endActivity:_awake]; _awake = nil; if (_readings) NSLog(@"meters: %d readings, %.0f a second, %.1f ms each", _readings, _readings / (now - _metersFrom), 1000 * _readingTime / _readings); return; }
    for (Follower *f in _units.allValues) if ([_metersFor isEqual:[NSString stringWithFormat:@"%llX", f.unit.guid]] && [f.unit readPeaks:peak]) {
        if (_readings++) PFPublishPeaks(f.unit.guid, peak); _readingTime += NSProcessInfo.processInfo.systemUptime - now;
    }
}
- (void)tick { if (!_quiet) for (Follower *f in _units.allValues) [f tick]; }

/* The original panel (ours has another identifier) writes to the unit by itself while it is open (-[MXUserAgentAppDelegate otherApplicationDidLaunch:]). */
- (void)app:(NSNotification *)n {
    if (![[n.userInfo[NSWorkspaceApplicationKey] bundleIdentifier] isEqualToString:PanelID]) return;
    _quiet = [n.name isEqualToString:NSWorkspaceDidLaunchApplicationNotification];
    if (!_quiet) for (Follower *f in _units.allValues) [f reload];
}
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    (void)n; _units = [NSMutableDictionary dictionary];
    _quiet = [NSRunningApplication runningApplicationsWithBundleIdentifier:PanelID].count > 0;
    NSNotificationCenter *w = NSWorkspace.sharedWorkspace.notificationCenter;
    [w addObserver:self selector:@selector(app:) name:NSWorkspaceDidLaunchApplicationNotification object:nil];
    [w addObserver:self selector:@selector(app:) name:NSWorkspaceDidTerminateApplicationNotification object:nil];
    PFObserve(PFSettingsChanged, self, @selector(settingsChanged:));
    PFObserve(PFMetersWanted, self, @selector(metersWanted:));
    signal(SIGTERM, SIG_IGN);                                           /* the source runs between checks, so never with a connection open */
    _term = dispatch_source_create(DISPATCH_SOURCE_TYPE_SIGNAL, SIGTERM, 0, dispatch_get_main_queue());
    dispatch_source_set_event_handler(_term, ^{ exit(0); }); dispatch_resume(_term);
    _port = IONotificationPortCreate(MACH_PORT_NULL);
    CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(_port), kCFRunLoopCommonModes);
    void *me = (__bridge void *)self;
#ifdef PF_TESTS
    if (_emulated) {                                                    /* then it never looks at the real bus */
        EmulatedUnit *u = _emulated; EmulatedAudio *a = [[EmulatedAudio alloc] initWithDriver:0]; a.unit = u; _units[@0] = [[Follower alloc] initWithUnit:u audio:a]; __block NSData *last;
        [NSTimer scheduledTimerWithTimeInterval:0.05 repeats:YES block:^(NSTimer *t) { (void)t; if (self.playing) for (int i = 0; i < 256; i++) { double x = NSProcessInfo.processInfo.systemUptime, beat = fmod(x * (1 + (i & 3) * 0.5) + i * 0.37, 1); u->level[i] = i >> 4 == 0xf ? 0 : (uint16_t)(3000 * exp(-3.5 * beat) * (0.55 + 0.45 * sin(x * 0.7 + i))); }
            NSMutableData *d = [NSMutableData dataWithBytes:u->ext length:sizeof u->ext]; [d appendBytes:u->low length:sizeof u->low];
            const uint32_t n[4] = {(uint32_t)u.loaded, (uint32_t)u->stray, (uint32_t)u->routers, (uint32_t)u->streams}; [d appendBytes:n length:sizeof n]; if (![d isEqual:last]) { last = d; [d writeToFile:self.dump atomically:YES]; } }];
        _timer = [NSTimer scheduledTimerWithTimeInterval:0.3 target:self selector:@selector(tick) userInfo:nil repeats:YES]; [self tick]; return;
    }
#endif
    IOServiceAddMatchingNotification(_port, kIOFirstMatchNotification, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), found, me, &_found); [self found:_found];
    IOServiceAddMatchingNotification(_port, kIOTerminatedNotification, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), lost, me, &_lost); [self lost:_lost];
    _timer = [NSTimer scheduledTimerWithTimeInterval:2 target:self selector:@selector(tick) userInfo:nil repeats:YES]; _timer.tolerance = 0.5;
}
@end

static int firmware(void) {
    io_iterator_t it; int n = 0, bad = 0; IOServiceGetMatchingServices(MACH_PORT_NULL, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), &it);
    for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) {
        ProFireUnit *u = [[ProFireUnit alloc] initWithDriver:s]; if (!u) continue;
        NSString *f = noteFirmware(u); n++; if (!f) bad = 1; printf("%s %llX: firmware %s\n", u.name.UTF8String, u.guid, f.UTF8String ?: "not read");
    }
    IOObjectRelease(it); if (!n) puts("no ProFire with its driver loaded");
    return n && !bad ? 0 : 1;
}
static int look(NSString *path) {
    io_iterator_t it; int n = 0, bad = 0; IOServiceGetMatchingServices(MACH_PORT_NULL, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), &it);
    for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) {
        ProFireUnit *u = [[ProFireUnit alloc] initWithDriver:s]; if (!u) continue;
        n++; u.settings = settingsFor(u, path); printf("settings: %s\n", (path ?: settingsPath(u)).UTF8String); if (!u.settings || ![u reportDifferences]) bad = 1;
    }
    IOObjectRelease(it); if (!n) puts("no ProFire with its driver loaded");
    return n && !bad ? 0 : 1;
}

int main(int argc, char **argv) {
    @autoreleasepool {
        if (argc > 1 && !strcmp(argv[1], "--look")) return look(argc > 2 ? @(argv[2]) : nil);
        if (argc > 1 && !strcmp(argv[1], "--firmware")) return firmware();
        NSApplication *a = NSApplication.sharedApplication; a.activationPolicy = NSApplicationActivationPolicyProhibited;
        static Agent *agent; agent = [Agent new];
#ifdef PF_TESTS
        if (argc < 4 || strcmp(argv[1], "--emulate")) { puts("a test build: --emulate 610|2626 FILE [--play]   (FILE: where it leaves the unit's memory; --play: levels that move)"); return 2; }
        agent.emulated = [[EmulatedUnit alloc] initWithModel:atoi(argv[2]) == 610 ? PF610 : PF2626 moved:0]; agent.dump = @(argv[3]); agent.playing = argc > 4 && !strcmp(argv[4], "--play"); agent.emulated->listening = YES;
        for (int i = 0; i < 256; i++) agent.emulated->level[i] = i >> 4 == 0xf ? 0 : (uint16_t)(200 + 100 * (i & 0xf));      /* every source its own level */
#endif
        a.delegate = agent; [a run];
    }
    return 0;
}
