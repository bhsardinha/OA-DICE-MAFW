/* The Mixer tab of the 2626 (MXMixerControllerProFire2626), the five of the 610 (MX610MixerController) and all they hold, rebuilt from 1.1.4. Lengths are the nib's, through MXZ. */
#import "Status.h"
#import "Visor.h"
#import "AuxMix.h"
#import "Window.h"
#import "Mixer.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

enum { AuxRows = 7, RowHeight = 43, RowsBottom = 285 };               /* aux row 1 is the top one */
static const float FaderMarks[] = {-84, -70, -50, -30, -20, -10, -3, 0}, MeterMarks[] = {-64, -50, -30, -20, -10, -3, 0};

#pragma mark Faders and knobs

/* A linked pair keeps its difference, also after one of the two has been at the end of its travel. */
@interface MXLinkedSliderView : NSSlider
@property (nonatomic) BOOL linkActive;
- (void)userSet:(double)v;
- (void)updateToolTip;
- (void)scrollBy:(double)steps;                                       /* one step is 1% of the travel */
@end
@implementation MXLinkedSliderView { IBOutlet MXLinkedSliderView *fLinkedSlider; double _offset; @protected double _rest; }
- (void)setLinkActive:(BOOL)on { _linkActive = on; if (on) _offset = self.doubleValue - fLinkedSlider.doubleValue; }
- (BOOL)atEnd { return self.doubleValue <= self.minValue || self.doubleValue >= self.maxValue; }
- (void)store:(double)v {
    v = MAX(self.minValue, MIN(self.maxValue, v)); if (v == self.doubleValue) return;
    NSDictionary *b = [self infoForBinding:NSValueBinding]; if (b) [b[NSObservedObjectKey] setValue:[self number:v] forKeyPath:b[NSObservedKeyPathKey]]; else self.doubleValue = v;
}
- (NSNumber *)number:(double)v { return @((float)v); }
- (void)userSet:(double)v {
    MXLinkedSliderView *o = _linkActive ? fLinkedSlider : nil;
    if (o && !self.atEnd && !o.atEnd) o->_offset = -(_offset = self.doubleValue - o.doubleValue);
    [self store:v]; [o store:self.doubleValue - _offset];
}
- (void)userReset { _offset = 0; [self store:0]; if (_linkActive) { fLinkedSlider->_offset = 0; [fLinkedSlider store:0]; } }
- (void)setObjectValue:(id)v { [super setObjectValue:v]; [self valueChanged]; }
- (void)setDoubleValue:(double)v { [super setDoubleValue:v]; [self valueChanged]; }
- (void)setFloatValue:(float)v { [super setFloatValue:v]; [self valueChanged]; }
- (void)setIntValue:(int)v { [super setIntValue:v]; [self valueChanged]; }
/* Trackpad and wheel, as in the BeBoB panel: fingers or wheel up or right is more, whatever the system's scroll direction. 4 points of trackpad or one
   notch are a step; Control makes it five times finer. What the trackpad sends after the fingers have left is ignored. */
- (void)scrollWheel:(NSEvent *)e {
    if (!self.isEnabled || e.momentumPhase != NSEventPhaseNone) return;
    double d = e.scrollingDeltaY - e.scrollingDeltaX; if (e.isDirectionInvertedFromDevice) d = -d;
    if (e.hasPreciseScrollingDeltas) d /= 4; else if (d) d = copysign(MAX(1, round(fabs(d))), d);
    if (e.phase & NSEventPhaseBegan) _rest = 0;
    if (d) [self scrollBy:e.modifierFlags & NSEventModifierFlagControl ? d / 5 : d];
}
- (void)scrollBy:(double)steps {}
- (void)valueChanged { [self updateToolTip]; self.needsDisplay = YES; }
- (void)updateToolTip {}
- (BOOL)isFlipped { return YES; }
- (BOOL)acceptsFirstResponder { return NO; }
- (BOOL)mouseDownCanMoveWindow { return NO; }
@end

@interface MXSliderCell : NSSliderCell @end
@implementation MXSliderCell @end
@interface MXSliderView : MXLinkedSliderView @end
@implementation MXSliderView                                          /* the travel is logarithmic: y = range * ln(|dB| + 1) / ln(|min|) */
- (NSImage *)cap { return MXThemeImage(@"fadercap"); }
- (CGFloat)range { return self.bounds.size.height - self.cap.size.height; }
- (double)place { return MIN(self.range, self.range * log(fabs(self.doubleValue) + 1) / log(fabs(self.minValue))); }
- (CGFloat)top { return MIN(self.range, ceil(self.place)); }
- (void)scrollBy:(double)steps { [self userSet:[self valueAt:self.place - steps * self.range / 100]]; }
- (double)valueAt:(CGFloat)y { return y <= 0 ? 0 : y >= self.range ? self.minValue : 1 - pow(10, y * log10(fabs(self.minValue)) / self.range); }
- (void)updateToolTip { double v = self.doubleValue; self.toolTip = v <= self.minValue ? @"-\u221e" : [NSString stringWithFormat:@"%.1f dB", v]; }
- (void)drawRect:(NSRect)d {
    NSRect b = self.bounds; NSSize s = self.cap.size; CGFloat x = floor(NSMidX(b)), m = MXZ(14);
    [[NSColor whiteColorWithIntensity:0x78] set]; NSRectFill(NSMakeRect(x - 1, m, 3, b.size.height - 2 * m)); [NSColor.blackColor set]; NSRectFill(NSMakeRect(x, m, 1, b.size.height - 2 * m));
    MXComposite(self.cap, NSMakePoint(round(NSMidX(b) - s.width / 2), self.top + s.height), self.isEnabled ? 1 : 0.55);
}
- (void)mouseDown:(NSEvent *)e {
    if (!self.isEnabled) return;
    if (e.modifierFlags & NSEventModifierFlagOption) { [self userReset]; return; }
    CGFloat y = [self convertPoint:e.locationInWindow fromView:nil].y, h = self.cap.size.height; BOOL onCap = y >= self.top && y < self.top + h;
    if (!onCap) [self userSet:[self valueAt:floor(y - h / 2)]];
    CGFloat grab = y - self.top;
    for (;;) {
        NSEvent *n = [self.window nextEventMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged];
        if (n.type == NSEventTypeLeftMouseUp) { if (onCap && n.clickCount > 1) [self userReset]; return; }
        CGFloat to = [self convertPoint:n.locationInWindow fromView:nil].y - grab; if (to != self.top) [self userSet:[self valueAt:to]];
    }
}
@end

@interface MXKnobCell : NSSliderCell @end
@implementation MXKnobCell @end
@interface MXPanKnobCell : MXKnobCell @end
@implementation MXPanKnobCell @end
@interface MXAuxKnobCell : MXKnobCell @end
@implementation MXAuxKnobCell @end
@interface MXKnobView : MXLinkedSliderView
- (BOOL)isPan;
@end
@implementation MXKnobView
- (BOOL)isPan { return NO; }
- (instancetype)initWithCoder:(NSCoder *)c { if ((self = [super initWithCoder:c])) [self setFrameSize:NSMakeSize(36, 36)]; return self; }
- (NSNumber *)number:(double)v { return @((int)lround(v)); }
- (void)scrollBy:(double)steps {                                     /* whole numbers; what is left over waits for the next event */
    _rest += steps * (self.isPan ? 2 : 1); int n = (int)_rest, old = self.intValue; if (!n) return;
    _rest -= n; if (self.isPan && old && (old > 0) != (old + n > 0)) { n = -old; _rest = 0; }   /* a pan stops in the middle */
    [self userSet:old + n];
}
- (void)updateToolTip { self.toolTip = [NSString stringWithFormat:@"%d", self.intValue]; }
/* Drawn as shapes, in units of the original's 36-point images and in their colours. The angle runs from 220 (lowest) to -40 (highest).
   The pointer is black and lies under the light; a pan in the middle has no light but a white mark. */
static NSColor *Light(BOOL pan, double a) {                          /* green, then yellow for more */
    static const int one[] = {0x3a3f38, 0x475638, 0x4e6d3a, 0x4d7f3d, 0x4c923f, 0x4a9e41, 0x4ea034, 0x479c37, 0x61a236, 0xa7c228, 0xc6d519, 0xdbdd10, 0xf0e41c}, two[] = {0x3c9635, 0x56a734, 0x7eb82d, 0xabc624, 0xc8d617, 0xdbde0f, 0xf0e41c};   /* every 20 degrees */
    double x = pan ? fabs(a - 90) / 20 : (200 - a) / 20; int last = pan ? 6 : 12; x = MAX(0, MIN(last, x)); int i = MIN(last - 1, (int)x), c = (pan ? two : one)[i], d = (pan ? two : one)[i + 1]; double f = x - i;
    double (^m)(int) = ^(int s) { return ((c >> s & 255) * (1 - f) + (d >> s & 255) * f) / 255; }; return [NSColor colorWithCalibratedRed:m(16) green:m(8) blue:m(0) alpha:pan ? 1 : MAX(0, MIN(1, (220 - a) / 40))];
}
- (void)drawRect:(NSRect)dirty {
    CGFloat r = self.bounds.size.width / 2, u = r / 18; double min = self.minValue, max = self.maxValue, a = (max - self.doubleValue) / (max - min) * 260 - 40; BOOL pan = self.isPan, middle = pan && self.intValue == 0;
    CGContextRef g = NSGraphicsContext.currentContext.CGContext; [NSGraphicsContext saveGraphicsState]; CGContextTranslateCTM(g, r, r); CGContextScaleCTM(g, u, -u);
    CGContextSetAlpha(g, self.isEnabled ? 1 : 0.55); CGContextBeginTransparencyLayer(g, NULL);
    NSBezierPath *(^disc)(CGFloat) = ^(CGFloat q) { return [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(-q, -q, 2 * q, 2 * q)]; }; NSColor *(^w)(int) = ^(int i) { return [NSColor whiteColorWithIntensity:i]; };
    [[[NSGradient alloc] initWithStartingColor:w(0xb8) endingColor:w(0x5e)] drawInBezierPath:disc(17.5) angle:90]; [NSColor.blackColor set]; [disc(15.4) fill];
    [w(0x78) set]; [disc(10.6) fill]; [[[NSGradient alloc] initWithColorsAndLocations:w(0xf9), 0.0, w(0xf6), 0.3, w(0xd2), 0.5, w(0xf6), 0.7, w(0xfb), 1.0, nil] drawInBezierPath:disc(10) angle:90];
    if (middle) { [NSColor.blackColor set]; NSRectFill(NSMakeRect(-1.25, 0.5, 2.5, 10)); [w(0xf0) set]; NSRectFill(NSMakeRect(-1.25, 10.8, 2.5, 3.9)); }
    else {
        double t = a * M_PI / 180, from = a - 7 * (40 + a) / 123, to = 220; NSBezierPath *n = [NSBezierPath bezierPath]; n.lineWidth = 2.5; n.lineCapStyle = NSLineCapStyleRound;
        [n moveToPoint:NSMakePoint(cos(t) * 1.8, sin(t) * 1.8)]; [n lineToPoint:NSMakePoint(cos(t) * 10.8, sin(t) * 10.8)]; [NSColor.blackColor set]; [n stroke];
        if (pan) { if (a > 97) { from = 90; to = a + 7 * (220 - a) / 123; } else if (a > 83) { from = a - 7; to = a + 7; } else to = 90; }
        if (pan || self.doubleValue > min) for (double x = from; x < to; x += 4) {
            NSBezierPath *arc = [NSBezierPath bezierPath]; arc.lineWidth = 2.5; [arc appendBezierPathWithArcWithCenter:NSZeroPoint radius:13.2 startAngle:x endAngle:MIN(to, x + 4.5)]; [Light(pan, x + 2) set]; [arc stroke];
        }
    }
    CGContextEndTransparencyLayer(g); [NSGraphicsContext restoreGraphicsState];
}
- (NSView *)hitTest:(NSPoint)p {
    NSPoint q = [self convertPoint:p fromView:self.superview]; CGFloat r = self.bounds.size.width / 2; return hypot(q.x - r, q.y - r) <= r ? [super hitTest:p] : nil;
}
- (void)mouseDown:(NSEvent *)e {                                      /* right or up is more; Control for small steps */
    if (!self.isEnabled) return;
    if (e.clickCount > 1 || e.modifierFlags & NSEventModifierFlagOption) { [self userReset]; return; }
    NSPoint from = e.locationInWindow; double start = self.doubleValue;
    for (;;) {
        NSEvent *n = [self.window nextEventMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged]; if (n.type == NSEventTypeLeftMouseUp) return;
        double d = n.locationInWindow.x - from.x + n.locationInWindow.y - from.y; [self userSet:start + d / (n.modifierFlags & NSEventModifierFlagControl ? 5 : self.isPan ? 1 : 2)];
    }
}
@end
@interface MXPanKnobView : MXKnobView @end
@implementation MXPanKnobView - (BOOL)isPan { return YES; } @end
@interface MXAuxKnobView : MXKnobView @end
@implementation MXAuxKnobView @end

#pragma mark Meters

/* 22 segments. Each has the same whole number of points at any size, so the meter's height is not exactly the nib's. */
static CGFloat SegmentPitch(void) { return MAX(5, round(5 * MXZoom())); }
static NSImage *MeterImage(NSString *name) {
    static NSMutableDictionary *made; if (!made) made = [NSMutableDictionary dictionary]; if (made[name]) return made[name];
    NSImage *from = [[NSImage imageNamed:name] copy]; CGFloat p = SegmentPitch(), w = MXZ(25); from.size = NSMakeSize(25, 110);
    return made[name] = [NSImage imageWithSize:NSMakeSize(w, 22 * p) flipped:NO drawingHandler:^BOOL(NSRect r) {
        for (int i = 0; i < 22; i++) [from drawInRect:NSMakeRect(0, i * p, w, i == 21 ? p : p - 1) fromRect:NSMakeRect(0, 5 * i, 25, i == 21 ? 5 : 4) operation:NSCompositingOperationCopy fraction:1];
        return YES; }];
}
static int Segment(double dB) { if (dB <= -64) return 0; return MAX(1, MIN(22, (int)(22 - log(fabs(MIN(dB, 0)) + 1) * 22 / 4.1588831))); }

@implementation MXPeakMeterView { double _level, _hold; NSTimeInterval _last, _held; int _lit, _peak; BOOL _drop; }
- (void)awakeFromNib { [super awakeFromNib]; _peakHoldDelay = 3; _level = _hold = -64; }
- (void)clear { _level = _hold = -64; _last = 0; [self show]; }
- (void)clearPeakHold { _drop = YES; }
- (void)show { int a = Segment(_level), b = _peakHoldDelay ? Segment(_hold) : 0; if (a != _lit || b != _peak) { _lit = a; _peak = b; self.needsDisplay = YES; } }
- (void)setLevel:(double)dB at:(NSTimeInterval)now {                 /* falls 1 dB in 75 ms; the held peak 1 dB in 100 ms, after its delay */
    double dt = _last ? now - _last : 0; _last = now;
    _level = MAX(-64, dB >= _level ? dB : MAX(dB, _level - dt / 0.075));
    BOOL over = _drop || (_peakHoldDelay != -1 && now - _held >= _peakHoldDelay);
    if (_peakHoldClipsOnly) { if (dB >= 0) { _hold = 0; _held = now; _drop = NO; } else if (over || _hold < 0) _hold = -64; }
    else if (dB >= _hold) { _hold = dB; _held = now; _drop = NO; }
    else if (over) _hold = MAX(_level, _hold - dt / 0.1);
    [self show];
}
- (void)drawRect:(NSRect)d {
    NSImage *lit = MeterImage(@"peak-meter-lit"), *dim = MeterImage(@"peak-meter-dim"); NSSize s = lit.size; CGFloat p = SegmentPitch(), x = round((self.bounds.size.width - s.width) / 2), y = _lit * p;
    if (_lit < 22) [dim drawInRect:NSMakeRect(x, y, s.width, s.height - y) fromRect:NSMakeRect(0, y, s.width, s.height - y) operation:NSCompositingOperationSourceOver fraction:1];
    if (_lit) [lit drawInRect:NSMakeRect(x, 0, s.width, y) fromRect:NSMakeRect(0, 0, s.width, y) operation:NSCompositingOperationSourceOver fraction:1];
    if (_peak > _lit) { NSRect r = NSMakeRect(0, (_peak - 1) * p, s.width, p); [lit drawInRect:NSOffsetRect(r, x, 0) fromRect:r operation:NSCompositingOperationSourceOver fraction:1]; }
}
- (void)mouseDown:(NSEvent *)e { [NSApp sendAction:@selector(clearPeakHolds:) to:nil from:self]; }
@end

#pragma mark Channel names

@interface MXChannelLabelTextFieldCell : NSTextFieldCell @end
@implementation MXChannelLabelTextFieldCell
- (NSRect)middle:(NSRect)r { CGFloat h = ceil(self.font.ascender - self.font.descender) + 1; return NSMakeRect(r.origin.x + 1, r.origin.y + floor((r.size.height - h) / 2), r.size.width - 2, h); }
- (NSRect)drawingRectForBounds:(NSRect)r { return [super drawingRectForBounds:[self middle:r]]; }
/* Capitals and figures stand in the middle of the card (Bernardo, 2026-12-27). AppKit's own drawing put them near its lower edge. */
- (void)drawInteriorWithFrame:(NSRect)r inView:(NSView *)v {
    if ([v isKindOfClass:NSTextField.class] && ((NSTextField *)v).currentEditor) return;
    CGFloat base = NSMidY(r) + self.font.capHeight / 2 * (v.isFlipped ? 1 : -1); [self.attributedStringValue drawWithRect:NSMakeRect(r.origin.x + 1, round(base * 2) / 2, r.size.width - 2, 0) options:0];
}
- (void)editWithFrame:(NSRect)r inView:(NSView *)v editor:(NSText *)t delegate:(id)d event:(NSEvent *)e { [super editWithFrame:[self middle:r] inView:v editor:t delegate:d event:e]; }
- (void)selectWithFrame:(NSRect)r inView:(NSView *)v editor:(NSText *)t delegate:(id)d start:(NSInteger)s length:(NSInteger)n { [super selectWithFrame:[self middle:r] inView:v editor:t delegate:d start:s length:n]; }
- (NSText *)setUpFieldEditorAttributes:(NSText *)t { t = [super setUpFieldEditorAttributes:t]; t.drawsBackground = YES; t.backgroundColor = NSColor.whiteColor; t.textColor = NSColor.blackColor; return t; }
@end
/* Click to type; Return or a click elsewhere keeps it, Escape or an empty name brings the old one back, Tab goes to the next. */
@interface MXChannelLabelTextField : NSTextField @property (nonatomic, weak) MXChannelLabelTextField *next, *previous; - (void)edit; @end
@implementation MXChannelLabelTextField { BOOL _open; NSString *_old; }
- (BOOL)fixed { return NO; }
- (void)awakeFromNib {
    [super awakeFromNib]; MXChannelLabelTextFieldCell *c = [[MXChannelLabelTextFieldCell alloc] initTextCell:self.stringValue]; self.cell = c;
    c.alignment = NSTextAlignmentCenter; c.bordered = c.bezeled = c.drawsBackground = NO; c.focusRingType = NSFocusRingTypeNone; c.usesSingleLineMode = YES; c.lineBreakMode = NSLineBreakByClipping;
    self.editable = !self.fixed; self.selectable = !self.fixed; self.textColor = NSColor.whiteColor; self.font = [NSFontManager.sharedFontManager convertFont:NSFont.primaryThemeFont toSize:9]; NSRect f = self.frame; f.size.height = 21; self.frame = f;   /* the nib's sizes: MXZoomTree comes after */
}
- (BOOL)acceptsFirstResponder { return _open; }                      /* or the window would open the first name by itself */
- (void)drawRect:(NSRect)d { [NSBezierPath drawElementGroupBackground:self.bounds cornerRadius:MXZ(4)]; [super drawRect:d]; }
/* To type in it now. */
- (void)edit { if (self.fixed || self.currentEditor || !self.isEnabled) return; _old = self.stringValue; _open = YES; [self.window makeFirstResponder:self]; [self selectText:nil]; _open = NO; }
- (void)mouseDown:(NSEvent *)e { if (self.currentEditor) [super mouseDown:e]; else [self edit]; }
- (BOOL)textShouldEndEditing:(NSText *)t { if (!t.string.length) t.string = _old ?: @""; return [super textShouldEndEditing:t]; }
- (void)textDidEndEditing:(NSNotification *)n { [super textDidEndEditing:n]; self.needsDisplay = YES; }
- (BOOL)textView:(NSTextView *)t shouldChangeTextInRange:(NSRange)r replacementString:(NSString *)s {   /* only what fits */
    if (!s.length) return YES;
    NSString *new = [t.string stringByReplacingCharactersInRange:r withString:s]; return [new sizeWithAttributes:@{NSFontAttributeName: self.font}].width <= self.bounds.size.width - 6;
}
- (BOOL)textView:(NSTextView *)t doCommandBySelector:(SEL)s {
    MXChannelLabelTextField *to = s == @selector(insertTab:) ? _next : s == @selector(insertBacktab:) ? _previous : nil;
    if (to) { [self.window makeFirstResponder:nil]; [to edit]; return YES; }
    if (s == @selector(cancelOperation:)) { [self abortEditing]; self.stringValue = _old ?: @""; [self.window makeFirstResponder:nil]; return YES; }
    if (s == @selector(insertNewline:)) { [self.window makeFirstResponder:nil]; return YES; }
    return NO;
}
@end
@interface MXStaticChannelLabelTextField : MXChannelLabelTextField @end
@implementation MXStaticChannelLabelTextField - (BOOL)fixed { return YES; } @end

#pragma mark Desk

/* The boxes and scales behind the strips. */
@interface MXMixerBackgroundView : NSView
@property (nonatomic) int auxRowCount;
@property (nonatomic, copy) NSMenu *(^rowMenu)(int row);              /* from 1, the top one */
@end
@implementation MXMixerBackgroundView { MXThemeElement *_panel; }
- (void)setAuxRowCount:(int)n { _auxRowCount = n; self.needsDisplay = YES; }
+ (CGFloat)meterPanelBottom:(int)rows { return MXZ(RowsBottom + RowHeight * rows + (rows ? 7 : 14)); }
+ (CGFloat)meterBottom:(int)rows { return [self meterPanelBottom:rows] + floor((MXZ(125) - 22 * SegmentPitch()) / 2); }
- (void)mark:(double)dB y:(CGFloat)y lines:(NSRect)box label:(CGFloat)right {      /* right: where the text ends; 0 for none */
    if (box.size.width) { [[NSColor whiteColorWithIntensity:0x65] set]; NSRectFill(NSMakeRect(box.origin.x, y, box.size.width, 1)); [[NSColor whiteColorWithIntensity:0x56] set]; NSRectFill(NSMakeRect(box.origin.x, y - 1, box.size.width, 1)); y -= 1; }
    if (!right) return;
    NSString *s = [NSString stringWithFormat:@"%g dB", dB]; NSDictionary *a = @{NSFontAttributeName: NSFont.tinyThemeFont, NSForegroundColorAttributeName: NSColor.inertTextThemeColor};
    NSSize z = [s sizeWithAttributes:a]; NSPoint p = NSMakePoint(round(right - z.width), y - MXZ(3));
    if (box.size.width && NSMaxX(box) > p.x) { [NSColor.elementGroupBoxBackgroundThemeColor set]; NSRectFill(NSMakeRect(p.x - 1, y, ceil(z.width) + 2, 2)); }
    [s drawAtPoint:p withAttributes:a];
}
/* The lowest mark has no text, as in the manual's picture. */
- (void)faderScale:(NSRect)lines from:(CGFloat)y labels:(CGFloat)right { CGFloat h = MXZ(104); for (int i = 0; i < 8; i++) [self mark:FaderMarks[i] y:y + round(h - h * log(fabs(FaderMarks[i]) + 1) / 4.1588831) lines:lines label:i ? right : 0]; }
- (void)meterScaleFrom:(CGFloat)y labels:(CGFloat)right { CGFloat h = 22 * SegmentPitch() - 1; for (int i = 0; i < 7; i++) [self mark:MeterMarks[i] y:y + round(h - h * log(fabs(MeterMarks[i]) + 1) / 4.1588831) lines:NSZeroRect label:i ? right : 0]; }
- (void)meterPanel:(NSRect)r { if (!_panel) _panel = [[MXThemeElement alloc] initWithBaseName:@"peaks-panel-background"]; [_panel drawVariant:@"base" inRect:r inView:self alpha:1]; }
- (void)drawRect:(NSRect)d {
    NSRect box = NSMakeRect(MXZ(7), MXZ(30), self.bounds.size.width - MXZ(17), MXZ(156)), lines = NSInsetRect(box, MXZ(6), 0);
    if (NSIntersectsRect(d, box)) {
        [NSBezierPath drawElementGroupBackground:box cornerRadius:MXZ(4)]; [self faderScale:lines from:MXZ(59) labels:MXZ(846)];
    }
    for (int i = 0; i < _auxRowCount; i++) { NSRect r = NSMakeRect(MXZ(7), MXZ(RowsBottom + RowHeight * i), MXZ(806), MXZ(41)); if (NSIntersectsRect(d, r)) [NSBezierPath drawElementGroupBackground:r cornerRadius:MXZ(18)]; }
    NSRect m = NSMakeRect(MXZ(7), [self.class meterPanelBottom:_auxRowCount], MXZ(928), MXZ(125));
    if (NSIntersectsRect(d, m)) {
        [self meterPanel:m]; [self meterScaleFrom:[self.class meterBottom:_auxRowCount] - MXZ(4) labels:MXZ(846)];
    }
}
/* An aux row's menu: a click on its name or between its knobs, or the right button anywhere on it. */
- (int)rowAt:(NSPoint)p {
    for (int i = 0; i < _auxRowCount; i++) if (NSPointInRect(p, NSMakeRect(MXZ(7), MXZ(RowsBottom + RowHeight * i), self.bounds.size.width - MXZ(17), MXZ(41)))) return _auxRowCount - i;
    return 0;
}
- (NSView *)hitTest:(NSPoint)p {                                     /* the strips and the names lie on top: only controls keep their clicks */
    NSView *v = [super hitTest:p]; if (!v || ![self rowAt:[self convertPoint:p fromView:self.superview]]) return v;
    return [v isKindOfClass:MXLinkedSliderView.class] || [v isKindOfClass:NSButton.class] ? v : self;
}
- (NSMenu *)menuForEvent:(NSEvent *)e { int row = [self rowAt:[self convertPoint:e.locationInWindow fromView:nil]]; return row && _rowMenu ? _rowMenu(row) : nil; }
- (void)mouseDown:(NSEvent *)e { [self.window makeFirstResponder:nil]; NSMenu *m = [self menuForEvent:e]; if (m) [NSMenu popUpContextMenu:m withEvent:e forView:self]; }
/* Scrolling right beside a fader or on a knob's corner counts as on it: a fader is only 15 points wide. */
- (MXLinkedSliderView *)sliderNear:(NSPoint)p {
    for (NSView *desk in self.subviews) for (NSView *strip in desk.subviews) for (NSView *v in strip.subviews)
        if ([v isKindOfClass:MXLinkedSliderView.class] && !v.isHidden && NSPointInRect(p, NSInsetRect([self convertRect:v.bounds fromView:v], [v isKindOfClass:MXSliderView.class] ? -MXZ(14) : 0, 0))) return (id)v;
    return nil;
}
- (void)scrollWheel:(NSEvent *)e { MXLinkedSliderView *v = [self sliderNear:[self convertPoint:e.locationInWindow fromView:nil]]; if (v) [v scrollWheel:e]; else [super scrollWheel:e]; }
@end

/* The 610's: the inputs, the computer's returns and the output each in boxes of their own, with a heading. Lengths from 1.1.4 (0x29fe7). */
enum { ControlsBottom = 25, ControlsTop = 285, ControlsHeight = 259 };       /* what the meters only view leaves out, and by how much the rest comes down */
@interface MX610MixerBackgroundView : MXMixerBackgroundView
@property (nonatomic) BOOL metersOnly, disabled;
@end
@implementation MX610MixerBackgroundView
+ (CGFloat)meterPanelBottom:(int)metersOnly { return MXZ(metersOnly ? 30 : 289); }
- (void)setMetersOnly:(BOOL)on { _metersOnly = on; self.needsDisplay = YES; }
- (void)setDisabled:(BOOL)on { _disabled = on; self.needsDisplay = YES; }
- (void)heading:(NSString *)key from:(CGFloat)x to:(CGFloat)e y:(CGFloat)y {
    NSDictionary *a = @{NSFontAttributeName: [NSFontManager.sharedFontManager convertFont:NSFont.primaryThemeFont toHaveTrait:NSBoldFontMask], NSForegroundColorAttributeName: _disabled ? NSColor.lightGrayColor : NSColor.controlTextThemeColor};
    NSString *s = MXLocalized(key); [s drawAtPoint:NSMakePoint(round((x + e - [s sizeWithAttributes:a].width) / 2), y) withAttributes:a];
}
- (void)drawRect:(NSRect)d {
    static const int left[] = {7, 277, 760}, width[] = {266, 446, 86}; CGFloat bottom = [self.class meterPanelBottom:_metersOnly], top = bottom + MXZ(130), right = MXZ(754);
    for (int i = 0; i < 3; i++) {
        CGFloat x = MXZ(left[i]), w = MXZ(left[i] + width[i]) - x; NSRect faders = NSMakeRect(x, MXZ(30), w, MXZ(159));
        if (!_metersOnly) {
            [NSBezierPath drawElementGroupBackground:faders cornerRadius:MXZ(4)]; [self faderScale:NSInsetRect(faders, MXZ(6), 0) from:MXZ(62) labels:i == 1 ? right : 0];
            if (i < 2) [NSBezierPath drawElementGroupBackground:NSMakeRect(x, MXZ(241), w, MXZ(41)) cornerRadius:MXZ(18)];
        }
        [self meterPanel:NSMakeRect(x, bottom, w, MXZ(125))];
    }
    [self meterScaleFrom:[self.class meterBottom:_metersOnly] - MXZ(4) labels:right];
    CGFloat x = MXZ(7), mid = MXZ(7 + 266 * 4 / 6.0), e = MXZ(7 + 266), y = top + MXZ(16);
    /* the original has a dark and a light block here; a line like the panel's others instead (Bernardo, 2026-12-27) */
    [NSColor.grooveHighlightThemeColor set]; NSRectFill(NSMakeRect(round(mid), top, 1, MXZ(31))); [NSColor.grooveShadowThemeColor set]; NSRectFill(NSMakeRect(round(mid) + 1, top, 1, MXZ(31)));
    [self heading:@"Analog Inputs" from:x to:mid y:y]; [self heading:@"S/PDIF Inputs" from:mid to:e y:y]; [self heading:@"Software Returns" from:MXZ(277) to:MXZ(277 + 446) y:y];
}
@end

/* One strip of the desk: a pair of channels, the column of names, or the mixer's output. */
@interface MXCartridgeController : NSObject
@property (nonatomic) NSDictionary *channelDictionary;
@property (nonatomic, copy) void (^soloChanged)(void);
- (NSView *)view;
- (void)connect:(NSMutableDictionary *)channel device:(id)generalSettings;
- (void)showRows:(int)n;
- (void)showMetersOnly:(BOOL)on;                                     /* the 610's */
- (void)showVisors:(BOOL)on;                                         /* then showRows: */
- (void)setSoloActive:(BOOL)any;
- (void)markSources;
- (id)part:(NSString *)outlet;
@end
@implementation MXCartridgeController {
    IBOutlet NSView *fCartridgeView; IBOutlet NSObjectController *fChannelSettings, *fChannelConstants, *fDeviceSettings;
    IBOutlet MXPeakMeterView *fPeakMeterView1, *fPeakMeterView2; IBOutlet MXSliderView *fFaderL, *fFaderR; IBOutlet NSTextField *fChannelLabelL, *fChannelLabelR;
    IBOutlet MXMenuButton *fInputSelectorL, *fInputSelectorR; IBOutlet NSButton *fMuteButtonL, *fMuteButtonR, *fSoloButtonL, *fSoloButtonR, *fExpandButton1, *fCollapseButton1; IBOutlet NSView *fDivider;
    IBOutlet MXAuxKnobView *fAux1L, *fAux2L, *fAux3L, *fAux4L, *fAux5L, *fAux6L, *fAux7L, *fAux1R, *fAux2R, *fAux3R, *fAux4R, *fAux5R, *fAux6R, *fAux7R;
    IBOutlet NSButton *fAuxRowMuteButton1, *fAuxRowMuteButton2, *fAuxRowMuteButton3, *fAuxRowMuteButton4, *fAuxRowMuteButton5, *fAuxRowMuteButton6, *fAuxRowMuteButton7;
    IBOutlet NSTextField *fChannelStaticLabelL, *fChannelStaticLabelR, *fChannelPairStaticLabel, *fPanLabel, *fMuteLabel, *fLinkLabel, *fSoloLabel; IBOutlet NSObjectController *fMonitorSettings; IBOutlet MXPanKnobView *fPanKnobL, *fPanKnobR; IBOutlet NSButton *fLinkButton;      /* the 610's */
    IBOutlet NSTextField *fAuxLabel1, *fAuxLabel2, *fAuxLabel3, *fAuxLabel4, *fAuxLabel5, *fAuxLabel6, *fAuxLabel7;
    NSMutableDictionary *_channel; NSMapTable<NSView *, NSArray *> *_places, *_round;
}
- (id)part:(NSString *)outlet { return [self valueForKey:outlet]; }
- (NSView *)view { return fCartridgeView; }
- (BOOL)shouldHideDivider { return [_channelDictionary[@"left"][@"number"] isEqual:@"1"]; }
- (void)setChannelDictionary:(NSDictionary *)d { [self willChangeValueForKey:@"shouldHideDivider"]; _channelDictionary = d; [self didChangeValueForKey:@"shouldHideDivider"]; }
- (void)enlarge {                                                     /* fresh from the nib: note each view's place there, then enlarge */
    _places = [NSMapTable strongToStrongObjectsMapTable]; NSMapTable *frames = [NSMapTable strongToStrongObjectsMapTable];
    for (NSView *v in fCartridgeView.subviews) [frames setObject:[NSValue valueWithRect:v.frame] forKey:v];
    MXZoomTree(fCartridgeView);
    for (NSView *v in fCartridgeView.subviews) if ([v isKindOfClass:NSButton.class]) for (NSString *k in @[@"link", @"mute", @"solo", @"row-add", @"row-remove"]) if ([((NSButton *)v).image.name hasPrefix:k]) [self light:(NSButton *)v kind:k from:[frames objectForKey:v]];
    for (NSView *v in fCartridgeView.subviews) [_places setObject:@[@([[frames objectForKey:v] rectValue].origin.y), @(v.frame.origin.y)] forKey:v];
}
/* The visor stands where the round button was, about its middle; showRows moves either. */
- (void)showVisors:(BOOL)on {
    if (!_round) { _round = [NSMapTable strongToStrongObjectsMapTable]; for (MXMenuButton *b in @[fInputSelectorL, fInputSelectorR]) [_round setObject:@[@(b.frame.origin.x), [NSValue valueWithSize:b.frame.size], [_places objectForKey:b]] forKey:b]; }
    for (MXMenuButton *b in @[fInputSelectorL, fInputSelectorR]) {
        NSArray *was = [_round objectForKey:b], *place = was[2]; NSSize z = [was[1] sizeValue], v = on ? MXVisorSize() : z; CGFloat y = round([place[1] doubleValue] + (z.height - v.height) / 2) - MXZ(1.5);      /* between the tab's edge and the meters */
        b.visor = on; b.frame = NSMakeRect(round([was[0] doubleValue] + (z.width - v.width) / 2), b.frame.origin.y, v.width, v.height); [_places setObject:@[place[0], on ? @(y) : place[1]] forKey:b];
    }
}
- (void)light:(NSButton *)b kind:(NSString *)kind from:(NSValue *)frame {   /* placed by its middle, so left and right stay mirrored */
    NSButtonCell *old = b.cell; MXLightedButtonCell *c = [[MXLightedButtonCell alloc] initTextCell:@""]; c.kind = kind; [c setButtonType:[kind hasPrefix:@"row"] ? NSButtonTypeMomentaryChange : NSButtonTypePushOnPushOff];
    c.bordered = NO; c.target = old.target; c.action = old.action; c.tag = old.tag; b.cell = c; b.focusRingType = NSFocusRingTypeNone;
    NSRect n = frame.rectValue; CGFloat s = MXLightedButtonCell.side, y = NSMidY(n) - ([kind isEqual:@"link"] ? 1.5 : 0);   /* link: exactly between mute and solo */
    b.frame = NSMakeRect(round(NSMidX(n) * MXZoom() - s / 2), round(y * MXZoom() - s / 2), s, s);
}
- (void)connect:(NSMutableDictionary *)channel device:(id)g {
    _channel = channel; fDeviceSettings.content = g; fChannelSettings.content = channel;
    for (NSView *v in fCartridgeView.subviews) {
        if ([v isKindOfClass:MXLinkedSliderView.class] && ![v isKindOfClass:MXPanKnobView.class]) [v bind:@"linkActive" toObject:fChannelSettings withKeyPath:@"selection.link" options:nil];
        if ([v isKindOfClass:MXPeakMeterView.class]) for (NSString *k in @[@"peakHoldDelay", @"peakHoldClipsOnly"]) if (g[k]) [v bind:k toObject:fDeviceSettings withKeyPath:[@"selection." stringByAppendingString:k] options:nil];
    }
    for (NSString *k in @[@"muteL", @"muteR", @"soloL", @"soloR", @"mixerSourceL", @"mixerSourceR"]) if (channel[k]) [channel addObserver:self forKeyPath:k options:0 context:NULL];
}
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    if ([k hasPrefix:@"mixerSource"]) { [self markSources]; return; }
    if ([_channel[@"link"] boolValue]) {                             /* a linked pair is muted and soloed together */
        NSString *other = [[k substringToIndex:4] stringByAppendingString:[k hasSuffix:@"L"] ? @"R" : @"L"];
        if ([_channel[other] boolValue] != [_channel[k] boolValue]) [_channel setValue:_channel[k] forKey:other];
    }
    if ([k hasPrefix:@"solo"] && _soloChanged) _soloChanged();
}
- (void)markSources {                                                /* by the setting: the matrix can leave a channel without a source, and the menus' separators are what tag 0 finds */
    for (NSString *side in @[@"L", @"R"]) { MXMenuButton *b = [self part:[@"fInputSelector" stringByAppendingString:side]]; int s = [_channel[[@"mixerSource" stringByAppendingString:side]] intValue]; b.selectionIsInvalid = !s || ![b.menu itemWithTag:s].isEnabled; b.needsDisplay = YES; }
}
- (void)setSoloActive:(BOOL)any {                                    /* silent because another channel is soloed: half lit */
    for (NSString *side in @[@"L", @"R"]) { NSButton *b = [self part:[@"fMuteButton" stringByAppendingString:side]]; ((MXLightedButtonCell *)b.cell).halfLit = any && ![_channel[[@"solo" stringByAppendingString:side]] boolValue]; b.needsDisplay = YES; }
}
- (void)showRows:(int)n {
    for (NSView *v in _places) {
        double y = [[_places objectForKey:v][0] doubleValue], at = [[_places objectForKey:v][1] doubleValue]; if (y < RowsBottom) continue;
        int row = AuxRows - (int)((y - RowsBottom) / RowHeight); NSRect f = v.frame;
        if (row >= 1) v.hidden = row > n;
        f.origin.y = at - MXZ(y) + MXZ(y - RowHeight * (AuxRows - n));
        if ([v isKindOfClass:MXPeakMeterView.class]) { f.size.height = 22 * SegmentPitch(); f.origin.y = [MXMixerBackgroundView meterBottom:n]; }
        v.frame = f;
    }
}
- (void)showMetersOnly:(BOOL)on {
    for (NSView *v in _places) {
        double y = [[_places objectForKey:v][0] doubleValue], at = [[_places objectForKey:v][1] doubleValue]; NSRect f = v.frame;
        if (y < ControlsBottom) continue;
        if (y < ControlsTop) { v.hidden = on || (v == fDivider && self.shouldHideDivider); continue; }
        f.origin.y = on ? at - MXZ(y) + MXZ(y - ControlsHeight) : at;
        if ([v isKindOfClass:MXPeakMeterView.class]) { f.size.height = 22 * SegmentPitch(); f.origin.y = [MX610MixerBackgroundView meterBottom:on]; }
        v.frame = f;
    }
}
@end
@interface MXChannelStripController : MXCartridgeController @end
@implementation MXChannelStripController @end
@interface MXLabelCartridgeController : MXCartridgeController @end
@implementation MXLabelCartridgeController @end
@interface MXMasterCartridgeController : MXCartridgeController @end
@implementation MXMasterCartridgeController @end

/* The 610's. The names of its channels are in the general settings: a channel has the same one in all five mixers. */
@interface MX610CartridgeController : MXCartridgeController @end
@implementation MX610CartridgeController
- (NSString *)number:(NSString *)side { return self.channelDictionary[side][@"number"]; }
- (NSString *)type { return self.channelDictionary[@"left"][@"type"]; }
- (BOOL)shouldHideDivider { return [super shouldHideDivider] && ![self.type isEqual:@"SPDIFIn"]; }
- (void)name:(NSString *)outlet by:(NSString *)key { [[self part:outlet] bind:NSValueBinding toObject:[self part:@"fDeviceSettings"] withKeyPath:[@"selection.mixerLabel" stringByAppendingString:key] options:nil]; }
- (void)write:(NSString *)text on:(NSString *)outlet { NSTextField *f = [self part:outlet]; [f unbind:NSValueBinding]; f.stringValue = text; }
- (void)connect:(NSMutableDictionary *)channel device:(id)g {
    [super connect:channel device:g]; if (!self.channelDictionary) return;
    [[self part:@"fChannelConstants"] setContent:self.channelDictionary]; [self showNames];
}
- (void)showNames {
    BOOL sides = [self.type isEqual:@"SPDIFIn"]; [self write:sides ? @"L" : [self number:@"left"] on:@"fChannelStaticLabelL"]; [self write:sides ? @"R" : [self number:@"right"] on:@"fChannelStaticLabelR"];
    [self name:@"fChannelLabelL" by:[self.type stringByAppendingString:[self number:@"left"]]]; [self name:@"fChannelLabelR" by:[self.type stringByAppendingString:[self number:@"right"]]];
}
@end
@interface MX610ChannelStripController : MX610CartridgeController @end
@implementation MX610ChannelStripController @end
@interface MX610LabelCartridgeController : MX610CartridgeController @end
@implementation MX610LabelCartridgeController @end
@interface MX610MasterCartridgeController : MX610CartridgeController @end
@implementation MX610MasterCartridgeController
- (void)showNames {
    BOOL analog = [[self number:@"left"] intValue] < 9; [self write:MXLocalized(analog ? @"Analog Output" : @"S/PDIF Output") on:@"fChannelPairStaticLabel"]; NSTextField *f = [self part:@"fChannelPairStaticLabel"]; NSRect r = NSInsetRect(f.frame, -8, 0); r.origin.y -= 3; r.size.height += 3; f.frame = r;      /* today's font is a little wider, and its p was cut */
    [self write:analog ? [self number:@"left"] : @"L" on:@"fChannelStaticLabelL"]; [self write:analog ? [self number:@"right"] : @"R" on:@"fChannelStaticLabelR"];
    [self name:@"fChannelLabelL" by:[NSString stringWithFormat:@"%@%@%@", self.type, [self number:@"left"], [self number:@"right"]]];
}
@end

#pragma mark Tab

@interface MXMixerController : MXTabItemController <MXShowsPeaks> {
    IBOutlet MXMixerBackgroundView *fMixerBackgroundView; IBOutlet NSView *fCartridgesView; IBOutlet MXCartridgeController *fCartridgeInstance;
    NSMutableArray<MXCartridgeController *> *_strips; MXCartridgeController *_names, *_master; NSMutableArray *_keep; BOOL _ready;
}
@end
@implementation MXMixerController
- (void)setDevice:(MXDeviceModel *)d { [super setDevice:d]; _strips = [NSMutableArray array]; _keep = [NSMutableArray array]; }
- (NSArray *)pairs { return [self.device mixer:self.mixerIndex][@"channelPairs"]; }
- (MXCartridgeController *)load:(NSString *)key channel:(NSMutableDictionary *)c description:(NSDictionary *)d at:(CGFloat *)x {
    NSArray *top = nil; fCartridgeInstance = nil; NSNib *nib = [[NSNib alloc] initWithNibNamed:[self.device valueForKey:key] bundle:nil];
    if (![nib instantiateWithOwner:self topLevelObjects:&top] || !fCartridgeInstance) { NSLog(@"the %@ nib did not load", key); return nil; }
    MXCartridgeController *s = fCartridgeInstance; [_keep addObject:top]; CGFloat w = s.view.frame.size.width;
    [s enlarge]; s.channelDictionary = d; [s.view setFrameOrigin:NSMakePoint(MXZ(4 + *x) - MXZ(4), 0)]; [fCartridgesView addSubview:s.view]; [s connect:c device:fDeviceSettings.content]; *x += w; return s;
}
- (void)chainNames {
    MXChannelLabelTextField *last = nil, *first = nil;
    for (MXCartridgeController *s in _strips) for (NSString *side in @[@"L", @"R"]) { MXChannelLabelTextField *f = [s part:[@"fChannelLabel" stringByAppendingString:side]]; f.previous = last; last.next = f; last = f; if (!first) first = f; }
    last.next = first; first.previous = last;
}
- (NSArray<MXCartridgeController *> *)all { return [_strips arrayByAddingObjectsFromArray:_names && _master ? @[_names, _master] : @[]]; }
static BOOL OptionDown(void) { return (NSApp.currentEvent.modifierFlags & NSEventModifierFlagOption) != 0; }
- (void)showSolo {
    BOOL any = NO; for (NSDictionary *p in self.pairs) any |= [p[@"soloL"] boolValue] || [p[@"soloR"] boolValue];
    for (MXCartridgeController *s in _strips) [s setSoloActive:any];
}
- (void)setAll:(NSArray *)keys to:(NSControlStateValue)v { if (OptionDown()) for (id p in self.pairs) for (NSString *k in keys) [p setValue:@(v != 0) forKey:k]; }
- (IBAction)muteButtonClick:(NSButton *)b { [self setAll:@[@"muteL", @"muteR"] to:b.state]; }
- (IBAction)soloButtonClick:(NSButton *)b { [self setAll:@[@"soloL", @"soloR"] to:b.state]; }
- (IBAction)linkButtonClick:(NSButton *)b { [self setAll:@[@"link"] to:b.state]; }
- (void)eachMeter:(void (^)(MXPeakMeterView *m, int channel))f { int n = 0; for (MXCartridgeController *s in _master ? [_strips arrayByAddingObject:_master] : _strips) for (int i = 1; i < 3; i++) f([s part:[NSString stringWithFormat:@"fPeakMeterView%d", i]], n++); }
- (IBAction)clearPeakHolds:(id)from { BOOL all = OptionDown(); [self eachMeter:^(MXPeakMeterView *m, int c) { if (all || m == from) [m clearPeakHold]; }]; }
- (void)setPeaks:(NSArray<NSNumber *> *)dB { NSTimeInterval now = NSProcessInfo.processInfo.systemUptime; [self eachMeter:^(MXPeakMeterView *m, int c) { if (c < (int)dB.count) [m setLevel:dB[c].doubleValue at:now]; }]; }
/* For the offline test: one strip's control by its outlet's name. */
- (id)testPart:(NSString *)outlet strip:(NSUInteger)i { return [i < _strips.count ? _strips[i] : _master part:outlet]; }
@end

/* The 2626's: sources to choose and up to seven aux rows. */
@interface MXMixerControllerProFire2626 : MXMixerController @end
@implementation MXMixerControllerProFire2626
- (NSString *)labelString { return @"Mixer"; }
- (int)rows { return _ready ? MAX(1, MIN(AuxRows, [self setting:@"auxRowCount"])) : AuxRows; }
- (BOOL)highRate { return [self setting:@"sampleRate"] > 96000; }
- (int)visibleRows { return _ready && self.highRate ? 1 : self.rows; }   /* above 96 kHz the unit has one aux send */
- (NSSize)idealSize { NSSize s = super.idealSize; s.height -= RowHeight * (AuxRows - self.visibleRows); return s; }
- (void)setDevice:(MXDeviceModel *)d {
    [super setDevice:d]; CGFloat x = 0; __weak typeof(self) me = self;
    NSArray *pairs = [d.persistent valueForKeyPath:@"selection.channelPairs"], *about = [d valueForKey:@"channels"];
    for (NSUInteger i = 0; i < pairs.count; i++) {
        NSString *n = [NSString stringWithFormat:@"%lu", 2 * i + 1]; MXCartridgeController *s = [self load:@"nibNameForStereoChannelPair" channel:pairs[i] description:i < about.count ? about[i] : @{@"left": @{@"number": n}} at:&x]; if (!s) return;
        s.soloChanged = ^{ [me showSolo]; }; [_strips addObject:s];
        for (NSString *side in @[@"L", @"R"]) { MXMenuButton *m = [s part:[@"fInputSelector" stringByAppendingString:side]]; m.image = MXThemeImage(@"input-popup"); m.invalidImage = MXThemeImage(@"input-popup-background"); }
    }
    _names = [self load:@"nibNameForLabelCartridge" channel:nil description:nil at:&x];
    _master = [self load:@"nibNameForMasterMixCartridge" channel:[d.persistent valueForKeyPath:@"selection.masterMixPair"] description:@{@"left": @{@"number": @"MIXER OUT"}} at:&x];
    [self chainNames]; _ready = YES;
    fMixerBackgroundView.rowMenu = ^(int row) { return [me menuOfRow:row]; };
    [self observeSettings:@[@"auxRowCount"] context:@"rows"];
    [self observeSettings:@[@"sampleRate", @"opticalPortBMode", @"activeSoftwareReturns", @"activeInputsAnalog", @"activeInputsCoaxSPDIF", @"activeInputsOpticalPortA", @"activeInputsOpticalPortB"] context:@"sources"];
    [self resetMenus]; [self showSolo]; [self showStyle]; [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showStyle) name:MXPanelStyleChanged object:nil];
}
- (void)showStyle { for (MXCartridgeController *s in _strips) [s showVisors:MXPrefs.enhanced]; [self showRows]; }
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x { if (![(__bridge id)x isEqual:@"rows"]) [self resetMenus]; [self showRows]; }

- (void)showRows {
    int n = self.visibleRows; for (MXCartridgeController *s in self.all) [s showRows:n];
    CGFloat h = MXZ(756 - RowHeight * (AuxRows - n)); NSSize b = fMixerBackgroundView.frame.size, c = fCartridgesView.frame.size;
    [fMixerBackgroundView setFrameSize:NSMakeSize(b.width, h)]; [fCartridgesView setFrameSize:NSMakeSize(c.width, h)]; fMixerBackgroundView.auxRowCount = n;
    ((NSButton *)[_master part:@"fExpandButton1"]).enabled = !self.highRate && n < AuxRows; ((NSButton *)[_master part:@"fCollapseButton1"]).enabled = n > 1;
    if (self.sizeChanged) self.sizeChanged();
}
- (IBAction)collapseAuxRow:(id)s { int n = self.visibleRows; if (n > 1) [fDeviceSettings setValue:@(OptionDown() ? 1 : n - 1) forKeyPath:@"selection.auxRowCount"]; }
- (IBAction)expandAuxRow:(id)s { int n = self.visibleRows; if (n < AuxRows && !self.highRate) [fDeviceSettings setValue:@(OptionDown() ? AuxRows : n + 1) forKeyPath:@"selection.auxRowCount"]; }

static NSDictionary *CopiedMix;
- (NSMenu *)menuOfRow:(int)row {
    NSMenu *m = [[NSMenu alloc] initWithTitle:@""]; m.autoenablesItems = NO; [m addItemWithTitle:[NSString stringWithFormat:@"Aux %d", row] action:nil keyEquivalent:@""].enabled = NO; [m addItem:NSMenuItem.separatorItem];
    void (^add)(NSString *, SEL) = ^(NSString *title, SEL s) { NSMenuItem *i = [m addItemWithTitle:title action:s keyEquivalent:@""]; i.target = self; i.tag = row; };
    add(@"Copy Mix", @selector(copyMix:)); if (CopiedMix) add(@"Paste Mix", @selector(pasteMix:)); int n = self.visibleRows; BOOL room = !self.highRate && n < AuxRows;
    add(room ? [NSString stringWithFormat:@"Duplicate Mix to Aux %d", n + 1] : @"Duplicate Mix", @selector(duplicateMix:)); m.itemArray.lastObject.enabled = room;
    [m addItem:NSMenuItem.separatorItem]; add(@"Clear Mix", @selector(clearMix:)); return m;
}
- (void)copyMix:(NSMenuItem *)i { CopiedMix = MXCopyMix(self.device.persistent.content, (int)i.tag); }
- (void)pasteMix:(NSMenuItem *)i { if (CopiedMix) MXPasteMix(CopiedMix, self.device.persistent.content, (int)i.tag); }
- (void)clearMix:(NSMenuItem *)i { MXClearMix(self.device.persistent.content, (int)i.tag); }
/* To the first row below: the others stay, their numbers are what the router sends to the outputs. */
- (void)duplicateMix:(NSMenuItem *)i {
    int n = self.visibleRows; if (self.highRate || n >= AuxRows) return;
    MXPasteMix(MXCopyMix(self.device.persistent.content, (int)i.tag), self.device.persistent.content, n + 1); [fDeviceSettings setValue:@(n + 1) forKeyPath:@"selection.auxRowCount"];
}
- (NSMenu *)sourcesMenu {                                            /* tags 1, 2, 3...: the order of the unit's routing pairs */
    NSMenu *m = [[NSMenu alloc] initWithTitle:@""]; m.autoenablesItems = NO; int tag = 1;
    for (NSDictionary *s in [self.device valueForKey:@"inputChannelSources"]) {
        NSString *port = s[@"port"]; BOOL sides = [port hasPrefix:@"S/PDIF"];
        for (int i = 1; i <= [s[@"count"] intValue]; i++, tag++) {
            NSMenuItem *t = [m addItemWithTitle:sides ? [NSString stringWithFormat:@"%@ %@", port, i == 1 ? @"L" : @"R"] : [NSString stringWithFormat:@"%@ %d", port, i] action:nil keyEquivalent:@""];
            t.tag = tag; t.enabled = [self.device isValidMixPointPair:(tag + 1) / 2];
        }
        if ([s[@"separator"] boolValue]) [m addItem:NSMenuItem.separatorItem];
    }
    return m;
}
- (void)resetMenus {
    [self.device validateMixPoints]; NSMenu *menu = [self sourcesMenu];
    for (MXCartridgeController *s in _strips) for (NSString *side in @[@"L", @"R"]) { MXMenuButton *b = [s part:[@"fInputSelector" stringByAppendingString:side]]; b.menu = [menu copy]; }
    for (MXCartridgeController *s in _strips) [s markSources];
}
- (IBAction)muteAuxRow:(NSButton *)b { if (OptionDown()) for (int i = 1; i <= AuxRows; i++) [fDeviceSettings setValue:@(b.state != 0) forKeyPath:[NSString stringWithFormat:@"selection.auxMute%d", i]]; }
@end

/* The 610's: sixteen fixed channels to one pair of outputs. Its tab has a name of the user's. */
@interface MXTabNameField : MXChannelLabelTextField @property (nonatomic, copy) void (^ended)(int step); @end      /* step: 1 or -1 after a Tab */
@implementation MXTabNameField { int _step; BOOL _done, _opening; }
- (void)edit { _opening = YES; [super edit]; _opening = NO; }           /* selecting the text ends the first editing and begins another */
- (void)close { if (_done || _opening) return; _done = YES; dispatch_async(dispatch_get_main_queue(), ^{ [self unbind:NSValueBinding]; [self removeFromSuperview]; if (self.ended) self.ended(self->_step); self.ended = nil; }); }
- (void)textDidEndEditing:(NSNotification *)n { [super textDidEndEditing:n]; [self close]; }
- (BOOL)textView:(NSTextView *)t doCommandBySelector:(SEL)s {
    if (s == @selector(insertTab:) || s == @selector(insertBacktab:)) { _step = s == @selector(insertTab:) ? 1 : -1; [self.window makeFirstResponder:nil]; return YES; }
    BOOL y = [super textView:t doCommandBySelector:s]; if (s == @selector(cancelOperation:)) [self close]; return y;
}
@end

static NSPasteboardType const MixerType = @"com.openaudio.dice.mixer";
NSPasteboardName MXMixerPasteboard; static NSPasteboard *Board(void) { return MXMixerPasteboard ? [NSPasteboard pasteboardWithName:MXMixerPasteboard] : NSPasteboard.generalPasteboard; }
@interface MX610MixerController : MXMixerController @end
@implementation MX610MixerController { MXTabItem *_tab; NSMapTable<NSTextField *, NSColor *> *_inks; }
- (NSMutableDictionary *)own { return [self.device mixer:self.mixerIndex][@"generalSettings"]; }
- (NSString *)labelString { NSString *n = self.own[@"monitorName"]; return n.length ? n : self.tabKey; }
- (NSString *)tabKey { return PFMixerName(self.mixerIndex); }
- (BOOL)metersOnly { return _ready && [self setting:@"metersOnlyView"]; }
- (NSSize)idealSize { NSSize s = super.idealSize; if (self.metersOnly) s.height -= ControlsHeight; return s; }
- (BOOL)works { return PFMixerSlot(self.device.persistent.content[@"generalSettings"], PF610, self.mixerIndex, [self setting:@"sampleRate"]) >= 0; }
- (NSTabViewItem *)makeTab {
    __weak typeof(self) me = self; _tab = [[MXTabItem alloc] initWithIdentifier:self]; _tab.fixedWidth = 85; _tab.label = self.labelString; _tab.rename = ^{ [me rename]; }; [self showWorking]; return _tab;
}
- (void)rename {
    MXTabView *t = (MXTabView *)_tab.tabView; NSRect r = [t labelRectForItem:_tab]; MXTabNameField *f = [[MXTabNameField alloc] initWithFrame:NSMakeRect(0, 0, 85, 21)]; [f awakeFromNib];
    f.font = [NSFontManager.sharedFontManager convertFont:[NSFontManager.sharedFontManager convertFont:NSFont.primaryThemeFont toSize:MXZFont(12)] toHaveTrait:NSBoldFontMask];
    f.frame = NSInsetRect(NSMakeRect(r.origin.x, MXZ(6), r.size.width, MXZ(21)), -3, 0); [f bind:NSValueBinding toObject:self.own withKeyPath:@"monitorName" options:nil];
    __weak typeof(self) me = self; f.ended = ^(int step) { if (step) [me renameNext:step]; }; [t addSubview:f]; [f edit];
}
- (void)renameNext:(int)step {
    NSArray *all = _tab.tabView.tabViewItems; NSInteger n = all.count, i = [all indexOfObject:_tab];
    for (NSInteger k = 1; k <= n; k++) { MXTabItem *t = all[(i + step * k + n * n) % n]; if ([t isKindOfClass:MXTabItem.class] && t.rename) { t.rename(); return; } }
}
- (void)setDevice:(MXDeviceModel *)d {
    [super setDevice:d]; CGFloat x = 0; __weak typeof(self) me = self; _inks = [NSMapTable strongToStrongObjectsMapTable];
    NSDictionary *mixer = [d mixer:self.mixerIndex], *about = [d valueForKey:self.tabKey]; NSArray *pairs = mixer[@"channelPairs"], *channels = about[@"channels"];
    for (NSUInteger i = 0; i < pairs.count && i < channels.count; i++) { MXCartridgeController *s = [self load:@"nibNameForStereoChannelPair" channel:pairs[i] description:channels[i] at:&x]; if (!s) return; s.soloChanged = ^{ [me showSolo]; }; [_strips addObject:s]; }
    _names = [self load:@"nibNameForLabelCartridge" channel:nil description:nil at:&x]; _master = [self load:@"nibNameForMasterMixCartridge" channel:mixer[@"masterMixPair"] description:about[@"monitorOut"] at:&x];
    [self chainNames]; _ready = YES; [self showSolo]; [self showMetersOnly];
    [self observeSettings:@[@"metersOnlyView"] context:@"view"]; [self observeSettings:@[@"sampleRate", @"activeMixerAt192kHz1", @"activeMixerAt192kHz2"] context:@"works"]; [self.own addObserver:self forKeyPath:@"monitorName" options:0 context:(void *)@"name"];
}
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    NSString *what = (__bridge id)x; if ([what isEqual:@"view"]) [self showMetersOnly]; else if ([what isEqual:@"works"]) [self showWorking]; else _tab.label = self.labelString;
}
- (void)showMetersOnly {
    BOOL only = self.metersOnly; for (MXCartridgeController *s in self.all) [s showMetersOnly:only];
    for (NSView *v in @[fMixerBackgroundView, fCartridgesView]) [v setFrameSize:NSMakeSize(v.frame.size.width, MXZ(only ? 450 - ControlsHeight : 450))];
    ((MX610MixerBackgroundView *)fMixerBackgroundView).metersOnly = only; if (self.sizeChanged) self.sizeChanged();
}
/* Above 96 kHz the unit has two mixers. The others stay in sight, gray; their outputs get the computer's channels directly. */
- (void)showWorking {
    BOOL on = self.works; _tab.disabledBecause = on ? nil : [NSString stringWithFormat:MXLocalized(@"MixerDisabledAt192kHzExcuse"), [self setting:@"sampleRate"] / 1000.0];
    ((MX610MixerBackgroundView *)fMixerBackgroundView).disabled = !on; [self enable:on in:fCartridgesView];
}
- (void)enable:(BOOL)on in:(NSView *)v {
    for (NSView *s in v.subviews) {
        if ([s isKindOfClass:NSControl.class]) ((NSControl *)s).enabled = on;
        if ([s isKindOfClass:NSTextField.class] && ![s.className containsString:@"Theme"]) { NSTextField *t = (id)s; if (![_inks objectForKey:t]) [_inks setObject:t.textColor ?: NSColor.whiteColor forKey:t]; t.textColor = on ? [_inks objectForKey:t] : NSColor.lightGrayColor; }
        s.needsDisplay = YES; [self enable:on in:s];
    }
}
- (void)setPeaks:(NSArray<NSNumber *> *)dB {                          /* the readings have room for 18 channels, as the 2626 has */
    if (dB.count == PFShownMeters) { NSMutableArray *a = [dB mutableCopy]; [a removeObjectsInRange:NSMakeRange(16, 2)]; dB = a; } [super setPeaks:dB];
}
/* As the original: with no name being typed, the Edit menu copies and pastes the whole mixer; not its output and not its name. */
- (void)copy:(id)x { NSPasteboard *p = Board(); NSData *d = [NSPropertyListSerialization dataWithPropertyList:self.pairs format:NSPropertyListBinaryFormat_v1_0 options:0 error:NULL]; if (!d) { NSBeep(); return; } [p clearContents]; [p setData:d forType:MixerType]; }
- (NSArray *)copied {
    NSData *d = [Board() dataForType:MixerType]; NSArray *a = d ? [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:NULL] : nil;
    if (![a isKindOfClass:NSArray.class] || a.count != self.pairs.count) return nil; for (id p in a) if (![p isKindOfClass:NSDictionary.class]) return nil; return a;
}
- (void)paste:(id)x {
    NSArray *from = self.works ? self.copied : nil; if (!from) { NSBeep(); return; }
    NSArray *to = self.pairs; for (NSUInteger i = 0; i < to.count; i++) {
        [to[i] setValue:@0 forKey:@"link"];                          /* or one side would pull the other along */
        for (NSString *k in @[@"levelL", @"levelR", @"panL", @"panR", @"muteL", @"muteR", @"soloL", @"soloR", @"link"]) if ([from[i][k] isKindOfClass:NSNumber.class]) [to[i] setValue:from[i][k] forKey:k];
    }
}
- (BOOL)validateMenuItem:(NSMenuItem *)i {
    BOOL copy = i.action == @selector(copy:); if (!copy && i.action != @selector(paste:)) return YES;
    i.title = copy ? @"Copy Mixer Settings" : @"Paste Mixer Settings"; __weak NSMenuItem *item = i;
    __block id end = [NSNotificationCenter.defaultCenter addObserverForName:NSMenuDidEndTrackingNotification object:nil queue:nil usingBlock:^(NSNotification *n) { item.title = copy ? @"Copy" : @"Paste"; [NSNotificationCenter.defaultCenter removeObserver:end]; end = nil; }];
    return copy || (self.works && self.copied);
}
@end

void MXUpdateMeters(id windowController) {
    MXPanelWindowController *w = windowController; MXMixerController *m = (id)w.tabView.selectedTabViewItem.identifier; static NSTimeInterval asked;
    if (![m isKindOfClass:MXMixerController.class] || !w.window.isVisible || !(w.window.occlusionState & NSWindowOcclusionStateVisible)) return;
    uint64_t guid = [[w.deviceModel valueForKey:@"GUID"] unsignedLongLongValue]; NSTimeInterval now = NSProcessInfo.processInfo.systemUptime;
    if (now - asked > 1) { asked = now; PFTell(PFMetersWanted, [NSString stringWithFormat:@"%llX", guid]); }
    uint16_t peak[PFMeters] = {0}; int dB[PFShownMeters]; NSMutableArray *all = [NSMutableArray array]; PFReadPeaks(guid, peak);      /* no news: they fall */
    PFMeterLevels(peak, w.deviceModel.persistent.content, w.deviceModel.model, m.mixerIndex, dB); for (int i = 0; i < PFShownMeters; i++) [all addObject:@(dB[i])];
    [m setPeaks:all];
}

#pragma mark Test

int MXTestMixer(id windowController) {
    MXPanelWindowController *w = windowController; MXDeviceModel *d = w.deviceModel; MXMixerControllerProFire2626 *m = (id)w.tabView.tabViewItems.firstObject.identifier; __block int bad = 0, n = 0;
    if (![m isKindOfClass:MXMixerControllerProFire2626.class]) { printf("no Mixer tab\n"); return 1; }
    [w.tabView selectTabViewItemAtIndex:0];
    void (^is)(const char *, double, double) = ^(const char *what, double got, double want) { n++; if (fabs(got - want) > 0.001) { bad++; printf("WRONG %s: %g, expected %g\n", what, got, want); } };
    NSMutableArray *pairs = [d.persistent valueForKeyPath:@"selection.channelPairs"]; NSMutableDictionary *p = pairs[1], *q = pairs[2]; double (^v)(id, NSString *) = ^(id c, NSString *k) { return [c[k] doubleValue]; };
    for (id c in pairs) for (NSString *k in @[@"link", @"soloL", @"soloR", @"muteL", @"muteR"]) [c setValue:@NO forKey:k];
    [d.persistent setValue:@44100 forKeyPath:@"selection.generalSettings.sampleRate"]; [d.persistent setValue:@7 forKeyPath:@"selection.generalSettings.auxRowCount"];
    MXSliderView *l = [m testPart:@"fFaderL" strip:1], *r = [m testPart:@"fFaderR" strip:1]; MXKnobView *a = [m testPart:@"fAux3L" strip:1], *b = [m testPart:@"fAux3R" strip:1];
    [p setValue:@-10 forKey:@"levelL"]; [p setValue:@-4 forKey:@"levelR"]; is("fader follows the settings", l.doubleValue, -10); [l userSet:-20]; is("fader stores", v(p, @"levelL"), -20); is("unlinked, the other stays", v(p, @"levelR"), -4);
    for (double y = 0; y <= l.range; y++) { [l userSet:[l valueAt:y]]; if (fabs(l.top - y) > 1) { is("fader place and value agree", l.top, y); break; } } n++;
    [l userSet:-20]; [p setValue:@YES forKey:@"link"]; [l userSet:-30]; is("linked, the difference is kept", v(p, @"levelR"), -14); [l userSet:0]; is("the other stops at the top", v(p, @"levelR"), 0); [l userSet:-40]; is("and comes back to its distance", v(p, @"levelR"), -24);
    [r userSet:-34]; is("the right one leads as well", v(p, @"levelL"), -50); [l userReset]; is("reset, both", v(p, @"levelL") + v(p, @"levelR"), 0); [r userSet:-6]; is("reset removes the difference", v(p, @"levelL"), -6);
    [a userSet:-12.4]; is("aux knob: whole dB", v(p, @"aux3L"), -12); is("aux knobs are linked", v(p, @"aux3R") - v(p, @"aux3L"), b.doubleValue - a.doubleValue); [a userSet:-500]; is("aux knob: lowest", v(p, @"aux3L"), -84);
    MXKnobView *pan = nil; for (NSView *s in l.superview.subviews) if ([s isKindOfClass:MXPanKnobView.class] && (!pan || s.frame.origin.x < pan.frame.origin.x)) pan = (id)s;
    double before = v(p, @"panR"); [pan userSet:33]; is("pan stores", v(p, @"panL"), 33); is("pan is never linked", v(p, @"panR"), before);
    NSButton *mute = [m testPart:@"fMuteButtonL" strip:1], *solo = [m testPart:@"fSoloButtonL" strip:2], *otherMute = [m testPart:@"fMuteButtonL" strip:0], *ownMute = [m testPart:@"fMuteButtonL" strip:2];
    [mute performClick:nil]; is("mute stores", v(p, @"muteL"), 1); is("linked pair, both muted", v(p, @"muteR"), 1); is("mute is lit", [((MXLightedButtonCell *)mute.cell).look isEqual:@"mute-lit"], 1);
    [solo performClick:nil]; is("solo stores", v(q, @"soloL"), 1); is("unlinked, one side only", v(q, @"soloR"), 0); is("others half lit", [((MXLightedButtonCell *)otherMute.cell).look isEqual:@"mute-half-lit"], 1);
    is("a muted one stays lit", [((MXLightedButtonCell *)mute.cell).look isEqual:@"mute-lit"], 1); is("the soloed one is dim", [((MXLightedButtonCell *)ownMute.cell).look isEqual:@"mute-dim"], 1); [solo performClick:nil]; is("solo off, dim again", [((MXLightedButtonCell *)otherMute.cell).look isEqual:@"mute-dim"], 1);
    CGFloat full = w.window.frame.size.height; NSView *knob5 = [m testPart:@"fAux5L" strip:1]; is("seven rows", m.visibleRows, 7); [m collapseAuxRow:nil]; is("a row less, saved", [m setting:@"auxRowCount"], 6);
    is("the window is lower", full - w.window.frame.size.height, MXZ(762) - MXZ(762 - RowHeight)); for (int i = 0; i < 9; i++) [m collapseAuxRow:nil]; is("one row stays", m.visibleRows, 1); is("row 5 is hidden", knob5.isHidden, 1);
    for (int i = 0; i < 9; i++) [m expandAuxRow:nil]; is("seven again", m.visibleRows, 7); is("the window as before", w.window.frame.size.height, full); is("row 5 is back", knob5.isHidden, 0);
    NSMutableDictionary *gs = [d.persistent.content valueForKey:@"generalSettings"]; NSMenu *(^rowMenu)(int) = ^(int row) { return [m menuOfRow:row]; }; void (^choose)(int, NSString *) = ^(int row, NSString *title) { NSMenu *x = rowMenu(row); NSInteger at = [x indexOfItemWithTitle:title]; if (at >= 0) [x performActionForItemAtIndex:at]; else is(title.UTF8String, 0, 1); };
    is("nothing to paste yet", [rowMenu(1) indexOfItemWithTitle:@"Paste Mix"], -1); is("no eighth row", [rowMenu(1) itemWithTitle:@"Duplicate Mix"].enabled, 0);
    [gs setValue:@2 forKey:@"auxRowCount"]; [gs setValue:@1 forKey:@"auxMute1"]; [gs setValue:@0 forKey:@"auxMute2"]; for (NSUInteger i = 0; i < pairs.count; i++) { [pairs[i] setValue:@(-3 - (int)i) forKey:@"aux1L"]; [pairs[i] setValue:@(-20 - (int)i) forKey:@"aux1R"]; [pairs[i] setValue:@-40 forKey:@"aux2L"]; }
    choose(1, @"Copy Mix"); choose(1, @"Duplicate Mix to Aux 3"); is("a row more", [gs[@"auxRowCount"] intValue], 3); BOOL same = [gs[@"auxMute3"] boolValue]; for (NSDictionary *c in pairs) same &= [c[@"aux3L"] isEqual:c[@"aux1L"]] && [c[@"aux3R"] isEqual:c[@"aux1R"]] && [c[@"aux2L"] intValue] == -40; is("the same mix, the other row untouched", same, 1);
    [pairs[0] setValue:@-60 forKey:@"aux1L"]; choose(2, @"Paste Mix"); is("pasted as it was copied", v(pairs[0], @"aux2L"), -3); is("with its mute", [gs[@"auxMute2"] intValue], 1); choose(2, @"Clear Mix"); BOOL low = [gs[@"auxMute2"] boolValue]; for (NSDictionary *c in pairs) low &= [c[@"aux2L"] intValue] == -84 && [c[@"aux2R"] intValue] == -84 && [c[@"aux3L"] intValue] > -84; is("cleared, that row only", low, 1); for (int i = 1; i <= 3; i++) [gs setValue:@0 forKey:[NSString stringWithFormat:@"auxMute%d", i]]; [gs setValue:@7 forKey:@"auxRowCount"];
    MXMixerBackgroundView *desk = [m valueForKey:@"fMixerBackgroundView"]; NSTextField *name = [[m valueForKey:@"_names"] part:@"fAuxLabel2"]; NSPoint (^middle)(NSView *) = ^(NSView *x) { return [desk convertPoint:NSMakePoint(NSMidX(x.bounds), NSMidY(x.bounds)) fromView:x]; }; NSView *(^hit)(NSView *) = ^(NSView *x) { return [desk hitTest:[desk convertPoint:middle(x) toView:desk.superview]]; };
    is("a name's row", [desk rowAt:middle(name)], 2); is("a click on it is the desk's", hit(name) == desk, 1); is("row 5's knob", [desk rowAt:middle(knob5)], 5); is("keeps its clicks", hit(knob5) == knob5, 1); is("a fader is in no row", [desk rowAt:middle(l)], 0);
    [p setValue:@21 forKey:@"mixerSourceL"]; MXMenuButton *menu = [m testPart:@"fInputSelectorL" strip:1]; is("ADAT B 5 at 44.1 kHz", menu.selectionIsInvalid, 0); is("the menu follows the settings", menu.selectedItem.tag, 21);
    [d.persistent setValue:@96000 forKeyPath:@"selection.generalSettings.sampleRate"]; is("not at 96", menu.selectionIsInvalid, 1); is("rows at 96", m.visibleRows, 7);
    [d.persistent setValue:@192000 forKeyPath:@"selection.generalSettings.sampleRate"]; is("one row at 192", m.visibleRows, 1); is("saved count kept", [m setting:@"auxRowCount"], 7); is("no more rows at 192", ((NSButton *)[m testPart:@"fExpandButton1" strip:99]).isEnabled, 0);
    [d.persistent setValue:@48000 forKeyPath:@"selection.generalSettings.sampleRate"]; is("valid again", menu.selectionIsInvalid, 0); is("rows back", m.visibleRows, 7); is("menu entries", menu.numberOfItems - 3, 54);
    void (^scroll)(NSView *, int, int, CGScrollEventUnit, int) = ^(NSView *on, int up, int right, CGScrollEventUnit unit, int momentum) {
        CGEventRef c = CGEventCreateScrollWheelEvent(NULL, unit, 2, up, -right); if (momentum) CGEventSetIntegerValueField(c, kCGScrollWheelEventMomentumPhase, momentum); CGEventSetFlags(c, 0);
        NSEvent *e = [NSEvent eventWithCGEvent:c]; if (e.isDirectionInvertedFromDevice) { CFRelease(c); c = CGEventCreateScrollWheelEvent(NULL, unit, 2, -up, right); e = [NSEvent eventWithCGEvent:c]; } [on scrollWheel:e]; CFRelease(c); };
    [p setValue:@NO forKey:@"link"]; [p setValue:@-10 forKey:@"levelL"]; [p setValue:@-20 forKey:@"levelR"]; [p setValue:@-50 forKey:@"aux3L"]; [p setValue:@-5 forKey:@"panL"];
    double at = l.place; scroll(l, 40, 0, kCGScrollEventUnitPixel, 0); is("trackpad up, 40 points: a tenth of the travel", (at - l.place) / l.range, 0.1); scroll(l, -40, 0, kCGScrollEventUnitPixel, 0); is("and back", l.doubleValue, -10); is("the other fader stays", v(p, @"levelR"), -20);
    scroll(l, 40, 0, kCGScrollEventUnitPixel, 2); is("momentum is ignored", l.doubleValue, -10); scroll(l, 9999, 0, kCGScrollEventUnitPixel, 0); is("stops at the top", v(p, @"levelL"), 0); scroll(l, -9999, 0, kCGScrollEventUnitPixel, 0); is("and at the bottom", v(p, @"levelL"), -84);
    scroll(a, 40, 0, kCGScrollEventUnitPixel, 0); is("aux knob, up", v(p, @"aux3L"), -40); scroll(a, 0, 40, kCGScrollEventUnitPixel, 0); is("aux knob, right", v(p, @"aux3L"), -30); for (int i = 0; i < 8; i++) scroll(a, 1, 0, kCGScrollEventUnitPixel, 0); is("slow scrolling adds up", v(p, @"aux3L"), -28);
    scroll(a, -1, 0, kCGScrollEventUnitLine, 0); is("one notch down", v(p, @"aux3L"), -29); scroll(pan, 40, 0, kCGScrollEventUnitPixel, 0); is("pan stops in the middle", v(p, @"panL"), 0); scroll(pan, 40, 0, kCGScrollEventUnitPixel, 0); is("and goes on", v(p, @"panL"), 20);
    [p setValue:@-10 forKey:@"levelL"]; [p setValue:@YES forKey:@"link"]; scroll(l, -40, 0, kCGScrollEventUnitPixel, 0); is("linked faders scroll together", v(p, @"levelL") - v(p, @"levelR"), 10);
    MXMixerBackgroundView *back = (id)l.superview.superview.superview; NSRect beside = [back convertRect:l.bounds fromView:l]; is("beside a fader counts as on it", [back sliderNear:NSMakePoint(NSMaxX(beside) + 6, NSMidY(beside))] == l, 1); is("far from any, nothing", [back sliderNear:NSMakePoint(NSMidX(beside), NSMaxY(beside) + MXZ(25))] == nil, 1);
    [d.persistent setValue:@2 forKeyPath:@"selection.generalSettings.auxRowCount"]; NSRect screen = NSScreen.mainScreen.visibleFrame; [w.window setFrameTopLeftPoint:NSMakePoint(NSMidX(screen) - w.window.frame.size.width / 2 + 7, NSMaxY(screen) - 9)];
    NSRect start = w.window.frame; double off = 0; for (int i = 0; i < 40; i++) { [w.tabView selectTabViewItemAtIndex:(i + 1) % 4]; NSRect f = w.window.frame; off = MAX(off, MAX(fabs(NSMidX(f) - NSMidX(start)) - 0.5, fabs(NSMaxY(f) - NSMaxY(start)))); }
    is("top centre stays, ten rounds of the tabs", MAX(off, 0), 0); is("and the window is back in its place", NSEqualRects(start, w.window.frame), 1);
    is("meter ends", Segment(-64) * 100 + Segment(0), 22); is("meter just above silence", Segment(-63.9), 1);
    printf("mixer: %d checks, %d wrong\n", n, bad); return bad != 0;
}

int MXTestVisors(id controller, NSString *dir) {
    __block int n = 0, bad = 0; void (^is)(const char *, BOOL) = ^(const char *what, BOOL ok) { n++; if (!ok) { bad++; printf("WRONG %s\n", what); } }; void (^settle)(void) = ^{ [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]]; };
    MXPanelWindowController *w = controller; MXDeviceModel *d = w.deviceModel; MXPrefs.enhanced = NO; [w.tabView selectTabViewItemAtIndex:0]; settle(); MXMixerControllerProFire2626 *m = (id)w.tabView.selectedTabViewItem.identifier; NSView *all = w.window.contentView;
    NSBitmapImageRep *(^picture)(NSString *) = ^(NSString *name) { NSSize z = all.bounds.size; NSBitmapImageRep *b = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:2 * z.width pixelsHigh:2 * z.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0]; b.size = z; [all cacheDisplayInRect:all.bounds toBitmapImageRep:b]; if (dir) [[b representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[dir stringByAppendingFormat:@"/%@.png", name] atomically:YES]; return b; };
    NSMutableSet *texts = [NSMutableSet set]; BOOL fits = YES; for (int s = 1; s <= 54; s++) { NSArray<NSString *> *l = MXVisorLines(s); [texts addObject:[l componentsJoinedByString:@" "]]; fits &= l[0].length <= 5 && l[1].length <= 5; } is("54 sources, 54 texts", texts.count == 54 && fits); is("the names", [MXVisorLines(24) isEqual:@[@"ADAT", @"B8"]] && [MXVisorLines(28) isEqual:@[@"SPDIF", @"OP R"]] && [MXVisorLines(45) isEqual:@[@"DAW", @"17"]] && [MXVisorLines(0)[0] isEqual:@"---"]);
    NSData *before = picture(@"mixer-original").TIFFRepresentation; MXMenuButton *(^at)(int) = ^(int c) { return (MXMenuButton *)[m testPart:c & 1 ? @"fInputSelectorL" : @"fInputSelectorR" strip:(c - 1) / 2]; };
    NSRect ball = at(1).frame, meter = [(NSView *)[m testPart:@"fPeakMeterView1" strip:0] frame]; MXPrefs.enhanced = YES; settle(); BOOL apart = YES, inside = YES; NSRect last = NSZeroRect;
    for (int c = 1; c <= 18; c++) { NSRect f = at(c).frame, r = [at(c) convertRect:at(c).bounds toView:nil]; inside &= NSContainsRect(at(c).superview.bounds, f) && f.origin.y > NSMaxY(meter); apart &= c == 1 || NSMinX(r) >= NSMaxX(last); last = r; inside &= NSEqualRects(NSIntersectionRect([at(c) visibleRect], at(c).bounds), at(c).bounds); } is("each within its strip, above the meter", inside); is("none on another", apart); is("about the same middle", fabs(NSMidX(at(1).frame) - NSMidX(ball)) <= 1 && fabs(NSMidY(at(1).frame) - NSMidY(ball)) <= MXZ(2));
    [d setSource:0 in:MXRouteMixer channel:2]; [d setSource:21 in:MXRouteMixer channel:3]; [d setSource:25 in:MXRouteMixer channel:4]; [d setSource:45 in:MXRouteMixer channel:5]; settle(); NSData *a = picture(@"mixer-visors").TIFFRepresentation; [d setSource:46 in:MXRouteMixer channel:5]; settle(); is("a change is drawn", ![a isEqual:picture(@"mixer-changed").TIFFRepresentation]);
    is("the menu still chooses", ([at(3) selectItemWithTag:7], [at(3) storeSelection], [d sourceIn:MXRouteMixer channel:3] == 7)); [d setSource:21 in:MXRouteMixer channel:3]; NSMutableDictionary *g = [d.persistent.content valueForKey:@"generalSettings"]; [g setValue:@96000 forKey:@"sampleRate"]; settle(); is("ADAT B 5 is off at 96 kHz", ![at(3).menu itemWithTag:21].enabled); picture(@"mixer-96");
    [g setValue:@44100 forKey:@"sampleRate"]; id rows = g[@"auxRowCount"]; [g setValue:@5 forKey:@"auxRowCount"]; settle(); is("they follow the aux rows", at(1).frame.origin.y > NSMaxY([(NSView *)[m testPart:@"fPeakMeterView1" strip:0] frame])); [g setValue:rows forKey:@"auxRowCount"];
    for (int c = 1; c <= 18; c++) [d setSource:c <= 16 ? c : c + 12 in:MXRouteMixer channel:c]; MXPrefs.enhanced = NO; settle(); is("the original comes back, dot by dot", [before isEqual:picture(@"mixer-original-again").TIFFRepresentation]); printf("visors: %d checks, %d wrong\n", n, bad); return bad != 0;
}
