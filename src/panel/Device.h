/* One interface as the panel sees it: the description in Devices/NAME.plist plus the user's settings. Rebuilt from MXDeviceModel. */
#import <Cocoa/Cocoa.h>

enum { MXMixPointPairs = 36 };

@interface MXDeviceModel : NSObject
/* saved: a settings file, laid over the factory settings; nil for the factory settings alone. This class never touches hardware. */
- (instancetype)initWithName:(NSString *)name GUID:(uint64_t)guid settings:(NSDictionary *)saved;
@property (nonatomic, readonly) NSObjectController *persistent;      /* content: generalSettings, channelPairs, masterMixPair */
@property (nonatomic, readonly) NSString *displayName;
@property (nonatomic, copy) NSString *firmwareVersion;               /* nil: not known */
@property (nonatomic) BOOL syncLocked;                                /* the Settings tab says when it is not */
- (void)validateMixPoints;
- (BOOL)isValidMixPointPair:(NSInteger)pair;
/* What an output can carry; each item's tag is its pair. Call validateMixPoints first. */
- (NSMenu *)sourcesMenuWithTarget:(id)target action:(SEL)action;
@end
