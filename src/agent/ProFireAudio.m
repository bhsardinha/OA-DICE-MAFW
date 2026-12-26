#import "ProFireAudio.h"
#import <CoreAudio/CoreAudio.h>

@implementation ProFireAudio { io_service_t _driver; NSDictionary *_names; }
- (instancetype)initWithDriver:(io_service_t)driver { if ((self = [super init])) { _driver = driver; IOObjectRetain(driver); } return self; }
- (void)dealloc { IOObjectRelease(_driver); }

/* -[MXDICEFireWireDevice findCoreAudioDeviceForIOKitDevice:]. Looked up each time: the number changes when the unit comes back. */
- (AudioObjectID)device {
    NSString *uid = CFBridgingRelease(IORegistryEntrySearchCFProperty(_driver, kIOServicePlane, CFSTR("IOAudioEngineGlobalUniqueID"), NULL, kIORegistryIterateRecursively));
    if (![uid isKindOfClass:NSString.class]) return kAudioObjectUnknown;
    CFStringRef u = (__bridge CFStringRef)uid; AudioObjectID d = kAudioObjectUnknown; UInt32 size = sizeof d;
    AudioObjectPropertyAddress a = {kAudioHardwarePropertyTranslateUIDToDevice, kAudioObjectPropertyScopeGlobal, 0};
    return AudioObjectGetPropertyData(kAudioObjectSystemObject, &a, sizeof u, &u, &size, &d) ? kAudioObjectUnknown : d;
}
static const AudioObjectPropertyAddress Clock = {kAudioDevicePropertyClockSource, kAudioObjectPropertyScopeGlobal, 0};
static const AudioObjectPropertyAddress Port = {kAudioDevicePropertyDataSource, kAudioObjectPropertyScopeInput, 0};
static const AudioObjectPropertyAddress Rate = {kAudioDevicePropertyNominalSampleRate, kAudioObjectPropertyScopeGlobal, 0};

- (NSDictionary *)current {
    AudioObjectID d = self.device; if (!d) return nil;
    UInt32 clock, port, size = 4; Float64 rate; NSMutableDictionary *now = [NSMutableDictionary dictionary];
    if (AudioObjectGetPropertyData(d, &Clock, 0, NULL, &size, &clock)) return nil;
    size = 8; if (AudioObjectGetPropertyData(d, &Rate, 0, NULL, &size, &rate)) return nil;
    now[@"syncSource"] = @(clock); now[@"sampleRate"] = @((int)rate);
    size = 4; if (!AudioObjectGetPropertyData(d, &Port, 0, NULL, &size, &port)) now[@"opticalPortBMode"] = @(port > 0 ? 1 : 0);       /* the 610 has none */
    return now;
}
- (void)apply:(NSDictionary *)wanted {
    AudioObjectID d = self.device; NSDictionary *now = self.current; if (!d || !now) return;
    for (NSString *k in @[@"syncSource", @"opticalPortBMode", @"sampleRate"]) {
        NSNumber *w = wanted[k]; if (!now[k] || ![w isKindOfClass:NSNumber.class] || w.intValue == [now[k] intValue]) continue;
        OSStatus e; UInt32 v = w.unsignedIntValue; Float64 r = w.doubleValue;
        if ([k isEqualToString:@"sampleRate"]) e = AudioObjectSetPropertyData(d, &Rate, 0, NULL, sizeof r, &r);
        else if ([k isEqualToString:@"syncSource"]) e = AudioObjectSetPropertyData(d, &Clock, 0, NULL, sizeof v, &v);
        else { v = v ? 16 : 0; e = AudioObjectSetPropertyData(d, &Port, 0, NULL, sizeof v, &v); }
        NSLog(@"%@: %@ to %@%@", k, now[k], w, e ? [NSString stringWithFormat:@" refused, %d", (int)e] : @"");
    }
}
- (void)setNames:(NSDictionary<NSString *, NSDictionary *> *)names {
    if ([names isEqual:_names]) return;
    kern_return_t e = 0; for (NSString *k in names) { kern_return_t r = IORegistryEntrySetCFProperty(_driver, (__bridge CFStringRef)k, (__bridge CFTypeRef)names[k]); if (r) e = r; }
    _names = names; NSLog(@"channel names set%@", e ? [NSString stringWithFormat:@", %#x", e] : @"");
}
@end
