#import "Units.h"
#import <AppKit/AppKit.h>
#import <IOKit/IOKitLib.h>
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

@implementation MXUnits { IONotificationPortRef _port; io_iterator_t _found, _lost; }
static void Drain(io_iterator_t it) { for (io_service_t s; (s = IOIteratorNext(it)); ) IOObjectRelease(s); }
static void Event(void *me, io_iterator_t it) { Drain(it); MXUnits *u = (__bridge MXUnits *)me; [u look]; if (u.changed) u.changed(); }
- (instancetype)init {
    if (!(self = [super init])) return nil;
    _port = IONotificationPortCreate(MACH_PORT_NULL); CFRunLoopAddSource(CFRunLoopGetMain(), IONotificationPortGetRunLoopSource(_port), kCFRunLoopCommonModes);
    IOServiceAddMatchingNotification(_port, kIOFirstMatchNotification, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), Event, (__bridge void *)self, &_found); Drain(_found);
    IOServiceAddMatchingNotification(_port, kIOTerminatedNotification, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), Event, (__bridge void *)self, &_lost); Drain(_lost);
    [self look]; return self;
}
- (void)dealloc { IOObjectRelease(_found); IOObjectRelease(_lost); IONotificationPortDestroy(_port); }
- (void)look {
    NSMutableArray *all = [NSMutableArray array]; io_iterator_t it = 0; IOServiceGetMatchingServices(MACH_PORT_NULL, IOServiceMatching("com_m_audio_FWDICEAudioDevice"), &it);
    for (io_service_t s; (s = IOIteratorNext(it)); IOObjectRelease(s)) {
        NSNumber *model = CFBridgingRelease(IORegistryEntryCreateCFProperty(s, CFSTR("Model_ID"), NULL, 0)), *guid = CFBridgingRelease(IORegistryEntryCreateCFProperty(s, CFSTR("GUID"), NULL, 0));
        if (guid && (model.intValue == PF2626 || model.intValue == PF610)) [all addObject:@{@"model": model, @"guid": guid, @"name": model.intValue == PF2626 ? @"ProFire 2626" : @"ProFire 610"}];
    }
    if (it) IOObjectRelease(it);
    _all = all;
}
@end

NSDictionary *MXLastKnownUnit(void) {
    NSString *dir = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Preferences"], *best = nil; NSDate *when = nil; NSFileManager *m = NSFileManager.defaultManager;
    for (NSString *f in [m contentsOfDirectoryAtPath:dir error:NULL]) if ([f hasPrefix:@"com.m-audio.profire2626."] && [f hasSuffix:@".plist"]) {
        NSDate *d = [m attributesOfItemAtPath:[dir stringByAppendingPathComponent:f] error:NULL].fileModificationDate; if (!when || [d compare:when] == NSOrderedDescending) { when = d; best = f; }
    }
    unsigned long long guid = 0; NSArray *parts = [best componentsSeparatedByString:@"."]; if (parts.count != 5 || ![[NSScanner scannerWithString:parts[3]] scanHexLongLong:&guid]) return nil;
    return @{@"model": @(PF2626), @"guid": @(guid), @"name": @"ProFire 2626"};
}
BOOL MXAgentIsRunning(void) { return [NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.m-audio.firewire2.user-agent"].count > 0; }
