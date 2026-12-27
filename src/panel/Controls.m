#import "Controls.h"
#import "Visor.h"

static void ClipToBounds(NSView *v) {                                /* apps built with the 14 SDK may be asked to draw outside their bounds */
    if (@available(macOS 14, *)) v.clipsToBounds = YES;
}

@interface MXSimpleColorView : NSView @end
@implementation MXSimpleColorView { NSColor *color; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super initWithCoder:c])) { color = [c decodeObjectForKey:@"MXSimpleColorViewColor"] ?: [NSColor whiteColorWithIntensity:0x33]; ClipToBounds(self); } return self;
}
- (BOOL)isOpaque { return YES; }
- (void)drawRect:(NSRect)r { [color set]; NSRectFill(r); }
@end

@interface MXBox : NSBox @end
@implementation MXBox
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super initWithCoder:c]) && self.boxType == NSBoxSeparator) {
        NSRect f = self.frame; if (f.size.height >= f.size.width) f.size.width = 2; else f.size.height = 2; self.frame = f;
    } return self;
}
- (void)drawRect:(NSRect)dirty {
    if (self.boxType != NSBoxSeparator) { [super drawRect:dirty]; return; }
    NSRect b = self.bounds, a = b, z; BOOL up = b.size.height > b.size.width;
    if (up) a.size.width = 1; else a.size.height = 1;
    z = NSOffsetRect(a, up, !up);
    [NSColor.grooveHighlightThemeColor set]; NSRectFill(NSIntegralRect(a)); [NSColor.grooveShadowThemeColor set]; NSRectFill(NSIntegralRect(z));
}
@end

@interface MXGroupBox : NSView @end
@implementation MXGroupBox { NSColor *fFillColor, *fStrokeColor; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super initWithCoder:c])) { fStrokeColor = [c decodeObjectForKey:@"MXStrokeColor"]; fFillColor = [c decodeObjectForKey:@"MXFillColor"]; } return self;
}
- (void)drawRect:(NSRect)dirty {
    [fStrokeColor ?: NSColor.grayColor set]; [[NSBezierPath bezierPathWithRoundedRect:self.bounds cornerRadius:MXZ(4)] fill];
    [fFillColor ?: [NSColor whiteColorWithIntensity:0x4d] set]; [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(self.bounds, 1, 1) cornerRadius:MXZ(4) - 1] fill];
}
@end
@interface MXElementGroupBox : MXGroupBox @end
@implementation MXElementGroupBox @end
@interface MXKnobGroupBox : NSView @end
@implementation MXKnobGroupBox
- (void)drawRect:(NSRect)dirty { [NSBezierPath drawElementGroupBackground:self.bounds cornerRadius:MXZ(18)]; }
@end

#pragma mark Text

@interface MXThemeTextField : NSTextField @end
@implementation MXThemeTextField
- (void)awakeFromNib { [super awakeFromNib]; [self resetThemeFont]; }
- (void)resetThemeFont { self.attributedStringValue = [self.stringValue themeControlTitleAttributedString]; }
- (void)setEnabled:(BOOL)e { [super setEnabled:e]; [self resetThemeFont]; }
@end
@interface MXThemeSectionHeaderTextField : MXThemeTextField @end
@implementation MXThemeSectionHeaderTextField
- (void)resetThemeFont { self.attributedStringValue = [self.stringValue themeSectionHeaderAttributedString]; }
@end
@interface MXThemePopUpLabelTextField : MXThemeTextField @end
@implementation MXThemePopUpLabelTextField
- (void)resetThemeFont { self.attributedStringValue = [self.stringValue themePopUpLabelAttributedStringWithStyle:self.isEnabled ? 0 : MXStyleDisabled]; }
@end
@interface MXSmallThemeTextField : MXThemeTextField @end
@implementation MXSmallThemeTextField
- (void)resetThemeFont { self.attributedStringValue = [self.stringValue themeSmallTextAttributedStringWithStyle:self.isEnabled ? 0 : MXStyleDisabled]; }
@end

@implementation MXKeyValueTextView { NSMutableArray *_order; NSMutableDictionary *_entries; }
- (void)setValue:(id)v forKey:(NSString *)k {
    if (!_order) { _order = [NSMutableArray array]; _entries = [NSMutableDictionary dictionary]; }
    if (![_order containsObject:k]) [_order addObject:k];
    _entries[k] = v;
}
- (void)tile {                                                       /* keys right aligned against the values */
    NSMutableAttributedString *all = [NSMutableAttributedString new]; CGFloat w = 0;
    NSDictionary *bold = @{NSFontAttributeName: [NSFont fontWithName:@"TrebuchetMS-Bold" size:MXZFont(11)] ?: [NSFont boldSystemFontOfSize:MXZFont(11)], NSForegroundColorAttributeName: NSColor.whiteColor};
    NSDictionary *plain = @{NSFontAttributeName: [NSFont fontWithName:@"TrebuchetMS" size:MXZFont(11)] ?: [NSFont systemFontOfSize:MXZFont(11)], NSForegroundColorAttributeName: NSColor.whiteColor};
    for (NSString *k in _order) {
        [all appendAttributedString:[[NSAttributedString alloc] initWithString:[NSString stringWithFormat:@"\t%@\t", k] attributes:bold]];
        [all appendAttributedString:[[NSAttributedString alloc] initWithString:[_entries[k] stringByAppendingString:k == _order.lastObject ? @"" : @"\n"] attributes:plain]];
        w = MAX(w, [k sizeWithAttributes:bold].width);
        NSUInteger from = all.length - [_entries[k] length] - (k == _order.lastObject ? 0 : 1);      /* further keys within a value */
        for (NSTextCheckingResult *m in [[NSRegularExpression regularExpressionWithPattern:@"\\b[A-Z][a-z]+:" options:0 error:NULL] matchesInString:_entries[k] options:0 range:NSMakeRange(0, [_entries[k] length])]) [all addAttributes:bold range:NSMakeRange(from + m.range.location, m.range.length)];
    }
    NSMutableParagraphStyle *p = [NSParagraphStyle.defaultParagraphStyle mutableCopy];
    p.tabStops = @[[[NSTextTab alloc] initWithType:NSRightTabStopType location:ceil(w) + 2], [[NSTextTab alloc] initWithType:NSLeftTabStopType location:ceil(w) + 6]];
    [all addAttribute:NSParagraphStyleAttributeName value:p range:NSMakeRange(0, all.length)];
    [self.textStorage setAttributedString:all]; self.needsDisplay = YES;
}
@end

#pragma mark Buttons

@interface MXButton : NSButton @end
@implementation MXButton @end

@interface MXButtonCell : NSButtonCell @end
@implementation MXButtonCell { NSColor *fHighlightColor; }
- (instancetype)initWithCoder:(NSCoder *)c {
    if ((self = [super initWithCoder:c])) { fHighlightColor = [c decodeObjectForKey:@"MXHighlightColor"]; if (self.bezelStyle == 2) [self resetThemeFont]; } return self;
}
- (void)resetThemeFont { self.attributedTitle = [self.title themeControlTitleAttributedString]; }
- (void)setTitle:(NSString *)t { [super setTitle:t]; [self resetThemeFont]; }
- (NSColor *)highlightColor { return fHighlightColor ?: [NSColor colorWithDeviceRed:0 green:0.1 blue:0.85 alpha:self.isEnabled ? 1 : 0.4]; }
- (void)drawWithFrame:(NSRect)r inView:(NSView *)v {
    NSUInteger s = self.bezelStyle;
    if (s == 1) [self drawPush:r inView:v radius:MXZ(60)];
    else if (s == 8 || s == 11) [self drawPush:r inView:v radius:MXZ(4)];
    else if (s == 2 && !self.isBordered) [self drawSwitch:r inView:v];
    else [super drawWithFrame:r inView:v];
}
- (void)drawSwitch:(NSRect)r inView:(NSView *)v {
    BOOL down = self.isHighlighted; self.highlighted = NO; [super drawWithFrame:r inView:v]; self.highlighted = down;
    if (down) { [[NSColor colorWithDeviceWhite:0 alpha:0.4] set]; NSRectFillUsingOperation(NSInsetRect([self imageRectForBounds:v.bounds], 4, 4), NSCompositingOperationSourceOver); }
}
- (void)drawPush:(NSRect)f inView:(NSView *)v radius:(CGFloat)radius {
    CGFloat full = MXZ(19), inset = radius > MXZ(6) ? (f.size.height < full ? MXZ(3) : MXZ(5)) : MXZ(2), a = self.isEnabled ? 1 : 0.4;
    NSRect r = NSInsetRect(NSOffsetRect(f, 0.5, 0.5), inset, inset);
    if (f.size.height >= full && r.size.height > full) r.size.height = full;
    NSRect gloss = r; gloss.size.height /= 2; gloss.origin.y -= gloss.size.height * 0.2 + 1; gloss = NSInsetRect(gloss, MXZ(4), 0);
    [NSGraphicsContext saveGraphicsState];
    [NSColor.grayColor set]; [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(r, -1, -1) cornerRadius:radius] stroke];
    NSBezierPath *body = [NSBezierPath bezierPathWithRoundedRect:r cornerRadius:radius]; [body addClip];
    NSColor *black = [NSColor colorWithDeviceWhite:0 alpha:a]; BOOL primary = [self.keyEquivalent isEqual:@"\r"];
    if (self.isHighlighted || primary || (self.state == 1 && self.showsStateBy)) {
        CGFloat x = self.isHighlighted ? 0.55 : 0.75, y = self.isHighlighted ? 0.05 : 0.25;
        MXFillVerticalGradient(r, [self.highlightColor blendedColorWithFraction:x ofColor:black], [self.highlightColor blendedColorWithFraction:y ofColor:black]);
    } else { [black set]; [body fill]; }
    [[NSBezierPath bezierPathWithRoundedRect:gloss cornerRadius:radius] addClip];
    MXFillVerticalGradient(gloss, [NSColor colorWithDeviceWhite:1 alpha:0.55 * a], [NSColor colorWithDeviceWhite:1 alpha:0.15 * a]);
    [NSGraphicsContext restoreGraphicsState];
    if (self.imagePosition != NSNoImage && self.image) { [self drawInteriorWithFrame:r inView:v]; return; }
    NSMutableAttributedString *t = [self.attributedTitle mutableCopy];
    [t addAttribute:NSForegroundColorAttributeName value:[NSColor colorWithDeviceWhite:0.9 alpha:a] range:NSMakeRange(0, t.length)];
    MXDrawCentered(t, r);
}
@end

static CGFloat Odd(CGFloat v) { return 2 * MAX(0, round((v * MXZoom() - 1) / 2)) + 1; }
static NSColor *RGB(int c) { return [NSColor colorWithCalibratedRed:(c >> 16) / 255.0 green:(c >> 8 & 255) / 255.0 blue:(c & 255) / 255.0 alpha:1]; }
@implementation MXLightedButtonCell
+ (CGFloat)side { return Odd(17); }
- (NSString *)look { return [_kind hasPrefix:@"row"] ? _kind : [_kind stringByAppendingString:self.state == 1 ? @"-lit" : _halfLit ? @"-half-lit" : @"-dim"]; }
- (void)setHalfLit:(BOOL)h { _halfLit = h; [(NSControl *)self.controlView setNeedsDisplay:YES]; }
- (void)drawWithFrame:(NSRect)f inView:(NSView *)v {
    static NSDictionary *inks; if (!inks) inks = @{ /* rim, inner line, edge of the face, its middle, sign */
        @"mute-lit": @[@0x1a1818, @0x8a4c20, @0xf47c30, @0xffc860, @0x000000], @"mute-half-lit": @[@0x000000, @0x8a5038, @0xf8a681, @0xffffe0, @0x000000],
        @"solo-lit": @[@0x1a1818, @0x897420, @0xeed024, @0xfff0a0, @0x000000], @"link-lit": @[@0x1a1818, @0x345069, @0x3f80c0, @0x88c8b0, @0x1c1c1c] };
    NSArray *ink = inks[self.look] ?: @[@0x1a1818, @0x636263, @0x9c9ea0, @0xffffff, @0x2a2a2a]; NSColor *(^c)(int) = ^(int i) { return RGB([ink[i] intValue]); };
    CGFloat s = MIN(f.size.width, f.size.height), h = Odd(9), t = MAX(1, round(MXZoom())); NSRect r = NSMakeRect(0, 0, s, s), in = NSInsetRect(r, 2 * t, 2 * t);
    [NSGraphicsContext saveGraphicsState]; NSAffineTransform *m = [NSAffineTransform transform]; [m translateXBy:f.origin.x yBy:f.origin.y + (v.isFlipped ? s : 0)]; [m scaleXBy:1 yBy:v.isFlipped ? -1 : 1]; [m concat];
    CGContextRef g = NSGraphicsContext.currentContext.CGContext; CGContextSetAlpha(g, self.isEnabled ? 1 : 0.4); CGContextBeginTransparencyLayer(g, NULL);
    [c(0) set]; NSRectFill(r); [c(1) set]; NSRectFill(NSInsetRect(r, t, t));
    [[[NSGradient alloc] initWithStartingColor:c(3) endingColor:c(2)] drawInRect:in relativeCenterPosition:NSZeroPoint];
    [c(4) set]; CGFloat mid = s / 2, low = (s - h) / 2;                /* s and h are odd: low is whole, mid is the middle of a pixel */
    if ([_kind hasPrefix:@"row"]) {
        CGFloat w = Odd(2.6); NSRectFill(NSMakeRect(low, mid - w / 2, h, w)); if ([_kind isEqual:@"row-add"]) NSRectFill(NSMakeRect(mid - w / 2, low, w, h));
    } else if ([_kind isEqual:@"mute"]) {                            /* an M, mirrored about its middle */
        CGFloat w = MAX(2, round(2.4 * MXZoom())), l = low, e = low + h, d = w * 1.25; NSPoint p[] = {{l, low}, {l, e}, {l + w, e}, {mid, e - h * 0.55}, {e - w, e}, {e, e}, {e, low}, {e - w, low}, {e - w, e - d}, {mid, e - h * 0.55 - d}, {l + w, e - d}, {l + w, low}};
        NSBezierPath *b = [NSBezierPath bezierPath]; [b appendBezierPathWithPoints:p count:12]; [b closePath]; [b fill];
    } else if ([_kind isEqual:@"solo"]) {                            /* the panel's S, fitted to whole points */
        NSFont *font = NSFont.primaryThemeFont; CGGlyph q; UniChar u = 'S'; CTFontGetGlyphsForCharacters((CTFontRef)font, &u, &q, 1); CGPathRef path = CTFontCreatePathForGlyph((CTFontRef)font, q, NULL); CGRect b = CGPathGetBoundingBox(path); CGFloat w = h - 2 * t;
        CGContextTranslateCTM(g, mid - w / 2, low); CGContextScaleCTM(g, w / b.size.width, h / b.size.height); CGContextTranslateCTM(g, -b.origin.x, -b.origin.y); CGContextAddPath(g, path); CGContextFillPath(g); CGPathRelease(path);
    } else for (int i = 0; i < 2; i++) {                             /* two arrows, the second is the first turned half round */
        CGFloat w = Odd(1), y = mid + Odd(6) / 2 + 0.5 - 0.5 * fmod(Odd(6) + 1, 2), a = round(2.4 * MXZoom()) + 0.5, e = low + h + t; y = floor(y) + 0.5;
        NSRectFill(NSMakeRect(low - t, y - w / 2, h + 2 * t - a, w)); NSBezierPath *b = [NSBezierPath bezierPath]; [b moveToPoint:NSMakePoint(e, y)]; [b lineToPoint:NSMakePoint(e - a - t, y + a)]; [b lineToPoint:NSMakePoint(e - a - t, y - a)]; [b closePath]; [b fill];
        CGContextTranslateCTM(g, s, s); CGContextRotateCTM(g, M_PI);
    }
    CGContextEndTransparencyLayer(g); if (self.isHighlighted) { [[NSColor colorWithDeviceWhite:0 alpha:0.25] set]; NSRectFillUsingOperation(r, NSCompositingOperationSourceOver); }
    [NSGraphicsContext restoreGraphicsState];
}
@end

#pragma mark Menus

@interface MXMenuButton () - (NSNumber *)boundTag; @end
@interface MXPopUpButtonCell : NSPopUpButtonCell @property (nonatomic, strong) NSImage *invalidImage; @end
@implementation MXPopUpButtonCell { NSImage *fImage; }
- (NSImage *)image { return fImage; }
- (void)setImage:(NSImage *)i { fImage = i; }
- (void)drawWithFrame:(NSRect)r inView:(NSView *)v {
    static MXThemeElement *box; if (!box) box = [[MXThemeElement alloc] initWithBaseName:@"popup-control"];
    BOOL invalid = ((MXMenuButton *)v).selectionIsInvalid;
    if (((MXMenuButton *)v).visor) {                                  /* the setting, not the menu: that has no entry for none */
        int s = [(MXMenuButton *)v boundTag].intValue; NSInteger at = [self indexOfItemWithTag:s]; MXDrawVisor(v.bounds, s, s && at >= 0 && ![self itemAtIndex:at].isEnabled); return;
    }
    if (fImage) {
        MXComposite(invalid && _invalidImage ? _invalidImage : fImage, r.origin, 1);
        if (invalid) MXDrawCentered([[NSAttributedString alloc] initWithString:@"!" attributes:@{NSForegroundColorAttributeName: NSColor.whiteColor, NSFontAttributeName: [NSFont menuFontOfSize:MXZFont(16)]}], r);
        return;
    }
    [box drawVariant:@"base" inRect:r inView:v alpha:self.isEnabled ? 1 : 0.33];
    if (self.numberOfItems < 1) return;
    NSAttributedString *t = [((MXMenuButton *)v).instead ?: self.selectedItem.title ?: @"" themeMenuTextAttributedStringWithStyle:invalid ? MXStyleDisabled | MXStyleUnavailable : self.isEnabled ? 0 : MXStyleDisabled];
    MXDrawCentered(t, r);
}
@end

@implementation MXMenuButton
- (BOOL)isFlipped { return NO; }
- (void)awakeFromNib {
    [super awakeFromNib];
    NSPopUpButtonCell *old = self.cell; MXPopUpButtonCell *c = [[MXPopUpButtonCell alloc] initTextCell:old.stringValue pullsDown:NO];
    c.autoenablesItems = old.autoenablesItems; c.altersStateOfSelectedItem = YES; c.usesItemFromMenu = NO; c.enabled = old.isEnabled;
    if (![self infoForBinding:NSContentBinding]) c.menu = old.menu;
    NSInteger i = old.indexOfSelectedItem; self.cell = c; if (i >= 0 && i < self.numberOfItems) [self selectItemAtIndex:i];
    NSRect f = self.frame; f.size.height = 23; self.frame = f;                 /* the nib's size; MXZoomTree comes after */
}
- (NSNumber *)boundTag {
    NSDictionary *b = [self infoForBinding:NSSelectedTagBinding]; id v = [b[NSObservedObjectKey] valueForKeyPath:b[NSObservedKeyPathKey]];
    return [v respondsToSelector:@selector(intValue)] ? v : nil;
}
- (void)setMenu:(NSMenu *)m { NSNumber *tag = [self boundTag]; [super setMenu:m]; if (tag) [self selectItemWithTag:tag.intValue]; }
- (void)mouseDown:(NSEvent *)e {
    [super mouseDown:e]; [self storeSelection];
}
/* Every choice ends here, by mouse or keyboard. */
- (void)viewDidMoveToWindow {
    [super viewDidMoveToWindow]; NSNotificationCenter *c = NSNotificationCenter.defaultCenter; [c removeObserver:self name:NSMenuDidSendActionNotification object:nil];
    if (self.window) [c addObserver:self selector:@selector(menuSentAction:) name:NSMenuDidSendActionNotification object:nil];
}
- (void)menuSentAction:(NSNotification *)n {
    NSMenuItem *i = n.userInfo[@"MenuItem"]; if (n.object != self.menu || i.menu != self.menu) return;
    [self selectItem:i]; [self storeSelection];
}
- (void)storeSelection {
    NSDictionary *b = [self infoForBinding:NSSelectedTagBinding]; if (b && self.selectedItem) [b[NSObservedObjectKey] setValue:@(self.selectedItem.tag) forKeyPath:b[NSObservedKeyPathKey]];
}
- (void)setVisor:(BOOL)on { _visor = on; self.needsDisplay = YES; }
- (void)setInstead:(NSString *)s { if (s != _instead && ![s isEqual:_instead]) { _instead = [s copy]; self.needsDisplay = YES; } }
- (void)setSelectionIsInvalid:(BOOL)x { if (_selectionIsInvalid != x) { _selectionIsInvalid = x; self.needsDisplay = YES; } }
- (NSImage *)image { return ((NSCell *)self.cell).image; }
- (void)setImage:(NSImage *)i { ((NSCell *)self.cell).image = i; self.needsDisplay = YES; if (i) [self setFrameSize:i.size]; }
- (NSImage *)invalidImage { return ((MXPopUpButtonCell *)self.cell).invalidImage; }
- (void)setInvalidImage:(NSImage *)i { ((MXPopUpButtonCell *)self.cell).invalidImage = i; }
@end

#pragma mark Channel order

@interface MXChannelBlockView : NSView
@property (nonatomic) int portIndex, channelCount; @property (nonatomic, copy) NSString *label; @property (nonatomic, weak) MXChannelReorderingView *reorderingView;
@end
@interface MXChannelReorderingView () - (void)startDragging:(MXChannelBlockView *)v; @end
@implementation MXChannelBlockView { NSTextField *_text; NSImageView *_icon; }
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) {
        _text = [[NSTextField alloc] initWithFrame:NSZeroRect];
        _text.alignment = NSTextAlignmentCenter; _text.editable = _text.selectable = _text.drawsBackground = _text.bordered = _text.enabled = NO;
        _text.textColor = NSColor.whiteColor; _text.font = NSFont.controlThemeFont;
        _icon = [[NSImageView alloc] initWithFrame:NSZeroRect]; _icon.enabled = NO;
        [self addSubview:_text]; [self addSubview:_icon]; [self layOut:NO];
    } return self;
}
- (void)layOut:(BOOL)compact {
    NSRect b = self.bounds; CGFloat h = compact ? MXZ(34) : MXZ(42); _icon.hidden = compact; _icon.frame = NSMakeRect(round(NSMidX(b) - MXZ(68) / 2), MXZ(14), MXZ(68), MXZ(68));
    _text.frame = NSMakeRect(0, compact ? floor((b.size.height - h) / 2) : NSMidY(b) + MXZ(13), b.size.width, h);
}
- (void)setImage:(NSImage *)i { _icon.image = i; }
- (void)setStringValue:(NSString *)s { _text.attributedStringValue = [s themePopUpLabelAttributedStringWithStyle:_channelCount ? 0 : MXStyleDisabled]; }
- (void)setChannelCount:(int)n { _channelCount = n; _icon.alphaValue = n ? 1 : 0.4; }
- (void)drawRect:(NSRect)d {
    uint8_t ink[] = {0x1b, 0x75, 0x33}; NSRect r = self.bounds;
    for (int i = 0; i < 3; i++, r = NSInsetRect(r, 1, 1)) { [[NSColor whiteColorWithIntensity:ink[i]] set]; [[NSBezierPath bezierPathWithRoundedRect:r cornerRadius:MXZ(self.bounds.size.height > MXZ(60) ? 12 : 9) - i] fill]; }
}
- (NSView *)hitTest:(NSPoint)p { return [super hitTest:p] ? self : nil; }
- (void)mouseDown:(NSEvent *)e { [_reorderingView startDragging:self]; }
@end

#define BlockSize (_compact ? MXZ(126) : MXZ(118))
#define BlockHeight (_compact ? MXZ(42) : MXZ(118))
#define BlockLeft (_compact ? MXZ(31) : MXZ(33))
#define BlockLow (_compact ? floor((self.bounds.size.height - BlockHeight) / 2) : 0)
@implementation MXChannelReorderingView { NSMutableArray<MXChannelBlockView *> *_blocks; MXChannelBlockView *_dragged; id _object; NSString *_path; CGFloat _lastX; }
- (void)setCompact:(BOOL)on { _compact = on; for (MXChannelBlockView *v in _blocks) { v.frame = NSMakeRect(v.frame.origin.x, BlockLow, BlockSize, BlockHeight); [v layOut:on]; } [self tile:NO]; self.needsDisplay = YES; }
- (CGFloat)gap { NSUInteger n = _blocks.count; return n ? floor((self.bounds.size.width - BlockSize * (CGFloat)n) / n) : 0; }
- (void)setBlockDescriptions:(NSArray<NSDictionary *> *)list {
    for (NSView *v in _blocks) [v removeFromSuperview];
    _blocks = [NSMutableArray array];
    for (NSDictionary *d in list) {
        MXChannelBlockView *v = [[MXChannelBlockView alloc] initWithFrame:NSMakeRect(NSMinX(self.bounds), BlockLow, BlockSize, BlockHeight)];
        v.reorderingView = self; v.label = d[@"label"]; [v setImage:MXThemeImage(d[@"icon"])]; v.portIndex = [d[@"portIndex"] intValue]; v.channelCount = [d[@"channelCount"] intValue];
        [_blocks addObject:v]; [self addSubview:v];
    }
    [self relabel]; [self tile:NO];
}
- (void)relabel {
    int first = 1;
    for (MXChannelBlockView *v in _blocks) {
        int n = v.channelCount; v.stringValue = n < 1 ? [NSString stringWithFormat:@"%@\ndisabled", v.label] : [NSString stringWithFormat:@"%@\nch. %d - %d", v.label, first, first + n - 1];
        if (n > 0) first += n;
    }
}
- (void)tile:(BOOL)animate {
    CGFloat x = BlockLeft, step = BlockSize + [self gap];
    [NSAnimationContext beginGrouping];
    for (MXChannelBlockView *v in _blocks) {
        NSRect f = v.frame; f.origin.x = x; x += step; if (v == _dragged) continue;
        if (animate) v.animator.frame = f; else v.frame = f;
    }
    [NSAnimationContext endGrouping];
    if (animate) { [_object setValue:[_blocks valueForKey:@"portIndex"] forKeyPath:_path]; [self relabel]; }
}
- (void)setChannelCount:(int)n forPortIndex:(int)port { for (MXChannelBlockView *v in _blocks) if (v.portIndex == port) v.channelCount = n; [self relabel]; }
- (void)startDragging:(MXChannelBlockView *)v {
    [v removeFromSuperview]; [self addSubview:v]; _dragged = v; _lastX = NSApp.currentEvent.locationInWindow.x;
    for (;;) {
        NSEvent *e = [self.window nextEventMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged]; if (e.type == NSEventTypeLeftMouseUp) break;
        NSInteger n = _blocks.count, to = MAX(0, MIN(n - 1, (NSInteger)([self convertPoint:e.locationInWindow fromView:nil].x / (self.bounds.size.width / n)))), from = [_blocks indexOfObject:v];
        NSRect f = v.frame; f.origin.x = MAX(NSMinX(self.bounds), MIN(NSMaxX(self.bounds) - BlockSize, f.origin.x + [self convertSize:NSMakeSize(e.locationInWindow.x - _lastX, 0) fromView:nil].width)); v.frame = f; _lastX = e.locationInWindow.x;
        if (to != from) { [_blocks exchangeObjectAtIndex:from withObjectAtIndex:to]; [self tile:YES]; }
    }
    _dragged = nil; [self tile:YES];
}
- (void)sortTo:(NSArray *)order {
    if (![order isKindOfClass:NSArray.class]) return;
    NSMutableArray *sorted = [NSMutableArray array];
    for (NSNumber *p in order) for (MXChannelBlockView *v in _blocks) if (v.portIndex == p.intValue && ![sorted containsObject:v]) [sorted addObject:v];
    if (sorted.count == _blocks.count && ![sorted isEqual:_blocks]) { _blocks = sorted; [self tile:NO]; [self relabel]; }
    self.needsDisplay = YES;
}
- (void)bind:(NSString *)name toObject:(id)o withKeyPath:(NSString *)path options:(NSDictionary *)opt {
    if (![name isEqual:@"portOrder"]) { [super bind:name toObject:o withKeyPath:path options:opt]; return; }
    _object = o; _path = [path copy]; [o addObserver:self forKeyPath:path options:0 context:(void *)@"portOrder"]; [self sortTo:[o valueForKeyPath:path]];
}
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x { [self sortTo:[_object valueForKeyPath:_path]]; }
- (void)drawRect:(NSRect)d {
    CGFloat x = 0, step = BlockSize + [self gap], side = MXZ(21), mid = floor(side / 2), top = _compact ? BlockLow + floor((BlockHeight - side) / 2) : MXZ(97), low = MXZ(58);
    for (NSUInteger i = 1; i <= _blocks.count; i++, x += step) {    /* the numbered squares and the lines from them to the blocks */
        [NSColor.lightGrooveHighlightThemeColor set]; if (_compact) NSRectFill(NSMakeRect(x + side, top + mid, BlockLeft - side, 1)); else { NSRectFill(NSMakeRect(x + mid, low, 1, top - low + 1)); NSRectFill(NSMakeRect(x + mid, low, BlockLeft - mid, 1)); }
        [NSBezierPath drawElementGroupBackground:NSMakeRect(x, top, side, side) cornerRadius:MXZ(4)];
        NSAttributedString *t = [[NSString stringWithFormat:@"%lu", (unsigned long)i] themeControlTitleAttributedString];
        MXDrawCentered(t, NSMakeRect(x, top, side, side));
    }
}
@end

#pragma mark Tabs

/* 1.1.4 has 12 on each side of the label (0x24679). Bernardo knows the wider tabs of the manual's pictures as the original: 36 there. */
#define TabHeight MXZ(33)
/* The 610's seven tabs keep the 12, or they would not fit. The guide's pictures show them so. */
@implementation MXTabItem
- (void)setDisabledBecause:(NSString *)s { if (s == _disabledBecause || [s isEqual:_disabledBecause]) return; _disabledBecause = [s copy]; [(MXTabView *)self.tabView performSelector:@selector(itemsChanged)]; }
- (void)setLabel:(NSString *)s { [super setLabel:s]; self.tabView.needsDisplay = YES; }
@end
static CGFloat FixedWidth(NSTabViewItem *i) { return [i isKindOfClass:MXTabItem.class] ? MXZ(((MXTabItem *)i).fixedWidth) : 0; }
@implementation MXTabView { MXThemeElement *_tab; NSTabViewItem *_pressed; NSArray<NSString *> *_notes; }
- (CGFloat)padding { return FixedWidth(self.tabViewItems.firstObject) ? MXZ(12) : MXZ(36); }
- (instancetype)initWithCoder:(NSCoder *)c { if ((self = [super initWithCoder:c])) ClipToBounds(self); return self; }
- (NSRect)rectForItem:(NSTabViewItem *)item {
    CGFloat x = 0;
    for (NSTabViewItem *i in self.tabViewItems) {
        CGFloat w = (FixedWidth(i) ?: ceil([i.label themeTabLabelAttributedStringWithStyle:MXStyleSelected | MXStylePressed].size.width)) + 2 * self.padding;
        if (i == item) return NSMakeRect(x, 0, w, TabHeight);
        x += w + 1;
    }
    return NSZeroRect;
}
- (NSRect)labelRectForItem:(NSTabViewItem *)i { return NSInsetRect([self rectForItem:i], self.padding, 0); }
- (void)itemsChanged {                                               /* a tool tip's owner is not kept by the view */
    [self removeAllToolTips]; NSMutableArray *n = [NSMutableArray array]; self.needsDisplay = YES;
    for (NSTabViewItem *i in self.tabViewItems) if ([i isKindOfClass:MXTabItem.class] && ((MXTabItem *)i).disabledBecause) { NSString *s = ((MXTabItem *)i).disabledBecause; [n addObject:s]; [self addToolTipRect:[self rectForItem:i] owner:s userData:NULL]; }
    _notes = n;
}
- (NSRect)contentRect { NSRect b = self.bounds; return NSMakeRect(MXZ(10), TabHeight, b.size.width - 2 * MXZ(10), b.size.height - TabHeight - MXZ(13)); }
- (NSTabViewItem *)tabViewItemAtPoint:(NSPoint)p { for (NSTabViewItem *i in self.tabViewItems) if ([self mouse:p inRect:[self rectForItem:i]]) return i; return nil; }
- (void)mouseDown:(NSEvent *)e { [self mouseDragged:e]; }
- (void)mouseDragged:(NSEvent *)e { _pressed = [self tabViewItemAtPoint:[self convertPoint:e.locationInWindow fromView:nil]]; self.needsDisplay = YES; }
- (void)mouseUp:(NSEvent *)e { [self mouseDragged:e]; NSTabViewItem *i = _pressed; if (i) [self selectTabViewItem:i]; _pressed = nil; self.needsDisplay = YES; if (e.clickCount == 2 && [i isKindOfClass:MXTabItem.class] && ((MXTabItem *)i).rename) ((MXTabItem *)i).rename(); }
- (void)selectTabViewItem:(NSTabViewItem *)i { [super selectTabViewItem:i]; self.needsDisplay = YES; }
- (void)drawTab:(NSTabViewItem *)item first:(BOOL)first {
    if (!_tab) { _tab = [[MXThemeElement alloc] initWithBaseName:@"tab"]; [_tab setVariant:@"leftmost-selected" inheritsFromVariant:@"selected"]; [_tab setVariant:@"selected" inheritsFromVariant:@"base"]; [_tab setVariant:@"leftmost" inheritsFromVariant:@"base"]; }
    BOOL on = item == self.selectedTabViewItem; NSRect t = [self rectForItem:item], r = NSOffsetRect(t, 0, MXZ(2));
    if (first) {
        r.size.height += MXZ(30); [_tab drawVariant:@"leftmost" inRect:r inView:self alpha:1];
        r.size.width -= 1; if (on) [_tab drawVariant:@"leftmost-selected" inRect:r inView:self alpha:1];
    } else { [_tab drawVariant:@"base" inRect:r inView:self alpha:1]; if (on) [_tab drawVariant:@"selected" inRect:NSInsetRect(r, 1, 0) inView:self alpha:1]; }
    NSAttributedString *s = [item.label themeTabLabelAttributedStringWithStyle:(on ? MXStyleSelected : 0) | (item == _pressed ? MXStylePressed : 0) | ([item isKindOfClass:MXTabItem.class] && ((MXTabItem *)item).disabledBecause ? MXStyleDisabled : 0)]; NSSize z = s.size;
    [s drawInRect:NSMakeRect(round(NSMidX(t) - z.width / 2), t.origin.y + MXZ(z.height / MXZoom() - 11), ceil(z.width), t.size.height)];
}
- (void)drawRect:(NSRect)dirty {
    NSRect c = self.bounds; c.origin.y += TabHeight; c.size.height -= TabHeight;
    if (NSIntersectsRect(c, dirty)) [NSBezierPath drawTabBackground:c inExposedRect:dirty cornerRadius:MXZ(4)];
    BOOL first = YES; for (NSTabViewItem *i in self.tabViewItems) { [self drawTab:i first:first]; first = NO; }
}
@end
