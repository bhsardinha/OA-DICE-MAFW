#import "Device.h"
#import "../agent/ProFireModel.h"

@implementation MXDeviceModel { NSMutableDictionary *_about; NSDictionary *_factory; BOOL _valid[MXMixPointPairs]; }
- (instancetype)initWithName:(NSString *)name GUID:(uint64_t)guid settings:(NSDictionary *)saved {
    if (!(self = [super init])) return nil;
    NSString *dir = [NSBundle.mainBundle.resourcePath stringByAppendingPathComponent:@"Devices"];
    NSDictionary *about = [NSDictionary dictionaryWithContentsOfFile:[dir stringByAppendingFormat:@"/%@.plist", name]];
    _factory = [NSDictionary dictionaryWithContentsOfFile:[dir stringByAppendingFormat:@"/%@ factory settings.plist", name]];
    if (!about || !_factory) { NSLog(@"no description or factory settings for %@", name); return nil; }
    _about = [about mutableCopy]; _about[@"GUID"] = @(guid);
    NSDictionary *all = saved ? PFMergeSettings(_factory, saved) : _factory;
    id content = CFBridgingRelease(CFPropertyListCreateDeepCopy(NULL, (__bridge CFPropertyListRef)all, kCFPropertyListMutableContainers));
    if (!content[@"generalSettings"][PFMuteKey]) content[@"generalSettings"][PFMuteKey] = @0;       /* ours: M-Audio's factory file has none */
    _persistent = [[NSObjectController alloc] initWithContent:content];
    return self;
}
- (NSString *)displayName { return _about[@"displayName"]; }
- (BOOL)syncLocked { return [_about[@"syncLocked"] boolValue]; }
- (void)setSyncLocked:(BOOL)on { if (on == self.syncLocked) return; [self willChangeValueForKey:@"syncLocked"]; _about[@"syncLocked"] = @(on); [self didChangeValueForKey:@"syncLocked"]; }
+ (BOOL)automaticallyNotifiesObserversForKey:(NSString *)k { return ![k isEqual:@"syncLocked"] && [super automaticallyNotifiesObserversForKey:k]; }
- (id)valueForKey:(NSString *)k {
    if ([k isEqual:@"persistent"]) return _persistent;
    if ([k isEqual:@"factorySettings"]) return _factory;
    return [_about valueForKey:k];
}
- (void)setValue:(id)v forKey:(NSString *)k { [_about setValue:v forKey:k]; }
/* Which pairs can carry sound with these inputs and this rate. The order is the one of routerSourcePairs, after 0 = not assigned. */
- (void)validateMixPoints {
    NSDictionary *s = [_persistent valueForKeyPath:@"selection.generalSettings"];
    int rate = [s[@"sampleRate"] intValue], sw = [s[@"activeSoftwareReturns"] intValue], n = 0; BOOL two = rate < 96001, one = rate < 48001;
    BOOL analog = [s[@"activeInputsAnalog"] boolValue], a = [s[@"activeInputsOpticalPortA"] boolValue], b = [s[@"activeInputsOpticalPortB"] boolValue], spdif = [s[@"opticalPortBMode"] boolValue];
    _valid[n++] = YES;
    for (int i = 0; i < 4; i++) _valid[n++] = analog;
    for (int i = 0; i < 4; i++) _valid[n++] = a && (i == 0 || (i == 1 ? two : one));
    for (int i = 0; i < 4; i++) _valid[n++] = b && !spdif && (i == 0 || (i == 1 ? two : one));
    _valid[n++] = [s[@"activeInputsCoaxSPDIF"] boolValue];
    _valid[n++] = b && spdif;
    for (int i = 0; i < 13; i++) _valid[n++] = (i == 0 || sw > 2 * i) && (i < 7 || (i < 9 ? two : one));
    _valid[n++] = YES;                                               /* aux send 1 */
    for (int i = 0; i < 6; i++) _valid[n++] = two;
    _valid[n++] = YES;                                               /* mixer out */
}
- (NSMenu *)sourcesMenuWithTarget:(id)target action:(SEL)action {
    NSMenu *m = [[NSMenu alloc] initWithTitle:@"Router Sources"]; m.autoenablesItems = NO; NSInteger tag = 0;
    NSArray *pairs = [self valueForKey:@"routerSourcePairs"];
    NSMenuItem *(^add)(NSString *, NSInteger) = ^(NSString *title, NSInteger t) {
        NSMenuItem *i = [m addItemWithTitle:title action:action keyEquivalent:@""]; i.tag = t; i.target = target; return i;
    };
    add(@"Not Assigned", 0); [m addItem:NSMenuItem.separatorItem];
    for (NSDictionary *p in pairs) {
        int n = [p[@"count"] intValue]; NSString *port = p[@"port"];
        for (int i = 0; i < n; i++) {
            NSString *t = n == 1 ? port : [port isEqual:@"Aux Send"] ? [NSString stringWithFormat:@"%@ %d", port, i + 1] : [NSString stringWithFormat:@"%@ %d/%d", port, 2 * i + 1, 2 * i + 2];
            tag++; add(t, tag).enabled = [self isValidMixPointPair:tag];
        }
        if ([p[@"separator"] boolValue] && p != pairs.lastObject) [m addItem:NSMenuItem.separatorItem];
    }
    return m;
}
- (BOOL)isValidMixPointPair:(NSInteger)p { return p >= 0 && p < MXMixPointPairs && _valid[p]; }
@end
