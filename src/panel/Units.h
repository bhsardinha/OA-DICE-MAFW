/* Which ProFires have the driver running, from the IO registry. Nothing is asked of the unit. */
#import <Foundation/Foundation.h>

@interface MXUnits : NSObject
@property (nonatomic, readonly) NSArray<NSDictionary *> *all;        /* name, model, guid */
@property (nonatomic, copy) void (^changed)(void);
@end
BOOL MXAgentIsRunning(void);
