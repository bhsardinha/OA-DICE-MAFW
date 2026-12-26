/* The Enhanced router (ours): a table of single channels, sources down, destinations across. It only edits the settings; the Agent takes them to the unit. */
#import "Controls.h"
#import "Device.h"

/* A pop-up button's black body, divided: one of its words is chosen. */
@interface MXSegments : NSView
- (instancetype)initWithTitles:(NSArray<NSString *> *)titles widths:(NSArray<NSNumber *> *)widths origin:(NSPoint)p;      /* the original's lengths */
@property (nonatomic) NSInteger selected;
@property (nonatomic, copy) void (^picked)(NSInteger i);
- (void)pick:(NSInteger)i;                                            /* as a click does */
@end

/* The same body with its arrow and three lines: opens a menu. */
@interface MXDropButton : NSPopUpButton @end                          /* its menu's first item is never shown */

@interface MXRouteMatrix : NSView
@property (nonatomic, strong) MXDeviceModel *device;
@property (nonatomic) MXRouteView view;
@property (nonatomic) BOOL stereo;                                   /* a click sets both sides of a pair */
@property (nonatomic, copy) void (^says)(NSString *route);           /* what is under the pointer, or nil */
- (void)point:(NSPoint)p;                                             /* the pointer is there, in the view's own coordinates */
- (void)press:(NSPoint)p;
- (NSRect)cellOfSource:(int)source to:(int)channel;                  /* empty if it is not in sight */
- (void)setGroup:(NSString *)name open:(BOOL)open;
- (void)scrollTo:(CGFloat)y;
@end
void MXPoseMatrix(NSView *tab);                                       /* for the README's picture: the DAW's inputs, aux sends in sight */
int MXTestRouter(id windowController, NSString *pictures);             /* offline */
/* A DAW that records what it plays may feed back: asked the first time. */
extern BOOL (^MXAgreeToLoopback)(void);
