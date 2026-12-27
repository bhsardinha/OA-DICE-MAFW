/* The menu bar icon, after the one of OpenAudio BeBoB MAFW: a click opens the panel, a right click (or Control and a click) the menu. */
#import "Window.h"

@interface MXPrefs : NSObject                                        /* of this Mac, not of the interface */
@property (class, nonatomic) BOOL showInDock, showInMenuBar, launchAtLogin;      /* one of the first two is always on */
@property (class, nonatomic) BOOL enhanced;                     /* NO: the original's Router tab and its round source buttons in the Mixer */
+ (void)tryStyles;                                                   /* from now on the style is only remembered here, Original first */
+ (void)updateLaunchAgentIfMoved;
@end

extern NSString *const MXPanelStyleChanged;

@protocol MXStatusOwner <NSObject>
@property (nonatomic, readonly) MXDeviceModel *deviceModel;          /* nil: no interface */
@property (nonatomic, readonly) BOOL connected;
@property (nonatomic, readonly) NSMenu *presetsMenu;
- (void)openPanelAtTab:(NSString *)key;                              /* nil: the tab it had */
- (void)presentationChanged;
@end

@interface MXStatusMenu : NSObject <NSMenuDelegate>
@property (nonatomic, weak) id<MXStatusOwner> owner;
@property (nonatomic) BOOL installed;
@property (nonatomic, readonly) NSMenu *menu;
- (void)refresh;
- (void)open;                                                        /* as a right click does */
+ (NSImage *)iconMuted:(BOOL)muted unlocked:(BOOL)unlocked;
@end
int MXTestStatus(MXPanelWindowController *w, NSString *iconFile);    /* offline */
