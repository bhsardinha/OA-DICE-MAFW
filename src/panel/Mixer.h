#import "Theme.h"

@interface MXPeakMeterView : NSView
@property (nonatomic) int peakHoldDelay;                             /* seconds; 0 = no hold, -1 = until clicked */
@property (nonatomic) BOOL peakHoldClipsOnly;
- (void)setLevel:(double)dB at:(NSTimeInterval)now;
- (void)clear;
- (void)clearPeakHold;
@end

/* Called 15 times a second: takes the levels from the Agent while the Mixer tab is on screen, and asks for them. */
void MXUpdateMeters(id windowController);
int MXTestMixer(id windowController);                                /* checks values, link, solo, rows and menus without a unit; 0 = all as expected */

@protocol MXShowsPeaks
- (void)setPeaks:(NSArray<NSNumber *> *)dB;                          /* one per meter, the desk's order, then the output */
@end
