#import "Theme.h"

@implementation NSColor (MXTheme)
+ (NSColor *)whiteColorWithIntensity:(uint8_t)i { return [NSColor colorWithDeviceWhite:i / 255.0 alpha:1]; }
+ (NSColor *)grooveHighlightThemeColor { return [self whiteColorWithIntensity:0x4d]; }
+ (NSColor *)grooveShadowThemeColor { return [self whiteColorWithIntensity:0x33]; }
+ (NSColor *)lightGrooveHighlightThemeColor { return [self whiteColorWithIntensity:0x85]; }
+ (NSColor *)lightGrooveShadowThemeColor { return [self whiteColorWithIntensity:0x36]; }
+ (NSColor *)elementGroupBoxBackgroundThemeColor { return [self whiteColorWithIntensity:0x4d]; }
+ (NSColor *)controlTextThemeColor { return [self whiteColorWithIntensity:0xff]; }
+ (NSColor *)inertTextThemeColor { return [self whiteColorWithIntensity:0x87]; }
@end

@implementation NSFont (MXTheme)
+ (NSFont *)primaryThemeFont {
    static NSFont *f; static dispatch_once_t once;
    dispatch_once(&once, ^{ f = [NSFont fontWithName:@"Trebuchet MS Bold" size:MXZFont(11)] ?: [NSFont fontWithName:@"TrebuchetMS-Bold" size:MXZFont(11)] ?: [NSFont fontWithName:@"Helvetica" size:MXZFont(11)]; });
    return f;
}
+ (NSFont *)controlThemeFont { return [self primaryThemeFont]; }
+ (NSFont *)tinyThemeFont { return [NSFontManager.sharedFontManager convertFont:[self primaryThemeFont] toSize:MXZFont(8)]; }
+ (NSFont *)smallControlThemeFont { return [NSFontManager.sharedFontManager convertFont:[self primaryThemeFont] toSize:MXZFont(9)]; }
@end

@implementation NSString (MXTheme)
- (NSString *)themeCommonTransform {                                 /* capitals, but for four names */
    NSMutableString *s = [self.uppercaseString mutableCopy];
    for (NSString *w in @[@"ADAT", @"S/PDIF", @"SMUX", @"kHz"])
        [s replaceOccurrencesOfString:w withString:w options:NSCaseInsensitiveSearch range:NSMakeRange(0, s.length)];
    return s;
}
- (NSAttributedString *)theme:(NSFont *)font color:(NSColor *)color center:(BOOL)center {
    NSMutableDictionary *a = [@{NSFontAttributeName: font, NSForegroundColorAttributeName: color} mutableCopy];
    if (center) { NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy]; p.alignment = NSTextAlignmentCenter; a[NSParagraphStyleAttributeName] = p; }
    return [[NSAttributedString alloc] initWithString:[self themeCommonTransform] attributes:a];
}
static NSColor *Ink(int style) { return style & MXStyleDisabled ? NSColor.inertTextThemeColor : NSColor.controlTextThemeColor; }
- (NSAttributedString *)themeControlTitleAttributedString { return [self theme:NSFont.controlThemeFont color:NSColor.controlTextThemeColor center:NO]; }
- (NSAttributedString *)themePopUpLabelAttributedStringWithStyle:(int)style { return [self theme:NSFont.controlThemeFont color:Ink(style) center:YES]; }
- (NSAttributedString *)themeSmallTextAttributedStringWithStyle:(int)style { return [self theme:NSFont.tinyThemeFont color:Ink(style) center:YES]; }
- (NSAttributedString *)themeInertSmallControlTextAttributedString { return [self theme:NSFont.smallControlThemeFont color:NSColor.inertTextThemeColor center:YES]; }
- (NSAttributedString *)themeMenuTextAttributedStringWithStyle:(int)style {
    NSFont *f = NSFont.primaryThemeFont;
    if (style & MXStyleUnavailable) f = [NSFontManager.sharedFontManager convertFont:f toHaveTrait:NSItalicFontMask];
    return [self theme:f color:Ink(style) center:YES];
}
- (NSAttributedString *)themeSectionHeaderAttributedString {
    NSFont *f = [NSFontManager.sharedFontManager convertFont:NSFont.primaryThemeFont toHaveTrait:NSBoldFontMask];
    return [[NSAttributedString alloc] initWithString:[self themeCommonTransform] attributes:@{NSFontAttributeName: f,
        NSForegroundColorAttributeName: NSColor.controlTextThemeColor, NSUnderlineStyleAttributeName: @(NSUnderlineStyleSingle)}];
}
- (NSAttributedString *)themeTabLabelAttributedStringWithStyle:(int)style {
    NSMutableDictionary *a = [NSMutableDictionary dictionary];
    NSFont *f = [NSFontManager.sharedFontManager convertFont:NSFont.primaryThemeFont toSize:MXZFont(12)];
    if (style & MXStyleSelected) {
        a[NSFontAttributeName] = [NSFontManager.sharedFontManager convertFont:f toHaveTrait:NSBoldFontMask];
        a[NSForegroundColorAttributeName] = [NSColor whiteColorWithIntensity:0xf0];
        if (!(style & MXStylePressed)) {
            /* An even halo. The original's, 2 points of blur moved by 1, 1, looks like a smeared second print on a Retina screen (Bernardo, 2026-12-26). */
            NSShadow *s = [NSShadow new]; s.shadowBlurRadius = MXZ(5); s.shadowOffset = NSZeroSize;
            s.shadowColor = [style & MXStyleDisabled ? NSColor.whiteColor : NSColor.cyanColor colorWithAlphaComponent:0.9]; a[NSShadowAttributeName] = s;
        }
    } else {
        int i = style & MXStylePressed ? 0xf0 : 0xb4; if (style & MXStyleDisabled) i += 0xd8;
        a[NSFontAttributeName] = f; a[NSForegroundColorAttributeName] = [NSColor whiteColorWithIntensity:i & 0xfc];
    }
    return [[NSAttributedString alloc] initWithString:self attributes:a];
}
@end

@implementation NSBezierPath (MXTheme)
+ (NSBezierPath *)bezierPathWithRoundedRect:(NSRect)r cornerRadius:(CGFloat)radius {
    CGFloat m = MAX(0, MIN(radius, MIN(r.size.width, r.size.height) / 2)); return [self bezierPathWithRoundedRect:r xRadius:m yRadius:m];
}
+ (void)drawElementGroupBackground:(NSRect)r cornerRadius:(CGFloat)radius {
    [NSColor.grayColor set]; [[self bezierPathWithRoundedRect:r cornerRadius:radius] fill];
    [[NSColor whiteColorWithIntensity:0x4d] set]; [[self bezierPathWithRoundedRect:NSInsetRect(r, 1, 1) cornerRadius:radius - 1] fill];
}
+ (void)drawTabBackground:(NSRect)r inExposedRect:(NSRect)exposed cornerRadius:(CGFloat)radius {
    if (NSContainsRect(NSInsetRect(r, 4, 4), exposed)) { [[NSColor whiteColorWithIntensity:0x43] set]; NSRectFill(exposed); return; }
    uint8_t ink[] = {0, 0x56, 0x43};
    for (int i = 0; i < 3; i++, r = NSInsetRect(r, 1, 1)) { [[NSColor whiteColorWithIntensity:ink[i]] set]; [[self bezierPathWithRoundedRect:r cornerRadius:radius - i] fill]; }
}
@end

CGFloat MXZoom(void) {
    static CGFloat z; if (!z) { z = [NSUserDefaults.standardUserDefaults doubleForKey:@"PanelZoom"]; if (!(z >= 1 && z <= 2)) z = 1.15; } return z;   /* 1.15: Bernardo's choice */
}
CGFloat MXZ(CGFloat v) { return round(v * MXZoom()); }
CGFloat MXZFont(CGFloat v) { return round(v * MXZoom() * 2) / 2; }
void MXZoomImage(NSImage *i) {
    static NSHashTable *done; if (!done) done = [NSHashTable hashTableWithOptions:NSPointerFunctionsObjectPointerPersonality];
    if (!i || [done containsObject:i]) return;
    [done addObject:i]; i.size = NSMakeSize(MXZ(i.size.width), MXZ(i.size.height));
}
static NSAttributedString *ZoomText(NSAttributedString *t) {
    NSMutableAttributedString *m = [t mutableCopy];
    [t enumerateAttribute:NSFontAttributeName inRange:NSMakeRange(0, t.length) options:0 usingBlock:^(NSFont *f, NSRange r, BOOL *stop) {
        if (f) [m addAttribute:NSFontAttributeName value:[NSFontManager.sharedFontManager convertFont:f toSize:MXZFont(f.pointSize)] range:r]; }];
    return m;
}
static void ZoomInside(NSView *v) {
    v.autoresizesSubviews = NO;
    if ([v isKindOfClass:NSScrollView.class]) {                      /* it places its own parts */
        NSView *d = ((NSScrollView *)v).documentView; [d setFrameSize:((NSScrollView *)v).contentSize];
        if ([d isKindOfClass:NSTextView.class]) { NSTextView *t = (NSTextView *)d; NSFont *f = t.font; if (t.textStorage.length) [t.textStorage setAttributedString:ZoomText(t.textStorage)]; else if (f) t.font = [NSFontManager.sharedFontManager convertFont:f toSize:MXZFont(f.pointSize)]; }
        return;
    }
    if ([v isKindOfClass:NSControl.class]) {
        NSCell *c = ((NSControl *)v).cell; BOOL themed = [v.className containsString:@"Theme"] || [v isKindOfClass:NSPopUpButton.class];
        if ([c isKindOfClass:NSButtonCell.class] && ![v isKindOfClass:NSPopUpButton.class]) {
            NSButtonCell *b = (NSButtonCell *)c; MXZoomImage(b.image); MXZoomImage(b.alternateImage);
            if (b.bezelStyle != 2) b.attributedTitle = ZoomText(b.attributedTitle);
        } else if (!themed && c.font) c.font = [NSFontManager.sharedFontManager convertFont:c.font toSize:MXZFont(c.font.pointSize)];
        return;
    }
    if ([v isKindOfClass:NSBox.class]) return;
    for (NSView *s in v.subviews) {                                  /* edges are rounded, not sizes: neighbours stay neighbours */
        NSRect f = s.frame; s.autoresizesSubviews = NO; CGFloat x = MXZ(NSMinX(f)), y = MXZ(NSMinY(f)), w = MXZ(NSMaxX(f)) - x, h = MXZ(NSMaxY(f)) - y;
        if ([s isKindOfClass:NSBox.class]) { if (f.size.width <= 2) w = f.size.width; if (f.size.height <= 2) h = f.size.height; }
        if ([s isKindOfClass:NSPopUpButton.class]) h = MXZ(f.size.height);
        if ([s isKindOfClass:NSTextField.class]) { CGFloat need = ceil(((NSTextField *)s).cell.cellSize.height); if (h < need) { y -= need - h; h = need; } }   /* or the underline is cut */
        s.frame = NSMakeRect(x, y, w, h); ZoomInside(s);
    }
}
void MXZoomTree(NSView *root) { NSSize s = root.frame.size; root.autoresizesSubviews = NO; [root setFrameSize:NSMakeSize(MXZ(s.width), MXZ(s.height))]; ZoomInside(root); }
void MXDrawCentered(NSAttributedString *t, NSRect r) { NSSize s = t.size; [t drawAtPoint:NSMakePoint(round(NSMidX(r) - s.width / 2), round(NSMidY(r) - s.height / 2))]; }

NSImage *MXThemeImage(NSString *name) { NSImage *i = [NSImage imageNamed:name]; MXZoomImage(i); return i; }

void MXComposite(NSImage *image, NSPoint p, CGFloat alpha) {
    NSSize s = image.size; if (NSGraphicsContext.currentContext.isFlipped) p.y -= s.height;
    [image drawInRect:(NSRect){p, s} fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:alpha respectFlipped:YES hints:nil];
}

void MXFillVerticalGradient(NSRect r, NSColor *from, NSColor *to) {
    [NSGraphicsContext saveGraphicsState]; NSRectClip(r);
    [[[NSGradient alloc] initWithStartingColor:from endingColor:to] drawFromPoint:r.origin toPoint:NSMakePoint(NSMinX(r), NSMaxY(r)) options:0];
    [NSGraphicsContext restoreGraphicsState];
}

NSString *MXLocalized(NSString *key) { return [NSBundle.mainBundle localizedStringForKey:key value:@"" table:nil]; }

@implementation MXThemeElement { NSString *_base; NSMutableDictionary<NSString *, NSString *> *_parent; }
- (instancetype)initWithBaseName:(NSString *)name { if ((self = [super init])) { _base = [name copy]; _parent = [NSMutableDictionary dictionary]; } return self; }
- (void)setVariant:(NSString *)variant inheritsFromVariant:(NSString *)parent { _parent[variant] = parent; }
- (NSImage *)part:(NSString *)part of:(NSString *)variant {
    for (NSString *v = variant; v; v = _parent[v]) {
        NSString *tail = [v isEqual:@"base"] ? @"" : [@"-" stringByAppendingString:v];
        NSImage *i = MXThemeImage([NSString stringWithFormat:@"%@-%@%@", _base, part, tail]); if (i) return i;
    }
    return nil;
}
- (void)drawVariant:(NSString *)variant inRect:(NSRect)r inView:(NSView *)view alpha:(CGFloat)alpha {
    NSImage *l = [self part:@"left-cap" of:variant], *m = [self part:@"interior" of:variant], *e = [self part:@"right-cap" of:variant];
    if (!l || !m || !e) { NSLog(@"incomplete image %@ (%@)", _base, variant); return; }
    CGFloat h = MAX(MAX(l.size.height, e.size.height), m.size.height), sign = view.isFlipped ? -1 : 1, base = r.origin.y + (view.isFlipped ? h : 0);
    CGFloat mid = r.size.width - l.size.width - e.size.width, x = r.origin.x + l.size.width, off = sign * (h - m.size.height);
    MXComposite(l, NSMakePoint(r.origin.x, base + sign * (h - l.size.height)), alpha);
    [NSGraphicsContext saveGraphicsState]; NSRectClip(NSMakeRect(x, r.origin.y + off, mid, r.size.height));
    /* The original repeats this strip. Its columns are all alike, so one stretched copy looks the same, at any size and without seams. */
    CGFloat over = m.size.width, y = base + off - (view.isFlipped ? m.size.height : 0);
    [m drawInRect:NSMakeRect(x - over, y, mid + 2 * over, m.size.height) fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:alpha respectFlipped:YES hints:nil];
    [NSGraphicsContext restoreGraphicsState];
    MXComposite(e, NSMakePoint(x + mid, base + sign * (h - e.size.height)), alpha);
}
@end
