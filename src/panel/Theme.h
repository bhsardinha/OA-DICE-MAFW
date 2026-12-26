/* The panel's look, rebuilt from M-Audio's ProFire Control Panel 1.1.4 (i386). Class and method names are the original's, because its nibs ask for them. */
#import <Cocoa/Cocoa.h>

enum { MXStyleSelected = 1, MXStylePressed = 2, MXStyleDisabled = 4, MXStyleUnavailable = 8 };

@interface NSColor (MXTheme)
+ (NSColor *)whiteColorWithIntensity:(uint8_t)i;
+ (NSColor *)grooveHighlightThemeColor;
+ (NSColor *)grooveShadowThemeColor;
+ (NSColor *)lightGrooveHighlightThemeColor;
+ (NSColor *)lightGrooveShadowThemeColor;
+ (NSColor *)elementGroupBoxBackgroundThemeColor;
+ (NSColor *)controlTextThemeColor;
+ (NSColor *)inertTextThemeColor;
@end

@interface NSFont (MXTheme)
+ (NSFont *)primaryThemeFont;
+ (NSFont *)controlThemeFont;
+ (NSFont *)tinyThemeFont;
+ (NSFont *)smallControlThemeFont;
@end

@interface NSString (MXTheme)
- (NSAttributedString *)themeControlTitleAttributedString;
- (NSAttributedString *)themeSectionHeaderAttributedString;
- (NSAttributedString *)themePopUpLabelAttributedStringWithStyle:(int)style;
- (NSAttributedString *)themeSmallTextAttributedStringWithStyle:(int)style;
- (NSAttributedString *)themeMenuTextAttributedStringWithStyle:(int)style;
- (NSAttributedString *)themeTabLabelAttributedStringWithStyle:(int)style;
- (NSAttributedString *)themeInertSmallControlTextAttributedString;
@end

@interface NSBezierPath (MXTheme)
+ (NSBezierPath *)bezierPathWithRoundedRect:(NSRect)r cornerRadius:(CGFloat)radius;
+ (void)drawElementGroupBackground:(NSRect)r cornerRadius:(CGFloat)radius;
+ (void)drawTabBackground:(NSRect)r inExposedRect:(NSRect)exposed cornerRadius:(CGFloat)radius;
@end

/* The panel's size: 1 is the original's, the default PanelZoom sets it. Nothing is drawn through a scaled context: every length goes through MXZ, which
   gives whole points, so edges and text always land on pixels. One-point lines stay one point. */
CGFloat MXZoom(void);
CGFloat MXZ(CGFloat originalLength);
CGFloat MXZFont(CGFloat originalSize);                               /* to half a point */
void MXZoomImage(NSImage *image);                                    /* once per image, however often it is called */
void MXZoomTree(NSView *root);                                       /* a view fresh from its nib, with all it holds */
void MXDrawCentered(NSAttributedString *text, NSRect r);
NSImage *MXThemeImage(NSString *name);
/* What -[NSImage compositeToPoint:...] did: p is the image's visual bottom left corner, and the image is upright in flipped views too. */
void MXComposite(NSImage *image, NSPoint p, CGFloat alpha);
void MXFillVerticalGradient(NSRect r, NSColor *from, NSColor *to);
NSString *MXLocalized(NSString *key);

/* An image in three parts: NAME-left-cap[-VARIANT].png, NAME-interior..., NAME-right-cap... */
@interface MXThemeElement : NSObject
- (instancetype)initWithBaseName:(NSString *)name;
- (void)setVariant:(NSString *)variant inheritsFromVariant:(NSString *)parent;
- (void)drawVariant:(NSString *)variant inRect:(NSRect)r inView:(NSView *)view alpha:(CGFloat)alpha;
@end
