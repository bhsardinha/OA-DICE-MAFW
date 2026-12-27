/* One interface as the panel sees it: the description in Devices/NAME.plist plus the user's settings. Rebuilt from MXDeviceModel. */
#import <Cocoa/Cocoa.h>

enum { MXMixPointPairs = 36 };
typedef NS_ENUM(int, MXRouteView) { MXRouteOutputs, MXRouteInputs, MXRouteMixer };      /* the unit's outputs, the computer's inputs, the mixer's inputs */

@interface MXDeviceModel : NSObject
/* saved: a settings file, laid over the factory settings; nil for the factory settings alone. This class never touches hardware. */
- (instancetype)initWithName:(NSString *)name GUID:(uint64_t)guid settings:(NSDictionary *)saved;
@property (nonatomic, readonly) NSObjectController *persistent;      /* content: generalSettings, channelPairs, masterMixPair */
@property (nonatomic, readonly) NSString *displayName;
@property (nonatomic, readonly) int model;                            /* PF2626 or PF610 */
/* What a mixer is made of: channelPairs, masterMixPair and, on the 610, generalSettings with its name. The 2626 has mixer 0 only. */
- (NSDictionary *)mixer:(int)i;
@property (nonatomic, copy) NSString *firmwareVersion;               /* nil: not known */
@property (nonatomic) BOOL syncLocked;                                /* the Settings tab says when it is not */
- (void)validateMixPoints;
- (BOOL)isValidMixPointPair:(NSInteger)pair;
/* What an output can carry; each item's tag is its pair. Call validateMixPoints first. */
- (NSMenu *)sourcesMenuWithTarget:(id)target action:(SEL)action;
/* From here on for the 2626 only: the 610 has no router to set.
   Single channels, counted from 1. Sources as in ProFireModel.h, 0 for none. What a pair of M-Audio's can say is stored as that pair, the rest in settings of ours. */
- (int)sourceIn:(MXRouteView)view channel:(int)channel;
- (void)setSource:(int)source in:(MXRouteView)view channel:(int)channel;
@property (nonatomic, readonly) int inputCount;                      /* the computer's inputs, at this rate and with these ports */
@property (nonatomic, readonly) BOOL hasCustomInputs;
- (BOOL)outputPairIsCustom:(int)pair;                                /* two sides that no source pair describes */
- (void)setSourcePair:(int)source ofOutputPair:(int)pair;
@end
