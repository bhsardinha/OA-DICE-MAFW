#import "Controls.h"
#import "Device.h"

@interface MXPanelWindowController : NSWindowController <NSTabViewDelegate, NSWindowDelegate>
@property (nonatomic, readonly) MXTabView *tabView;
- (void)setDeviceModel:(MXDeviceModel *)device;
- (MXDeviceModel *)deviceModel;
- (void)selectTab:(NSString *)key;                                   /* none of that name: stays */
@property (nonatomic, readonly) NSString *selectedTab;
@end

@interface MXTabItemController : NSResponder {
    IBOutlet NSView *fRootView; IBOutlet NSObjectController *fDeviceSettings; IBOutlet MXPanelWindowController *fWindowController;
    MXDeviceModel *deviceDescription;
}
@property (nonatomic, strong) MXDeviceModel *device;
@property (nonatomic, readonly) NSString *labelString;
@property (nonatomic, readonly) NSString *tabKey;                    /* what the menus call it by; the user may change the label of a 610's mixer */
@property (nonatomic) int mixerIndex;                                /* the 610's five mixers share a nib; set before the device */
- (NSTabViewItem *)makeTab;
@property (nonatomic, readonly) NSSize idealSize;
@property (nonatomic, copy) void (^sizeChanged)(void);              /* called by the tab when its idealSize is another */
- (int)setting:(NSString *)key;                                      /* 0 when there is none */
- (void)observeSettings:(NSArray<NSString *> *)keys context:(NSString *)context;
- (void)refresh:(NSArray<NSString *> *)keys;                         /* tell the bindings these changed */
@end
void MXPrepareNoDeviceWindow(NSWindow *w);                            /* the original's, in the panel's size and colour; call it once */
