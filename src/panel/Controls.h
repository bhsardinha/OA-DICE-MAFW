#import "Theme.h"

@interface MXMenuButton : NSPopUpButton
- (void)storeSelection;                                              /* to the bound setting */
@property (nonatomic) BOOL visor;                                     /* a source of the mixer, shown on an LCD */
@property (nonatomic) BOOL selectionIsInvalid; @property (nonatomic, copy) NSString *instead;      /* shown in place of the chosen title */ @property (nonatomic, strong) NSImage *invalidImage;
@end
/* The mixer's small square buttons: mute, solo, link, row-add, row-remove. Drawn as shapes in the colours of the original's 17-point images,
   which were blurred and lopsided at any other size. Half lit: silent because another channel is soloed. */
@interface MXLightedButtonCell : NSButtonCell
@property (nonatomic, copy) NSString *kind;
@property (nonatomic) BOOL halfLit;
@property (nonatomic, readonly) NSString *look;                      /* mute-dim, mute-lit, mute-half-lit... */
+ (CGFloat)side;                                                     /* odd, so that a middle line exists */
@end
@interface MXKeyValueTextView : NSTextView
- (void)tile;
@end
/* Four blocks, one per input port, that the user drags into the order the computer sees them. */
@interface MXChannelReorderingView : NSView
- (void)setBlockDescriptions:(NSArray<NSDictionary *> *)blocks;
- (void)setChannelCount:(int)n forPortIndex:(int)port;
@property (nonatomic) BOOL compact;                                   /* low blocks without pictures */
- (void)tile:(BOOL)animate;                                          /* YES also stores the order */
@end
@interface MXTabView : NSTabView
- (NSRect)labelRectForItem:(NSTabViewItem *)item;
@end
/* A mixer of the 610: a name the user can change with a double click, in a tab that keeps its width; gray, with the reason, while the unit does not have it. */
@interface MXTabItem : NSTabViewItem
@property (nonatomic) CGFloat fixedWidth;                            /* of the label, in the original's points */
@property (nonatomic, copy) NSString *disabledBecause;               /* nil: enabled */
@property (nonatomic, copy) void (^rename)(void);
@end
