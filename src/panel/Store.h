/* Joins the panel's settings to the settings file. What the user changes goes to the file, the Agent takes it from there to the unit; what others change in
   the file comes back here. Only differences travel, both ways. This class never touches hardware. */
#import "Device.h"

@interface MXSettingsStore : NSObject
- (instancetype)initWithDevice:(MXDeviceModel *)device path:(NSString *)path;
@property (nonatomic, readonly) NSString *path;
- (void)flush;                                                       /* write what is still waiting */
- (void)readFile;                                                    /* take over what others have changed */
/* What the user changed here, step by step; a fader's way is one step. Not the clock and not Mute All Outputs. */
@property (nonatomic, readonly) NSString *undoName, *redoName;       /* nil: nothing to undo or redo */
- (void)undo;
- (void)redo;
- (void)stop;                                                        /* flush, then let go of the file */
@end
/* Undo would take the volume knob off these outputs, so that they play at full level. */
extern BOOL (^MXAgreeToFullLevel)(NSString *outputs);
int MXTestStore(id windowController);                                /* offline: on a file of its own */
