/* Which ProFires have the driver running, from the IO registry. Nothing is asked of the unit. */
#import <Foundation/Foundation.h>

@interface MXUnits : NSObject
@property (nonatomic, readonly) NSArray<NSDictionary *> *all;        /* name, model, guid */
@property (nonatomic, copy) void (^changed)(void);
@end
/* The interface whose settings were saved last, for when none is connected; nil if there never was one. */
NSDictionary *MXLastKnownUnit(void);
BOOL MXAgentIsRunning(void);
