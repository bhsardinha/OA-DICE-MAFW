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
- (instancetype)initWithUnit:(ProFireUnit *)unit driver:(io_service_t)driver;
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
- (instancetype)initWithUnit:(ProFireUnit *)u driver:(io_service_t)d { if ((self = [super init])) { _unit = u; _audio = [[ProFireAudio alloc] initWithDriver:d]; [self unmute]; [self reload]; [self listen]; } return self; }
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

@interface Agent : NSObject <NSApplicationDelegate> @end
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
        _units[idOf(s)] = [[Follower alloc] initWithUnit:u driver:s];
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
    if (_quiet) return;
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
        static Agent *agent; agent = [Agent new]; a.delegate = agent; [a run];
    }
    return 0;
}
