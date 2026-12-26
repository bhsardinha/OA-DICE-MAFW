/* The three matrices as files of their own, and their menu: the user's own, a file from anywhere, M-Audio's routing. Only who gets what: no port, level or clock. */
#import "Device.h"

@interface MXMatrixMenu : NSObject <NSMenuDelegate>
- (instancetype)initWithDevice:(MXDeviceModel *)d view:(MXRouteView (^)(void))view;      /* the matrix in sight, for Reset */
@property (nonatomic, readonly) NSMenu *menu;                         /* made anew each time it opens */
@end
NSDictionary *MXMatrixOf(MXDeviceModel *d);
NSDictionary *MXMatrixFrom(NSDictionary *settings);                   /* of a matrix, a preset or a settings file; nil if there is no route in it */
void MXLoadMatrix(NSDictionary *matrix, MXDeviceModel *d);
void MXResetMatrix(MXDeviceModel *d, MXRouteView view);
