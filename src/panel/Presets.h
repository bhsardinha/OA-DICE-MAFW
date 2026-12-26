/* The Presets menu: ours, the user's own, a file from anywhere, the factory settings. Ours (Presets.plist, written by tools/makepresets.py with the routing guides). Loading one is an edit like any other: the settings file
   and the Agent take it to the unit. What was there before is kept, so there is a way back. */
#import "Window.h"

@interface MXPresetMenu : NSObject <NSMenuDelegate>
- (instancetype)initWithWindow:(MXPanelWindowController *(^)(void))window;
@property (nonatomic, readonly) NSMenu *menu;                         /* made anew each time it opens */
@end
NSArray<NSDictionary *> *MXPresets(void);
NSArray<NSString *> *MXFilesIn(NSString *folder);                     /* the user's: names without .plist, sorted */
NSString *MXAskForName(NSString *title, NSString *text, NSString *kind, NSString *folder);      /* asks before it replaces; nil: cancelled */
int MXTestPresets(MXPanelWindowController *w);                        /* offline */
