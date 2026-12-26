#import "Controls.h"
#import "Device.h"

@interface MXPanelWindowController : NSWindowController <NSTabViewDelegate, NSWindowDelegate>
@property (nonatomic, readonly) MXTabView *tabView;
- (void)setDeviceModel:(MXDeviceModel *)device;
- (MXDeviceModel *)deviceModel;
@end

@interface MXTabItemController : NSResponder {
    IBOutlet NSView *fRootView; IBOutlet NSObjectController *fDeviceSettings; IBOutlet MXPanelWindowController *fWindowController;
    MXDeviceModel *deviceDescription;
}
@property (nonatomic, strong) MXDeviceModel *device;
@property (nonatomic, readonly) NSString *labelString;
@property (nonatomic, readonly) NSSize idealSize;
@property (nonatomic, copy) void (^sizeChanged)(void);              /* called by the tab when its idealSize is another */
- (int)setting:(NSString *)key;                                      /* 0 when there is none */
- (void)observeSettings:(NSArray<NSString *> *)keys context:(NSString *)context;
- (void)refresh:(NSArray<NSString *> *)keys;                         /* tell the bindings these changed */
@end
void MXPrepareNoDeviceWindow(NSWindow *w);                            /* the original's, in the panel's size and colour; call it once */
