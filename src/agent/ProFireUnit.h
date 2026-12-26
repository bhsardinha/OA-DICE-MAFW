#import <Foundation/Foundation.h>
#import <IOKit/IOKitLib.h>

/* One ProFire on the bus. It keeps the unit's memory equal to the settings; it never sends a command that changes firmware, GUID or flash. */
@interface ProFireUnit : NSObject
@property (readonly) int model;                 /* PF2626 or PF610 */
@property (readonly) uint64_t guid;
@property (readonly) NSString *name;
@property (copy) NSDictionary *settings;        /* setting it makes the next check compare everything */
@property (readonly) BOOL gone;
- (instancetype)initWithDriver:(io_service_t)driver;                       /* the kext's audio device object; nil if it is not a ProFire */
- (instancetype)initWithoutDriver:(int)model guid:(uint64_t)guid;           /* for test_unit.m, which answers the reads and writes itself */
- (void)updateSettings:(NSDictionary *)settings; /* for values that are not in the unit's memory: nothing is loaded again */
- (void)changeSettings:(NSDictionary *)settings; /* an edit: the next check loads only the parts that are different now */
@property (readonly) BOOL loaded, locked;       /* at the last check: the unit has the settings; its clock is locked */
- (void)check;                                  /* call regularly: puts back what the unit has lost */
- (BOOL)readPeaks:(uint16_t *)peak;            /* PFMeters of them; NO if the unit is busy, gone or not loaded yet */
- (void)setMixer:(const uint32_t *)coefficients; /* at once, for a fader on the move; the settings are to follow */
- (NSString *)liveReport;                       /* how long those took, since the last report; nil if there were none */
- (NSString *)readFirmwareVersion;              /* asks the unit, as the original panel does; nil if it does not answer */
- (BOOL)reportDifferences;                      /* reads only, prints; NO if the unit could not be read */
@end
