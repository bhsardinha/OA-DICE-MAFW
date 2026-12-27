#import "Theme.h"

@interface MXPeakMeterView : NSView
@property (nonatomic) int peakHoldDelay;                             /* seconds; 0 = no hold, -1 = until clicked */
@property (nonatomic) BOOL peakHoldClipsOnly;
- (void)setLevel:(double)dB at:(NSTimeInterval)now;
- (void)clear;
- (void)clearPeakHold;
@end

/* Called after each of the Agent's readings, and by a slow timer: while the Mixer tab is on screen it shows the levels, and asks for more once a second. */
void MXUpdateMeters(id windowController);
extern NSPasteboardName MXMixerPasteboard;                          /* where the 610's Copy Mixer Settings puts them; a test takes another */
int MXTestMixer(id windowController);                                /* checks values, link, solo, rows and menus without a unit; 0 = all as expected */

@protocol MXShowsPeaks
- (void)setPeaks:(NSArray<NSNumber *> *)dB;                          /* one per meter, the desk's order, then the output */
@end
int MXTestVisors(id windowController, NSString *pictures);            /* offline */
