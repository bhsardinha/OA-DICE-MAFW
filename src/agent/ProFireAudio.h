#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>

/* The ProFire as CoreAudio sees it: clock source, sample rate, what optical port B is, channel names. */
@interface ProFireAudio : NSObject
- (instancetype)initWithDriver:(io_service_t)driver;
- (NSDictionary *)current;                                /* under the settings file's names: syncSource, sampleRate, opticalPortBMode; nil until CoreAudio has the device */
- (void)apply:(NSDictionary *)wanted;                     /* only what differs */
- (void)setNames:(NSDictionary<NSString *, NSDictionary *> *)names;       /* only when they change */
@end
