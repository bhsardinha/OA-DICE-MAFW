#import "Matrix.h"
#import "../agent/ProFireModel.h"

BOOL (^MXAgreeToLoopback)(void) = ^BOOL {
    NSString *const never = @"doNotShowLoopbackWarningAgain"; if ([NSUserDefaults.standardUserDefaults boolForKey:never]) return YES;
    NSAlert *a = [NSAlert new]; a.alertStyle = NSAlertStyleWarning; a.messageText = @"The DAW will hear itself.";
    a.informativeText = @"This input will carry what the DAW plays. A track that records or monitors it must not play to the same DAW output, or the sound feeds back and gets loud quickly.";
    [a addButtonWithTitle:@"Cancel"]; [a addButtonWithTitle:@"Connect"]; a.showsSuppressionButton = YES; if ([a runModal] != NSAlertSecondButtonReturn) return NO;
    if (a.suppressionButton.state == NSControlStateValueOn) [NSUserDefaults.standardUserDefaults setBool:YES forKey:never];
    return YES;
};

/* v: as it looks on the screen. The theme's own numbers come out darker: its 0x4d looks like 0x3d. */
static NSColor *Gray(int v) { return [NSColor colorWithDeviceWhite:pow(v / 255.0, 0.835) alpha:1]; }
static void Fill(int v, CGFloat x, CGFloat y, CGFloat w, CGFloat h) { [Gray(v) set]; NSRectFill(NSMakeRect(x, y, w, h)); }
static void Veil(NSRect r, CGFloat a) { [[NSColor colorWithDeviceWhite:1 alpha:a] set]; NSRectFillUsingOperation(r, NSCompositingOperationSourceOver); }
/* at: 0 left, 1 middle, 2 right */
static void Say(NSString *s, NSRect r, int ink, int at, BOOL capitals) {
    NSMutableAttributedString *t = [[s themeControlTitleAttributedString] mutableCopy]; if (!capitals && s.length == t.length) [t replaceCharactersInRange:NSMakeRange(0, t.length) withString:s];
    [t addAttributes:@{NSFontAttributeName: NSFont.smallControlThemeFont, NSForegroundColorAttributeName: Gray(ink)} range:NSMakeRange(0, t.length)];
    while (at == 1 && t.length > 1 && t.size.width > r.size.width) [t deleteCharactersInRange:NSMakeRange(t.length - 1, 1)];      /* a long name of a mixer channel */
    NSSize z = t.size; CGFloat x = at == 0 ? NSMinX(r) : at == 1 ? NSMidX(r) - z.width / 2 : NSMaxX(r) - z.width; [t drawAtPoint:NSMakePoint(round(x), round(NSMidY(r) - z.height / 2))];
}

#pragma mark The switches above the table

@implementation MXSegments { NSArray<NSString *> *_titles; NSArray<NSNumber *> *_widths; }
- (instancetype)initWithTitles:(NSArray<NSString *> *)t widths:(NSArray<NSNumber *> *)w origin:(NSPoint)p {
    CGFloat all = 0; for (NSNumber *n in w) all += MXZ(n.doubleValue);
    if ((self = [super initWithFrame:NSMakeRect(MXZ(p.x), MXZ(p.y), all, MXZ(23))])) { _titles = t; _widths = w; } return self;
}
- (void)setSelected:(NSInteger)i { _selected = i; self.needsDisplay = YES; }
- (NSRect)part:(NSInteger)i { CGFloat x = 0; for (NSInteger k = 0; k < i; k++) x += MXZ(_widths[k].doubleValue); return NSMakeRect(x, 0, MXZ(_widths[i].doubleValue), self.bounds.size.height); }
- (void)drawRect:(NSRect)dirty {
    /* the pop-up's own left end, its middle, and the same end mirrored: the right one carries the arrow */
    NSImage *end = MXThemeImage(@"popup-control-left-cap"), *mid = MXThemeImage(@"popup-control-interior"); NSRect b = self.bounds; NSSize z = end.size; CGFloat h = z.height;
    [mid drawInRect:NSMakeRect(z.width, 0, b.size.width - 2 * z.width, h) fromRect:NSMakeRect(mid.size.width / 2, 0, 1, mid.size.height) operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil]; MXComposite(end, NSZeroPoint, 1);
    [NSGraphicsContext saveGraphicsState]; NSAffineTransform *m = [NSAffineTransform transform]; [m translateXBy:b.size.width yBy:0]; [m scaleXBy:-1 yBy:1]; [m concat]; MXComposite(end, NSZeroPoint, 1); [NSGraphicsContext restoreGraphicsState];
    for (NSInteger i = 0; i < (NSInteger)_titles.count; i++) {
        NSRect r = [self part:i]; if (i) Fill(0x55, r.origin.x, MXZ(5), 1, h - 2 * MXZ(5));
        NSMutableAttributedString *t = [[_titles[i] themeControlTitleAttributedString] mutableCopy]; [t addAttribute:NSForegroundColorAttributeName value:Gray(i == _selected ? 0xff : 0x8c) range:NSMakeRange(0, t.length)]; MXDrawCentered(t, r);
    }
}
- (void)mouseDown:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil];
    for (NSInteger i = 0; i < (NSInteger)_titles.count; i++) if (NSPointInRect(p, [self part:i]) && i != _selected) { [self pick:i]; return; }
}
- (void)pick:(NSInteger)i { self.selected = i; if (_picked) _picked(i); }
@end

/* AppKit's own pull-down under the panel's look. A menu popped up by hand from mouseDown: opened again and again after a click elsewhere. */
@interface MXDropButtonCell : NSPopUpButtonCell @end
@implementation MXDropButtonCell
- (void)drawWithFrame:(NSRect)r inView:(NSView *)v {
    static MXThemeElement *box; if (!box) box = [[MXThemeElement alloc] initWithBaseName:@"popup-control"]; [box drawVariant:@"base" inRect:r inView:v alpha:1];
    CGFloat t = MAX(1, round(1.5 * MXZoom())), gap = MAX(2, round(2.5 * MXZoom())), w = MXZ(11), h = 3 * t + 2 * gap; for (int i = 0; i < 3; i++) Fill(self.isHighlighted ? 0xb4 : 0xff, MXZ(13), round((r.size.height - h) / 2) + i * (t + gap), w, t);
}
@end
@implementation MXDropButton
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f pullsDown:YES])) { self.cell = [[MXDropButtonCell alloc] initTextCell:@"" pullsDown:YES]; self.bordered = NO; self.autoenablesItems = NO; self.focusRingType = NSFocusRingTypeNone; ((NSPopUpButtonCell *)self.cell).altersStateOfSelectedItem = NO; self.accessibilityLabel = @"Matrix menu"; } return self;
}
@end

#pragma mark The table

typedef struct { int channel, group; CGFloat x; BOOL works; } Column;
typedef struct { int source, group; } Row;                            /* source 0: the group's own line */
static char Watched;
static struct { __unsafe_unretained NSString *name; int first, last; } const Groups[] = {{@"Analog In", 1, 8}, {@"ADAT A In", 9, 16}, {@"ADAT B In", 17, 24}, {@"S/PDIF Coax In", 25, 26}, {@"S/PDIF Optical In", 27, 28}, {@"DAW Playback", 29, 54}, {@"Aux Sends", 55, 68}, {@"Mixer Out", 69, 70}};
enum { GroupCount = 8, MostColumns = 32, MostRows = 80 };

@implementation MXRouteMatrix {
    Column _columns[MostColumns]; Row _rows[MostRows]; int _columnCount, _rowCount, _hotColumn, _hotRow; BOOL _open[GroupCount]; CGFloat _cell, _right, _scroll; NSMutableArray<NSString *> *_heads; NSMutableArray *_observed; NSTrackingArea *_area; NSPoint _pointer; BOOL _inside;
}
#define Names MXZ(150)
#define Head MXZ(42)
#define Line MXZ(17)
#define GroupGap 3
- (instancetype)initWithFrame:(NSRect)f {
    if ((self = [super initWithFrame:f])) { _hotColumn = _hotRow = -1; _open[0] = _open[5] = _open[7] = YES; _observed = [NSMutableArray array]; } return self;
}
- (BOOL)isFlipped { return YES; }
- (void)dealloc { for (NSArray *o in _observed) [o[0] removeObserver:self forKeyPath:o[1] context:&Watched]; }
- (NSMutableDictionary *)general { return [_device.persistent.content valueForKey:@"generalSettings"]; }
- (int)rate { return [self.general[@"sampleRate"] intValue]; }
- (void)watch:(id)o keys:(NSArray *)keys { for (NSString *k in keys) { [o addObserver:self forKeyPath:k options:0 context:&Watched]; [_observed addObject:@[o, k]]; } }
- (void)setDevice:(MXDeviceModel *)d {
    _device = d; [self watch:self.general keys:[PFMonoDefaults().allKeys arrayByAddingObjectsFromArray:@[@"sampleRate", @"opticalPortBMode", @"activeSoftwareReturns", @"activeInputsAnalog", @"activeInputsCoaxSPDIF", @"activeInputsOpticalPortA", @"activeInputsOpticalPortB", @"inputChannelOrdering"]]];
    NSMutableArray *pairs = [NSMutableArray array]; for (int i = 1; i <= 14; i++) [pairs addObject:[NSString stringWithFormat:@"outputRoutingPair%d", i]]; [self watch:self.general keys:pairs];
    for (id p in [d.persistent.content valueForKey:@"channelPairs"]) [self watch:p keys:@[@"mixerSourceL", @"mixerSourceR", @"labelL", @"labelR"]];
    [self rebuild];
}
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x {      /* a preset changes many at once */
    [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(rebuild) object:nil]; [self performSelector:@selector(rebuild) withObject:nil afterDelay:0 inModes:@[NSRunLoopCommonModes]];
}
- (void)setView:(MXRouteView)v { _view = v; _scroll = 0; [self rebuild]; }
- (void)setFrame:(NSRect)f { [super setFrame:f]; [self rebuild]; }
- (void)setGroup:(NSString *)name open:(BOOL)on { for (int g = 0; g < GroupCount; g++) if ([Groups[g].name isEqual:name]) _open[g] = on; [self rebuild]; }

- (void)rebuild {
    if (!_device) return; NSDictionary *g = self.general; BOOL optical = [g[@"opticalPortBMode"] intValue] != 0; int rate = self.rate, adat = rate <= 48000 ? 8 : rate <= 96000 ? 4 : 2, n = 0, group = 0; _heads = [NSMutableArray array];
    if (_view == MXRouteOutputs) {
        for (int c = 1; c <= 8; c++) _columns[n++] = (Column){c, 0, 0, YES}; [_heads addObject:@"Analog Out"];
        for (int c = 9; c <= 16; c++) _columns[n++] = (Column){c, 1, 0, c - 9 < adat}; [_heads addObject:@"ADAT A Out"];
        if (!optical) { for (int c = 17; c <= 24; c++) _columns[n++] = (Column){c, 2, 0, c - 17 < adat}; [_heads addObject:@"ADAT B Out"]; }
        else { for (int c = 27; c <= 28; c++) _columns[n++] = (Column){c, 2, 0, YES}; [_heads addObject:@"Optical"]; }
        for (int c = 25; c <= 26; c++) _columns[n++] = (Column){c, 3, 0, YES}; [_heads addObject:@"Coax"];
    } else {
        int all = _view == MXRouteInputs ? _device.inputCount : 18; NSString *what = _view == MXRouteInputs ? @"DAW Input" : @"Mixer Input";
        for (int first = 1; first <= all; first += 8, group++) {
            int last = MIN(first + 7, all); for (int c = first; c <= last; c++) _columns[n++] = (Column){c, group, 0, YES};
            [_heads addObject:[NSString stringWithFormat:last - first < 2 && all > 8 ? @"%2$d-%3$d" : @"%1$@ %2$d-%3$d", what, first, last]];
        }
    }
    _columnCount = n; int gaps = MAX(0, (int)_heads.count - 1) * GroupGap; _cell = n ? MIN(MXZ(39), floor((self.bounds.size.width - Names - MXZ(20) - gaps) / n)) : 0;
    for (int i = 0; i < n; i++) _columns[i].x = Names + i * _cell + _columns[i].group * GroupGap; _right = n ? _columns[n - 1].x + _cell : Names;
    _rowCount = 0; for (int k = 0; k < GroupCount; k++) {
        if (_view == MXRouteMixer && Groups[k].first > 54) continue;
        BOOL there = k == 2 ? !optical : k == 4 ? optical : YES; if (!there && ![self group:k feeds:0]) continue;      /* port B is one or the other; still shown if something hangs on it */
        _rows[_rowCount++] = (Row){0, k}; if (_open[k]) for (int s = Groups[k].first; s <= Groups[k].last; s++) _rows[_rowCount++] = (Row){s, k};
    }
    _scroll = MAX(0, MIN(_scroll, self.travel)); if (_inside) [self point:_pointer]; else self.needsDisplay = YES;
}
- (int)sourceAt:(int)column { return [_device sourceIn:_view channel:_columns[column].channel]; }
- (BOOL)group:(int)k feeds:(int)channel {                             /* 0: any */
    for (int i = 0; i < _columnCount; i++) if (!channel || _columns[i].channel == channel) { int s = [self sourceAt:i]; if (s >= Groups[k].first && s <= Groups[k].last) return YES; }
    return NO;
}
- (BOOL)works:(int)source { return PFSourceIsValid(self.general, source, self.rate); }

#pragma mark Places

- (CGFloat)room { return self.bounds.size.height - Head - 1; }
- (CGFloat)travel { return MAX(0, _rowCount * Line - self.room); }
- (void)scrollTo:(CGFloat)y { y = MAX(0, MIN(round(y), self.travel)); if (y != _scroll) { _scroll = y; if (_inside) [self point:_pointer]; self.needsDisplay = YES; } }
- (NSRect)track { NSRect b = self.bounds; return NSMakeRect(NSMaxX(b) - MXZ(13), Head + MXZ(3), MXZ(8), b.size.height - Head - 2 * MXZ(4)); }
- (NSRect)knob { NSRect t = NSInsetRect(self.track, 1, 1); CGFloat all = MAX(1, _rowCount * Line), h = MAX(MXZ(20), t.size.height * MIN(1, self.room / all)); return NSMakeRect(t.origin.x, t.origin.y + (self.travel ? (t.size.height - h) * _scroll / self.travel : 0), t.size.width, h); }
- (int)rowAt:(NSPoint)p { if (p.y < Head || p.y >= NSMaxY(self.bounds) - 1 || p.x < 1 || p.x >= _right) return -1; int r = (int)((p.y - Head + _scroll) / Line); return r < _rowCount ? r : -1; }
- (int)columnAt:(NSPoint)p { for (int i = 0; i < _columnCount; i++) if (p.x >= _columns[i].x && p.x < _columns[i].x + _cell) return i; return -1; }
- (NSRect)cellOfSource:(int)s to:(int)channel {
    for (int r = 0; r < _rowCount; r++) if (_rows[r].source == s) for (int c = 0; c < _columnCount; c++) if (_columns[c].channel == channel) { NSRect q = NSMakeRect(_columns[c].x, Head + r * Line - _scroll, _cell, Line); return q.origin.y >= Head && NSMaxY(q) < NSMaxY(self.bounds) ? q : NSZeroRect; }
    return NSZeroRect;
}

#pragma mark Drawing

- (void)drawKey:(NSRect)r works:(BOOL)on {                           /* a connection: a light key that stands out of the table */
    CGFloat e = MXZ(2), t = MAX(1, round(MXZoom())); NSRect k = NSInsetRect(r, e, e); k.origin.x += 1; k.size.width -= 1; k.size.height -= 1;
    CGContextRef g = NSGraphicsContext.currentContext.CGContext; CGContextSaveGState(g); CGContextSetAlpha(g, on ? 1 : 0.35); CGContextBeginTransparencyLayer(g, NULL);
    [[NSColor colorWithDeviceWhite:0 alpha:0.55] set]; [[NSBezierPath bezierPathWithRoundedRect:NSOffsetRect(k, 0, t) cornerRadius:MXZ(2)] fill]; [Gray(0x1a) set]; [[NSBezierPath bezierPathWithRoundedRect:k cornerRadius:MXZ(2)] fill];
    NSRect f = NSInsetRect(k, t, t); [[[NSGradient alloc] initWithColorsAndLocations:Gray(0xf4), 0.0, Gray(0xd2), 0.5, Gray(0xa5), 1.0, nil] drawInBezierPath:[NSBezierPath bezierPathWithRoundedRect:f cornerRadius:MXZ(2) - 1] angle:90];
    Fill(0xff, f.origin.x + t, f.origin.y, f.size.width - 2 * t, 1); Fill(0x6e, f.origin.x + t, NSMaxY(f) - 1, f.size.width - 2 * t, 1); CGContextEndTransparencyLayer(g); CGContextRestoreGState(g);
}
- (void)drawRow:(int)r at:(CGFloat)y {
    int s = _rows[r].source, k = _rows[r].group; CGFloat h = Line;
    if (!s) {
        Fill(0x4a, 1, y, _right - 1, h); for (int c = 0; c < _columnCount; c++) Fill(0x57, _columns[c].x, y, 1, h); Fill(0x5a, 1, y + h - 1, _right - 1, 1);
        CGFloat x = MXZ(12), m = y + floor(h / 2), a = MXZ(4); NSBezierPath *t = [NSBezierPath bezierPath]; NSPoint down[] = {{x - a, m - a / 2}, {x + a, m - a / 2}, {x, m + a}}, side[] = {{x - a / 2, m - a}, {x + a, m}, {x - a / 2, m + a}};
        [t appendBezierPathWithPoints:_open[k] ? down : side count:3]; [t closePath]; [Gray(_open[k] ? 0xff : 0xb4) set]; [t fill];
        Say(k == 5 && _view == MXRouteInputs ? @"DAW Playback (loopback)" : Groups[k].name, NSMakeRect(MXZ(22), y, Names - MXZ(22), h), 0xff, 0, YES);
        if (!_open[k]) for (int c = 0; c < _columnCount; c++) if ([self group:k feeds:_columns[c].channel]) { CGFloat d = MXZ(5); [Gray(0xd2) set]; [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(_columns[c].x + (_cell - d) / 2, y + (h - 1 - d) / 2, d, d)] fill]; }
        return;
    }
    BOOL works = [self works:s]; Fill(0x3d, 1, y, Names - 1, h); Say(PFSourceName(s), NSMakeRect(0, y, Names - MXZ(8), h), !works ? 0x70 : r == _hotRow ? 0xff : 0xc4, 2, YES);
    for (int c = 0; c < _columnCount; c++) { Fill(works && _columns[c].works ? s & 1 ? 0x2a : 0x2f : 0x37, _columns[c].x, y, _cell, h); Fill(0x44, _columns[c].x, y, 1, h); }
    Fill(0x44, 1, y + h - 1, _right - 1, 1);
}
- (void)drawRect:(NSRect)dirty {
    NSRect b = self.bounds; CGFloat h = Line, end = NSMaxY(b) - 1; [NSBezierPath drawElementGroupBackground:b cornerRadius:MXZ(4)]; if (!_columnCount) return;
    [NSGraphicsContext saveGraphicsState]; [[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(b, 1, 1) cornerRadius:MXZ(4) - 1] addClip]; Fill(0x3d, 0, 0, b.size.width, b.size.height);
    [NSGraphicsContext saveGraphicsState]; NSRectClip(NSMakeRect(1, Head, b.size.width - 2, end - Head)); int first = MAX(0, (int)(_scroll / h)), last = MIN(_rowCount - 1, (int)((_scroll + self.room) / h));
    for (int r = first; r <= last; r++) [self drawRow:r at:Head + r * h - _scroll];
    NSRect hot = NSZeroRect;
    if (_hotRow >= 0 && _rows[_hotRow].source) { CGFloat y = Head + _hotRow * h - _scroll; Veil(NSMakeRect(1, y, _right - 1, h), 0.06); if (_hotColumn >= 0) hot = [self span:_hotColumn at:y]; }
    if (_hotColumn >= 0) { NSRect s = [self span:_hotColumn at:Head]; s.size.height = end - Head; Veil(s, 0.06); }
    for (int r = first; r <= last; r++) if (_rows[r].source) for (int c = 0; c < _columnCount; c++) if ([self sourceAt:c] == _rows[r].source) [self drawKey:NSMakeRect(_columns[c].x, Head + r * h - _scroll, _cell, h) works:_columns[c].works && [self works:_rows[r].source]];
    if (hot.size.width) { [NSColor.whiteColor set]; NSBezierPath *o = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(hot, 0.5, 0.5) cornerRadius:1]; [o stroke]; }
    [NSGraphicsContext restoreGraphicsState];
    /* the head, which stays */
    for (int c = 0, from = 0; c < _columnCount; c++) if (c + 1 == _columnCount || _columns[c + 1].group != _columns[c].group) {
        int k = _columns[c].group; NSRect r = NSMakeRect(_columns[from].x, 1, _columns[c].x + _cell - _columns[from].x, Head - 1); Fill(k & 1 ? 0x45 : 0x4d, r.origin.x, 1, r.size.width, r.size.height); r.origin.y = MXZ(3); r.size.height = MXZ(18); Say(_heads[k], r, 0xff, 1, YES); from = c + 1;
    }
    if (_hotColumn >= 0) { NSRect s = [self span:_hotColumn at:MXZ(22)]; s.size.height = Head - MXZ(22); Veil(s, 0.06); }
    for (int c = 0; c < _columnCount; c++) Say([self shortName:_columns[c].channel], NSMakeRect(_columns[c].x + 1, MXZ(21), _cell - 1, MXZ(18)), !_columns[c].works ? 0x70 : c == _hotColumn ? 0xff : 0xc4, 1, _view != MXRouteMixer);
    for (int c = 0; c + 1 < _columnCount; c++) if (_columns[c + 1].group != _columns[c].group) { CGFloat x = _columns[c].x + _cell; Fill(0x77, x, 1, 1, end - 1); Fill(0x26, x + 1, 1, GroupGap - 1, end - 1); }
    [Gray(0x80) set]; NSBezierPath *slant = [NSBezierPath bezierPath]; [slant moveToPoint:NSMakePoint(1, 1)]; [slant lineToPoint:NSMakePoint(Names - 1, Head - 1)]; [slant stroke];
    Say(@"Source", NSMakeRect(MXZ(12), MXZ(21), MXZ(80), MXZ(18)), 0xa0, 0, YES); Say(@"Destination", NSMakeRect(0, MXZ(2), Names - MXZ(8), MXZ(18)), 0xa0, 2, YES);
    Fill(0x80, 1, Head - 1, _right - 1, 1); Fill(0x80, Names - 1, 1, 1, end - 1); Fill(0x77, _right, 1, 1, end - 1);
    if (self.travel) { [Gray(0x1b) set]; NSRect t = self.track; [[NSBezierPath bezierPathWithRoundedRect:t cornerRadius:t.size.width / 2] fill]; [Gray(0x8c) set]; NSRect q = self.knob; [[NSBezierPath bezierPathWithRoundedRect:q cornerRadius:q.size.width / 2] fill]; }
    [NSGraphicsContext restoreGraphicsState];
}
- (int)partner:(int)c { int other = (_columns[c].channel & 1) ? c + 1 : c - 1; return _stereo && other >= 0 && other < _columnCount && _columns[other].group == _columns[c].group ? other : c; }
- (NSRect)span:(int)c at:(CGFloat)y { int o = [self partner:c]; return NSMakeRect(_columns[MIN(c, o)].x, y, (o == c ? 1 : 2) * _cell + 1, Line); }

#pragma mark Words

- (NSString *)shortName:(int)c {
    if (_view == MXRouteInputs) return @(c).stringValue;
    if (_view == MXRouteMixer) { NSString *l = [_device.persistent.content valueForKey:@"channelPairs"][(c - 1) / 2][c & 1 ? @"labelL" : @"labelR"]; return [l isKindOfClass:NSString.class] && l.length ? l : @(c).stringValue; }
    return c <= 8 ? @(c).stringValue : c <= 24 ? @((c - 1) % 8 + 1).stringValue : c & 1 ? @"L" : @"R";
}
- (NSString *)longName:(int)c {
    NSString *s = [self shortName:c]; if (_view == MXRouteInputs) return [NSString stringWithFormat:@"DAW Input %d", c];
    if (_view == MXRouteMixer) return [s isEqual:@(c).stringValue] ? [NSString stringWithFormat:@"Mixer Input %d", c] : [NSString stringWithFormat:@"Mixer Input %d (%@)", c, s];
    if (c <= 4) return [NSString stringWithFormat:@"Analog Out %d (Headphones %d %@)", c, (c + 1) / 2, c & 1 ? @"L" : @"R"];
    return [NSString stringWithFormat:@"%@ %@", c <= 8 ? @"Analog Out" : c <= 16 ? @"ADAT A Out" : c <= 24 ? @"ADAT B Out" : c <= 26 ? @"S/PDIF Coax Out" : @"S/PDIF Optical Out", s];
}
- (NSString *)routeUnderPointer {
    int s = _hotRow >= 0 ? _rows[_hotRow].source : 0; if (!s) return nil; if (_hotColumn < 0) return PFSourceName(s);
    if (![self works:s]) return [PFSourceName(s) stringByAppendingString:PFSourceIsValid(self.general, s, 44100) ? @": not at this sample rate" : s > 28 ? @": software return off" : @": input port off"];
    int c = _columns[_hotColumn].channel; if (!_columns[_hotColumn].works) return [[self longName:c] stringByAppendingString:@": not at this sample rate"];
    return [NSString stringWithFormat:@"%@  \u2192  %@%@", PFSourceName(s), [self longName:c], _view == MXRouteInputs && s > 28 && s <= 54 ? @" (loopback)" : @""];
}

#pragma mark Mouse

- (void)updateTrackingAreas {
    [super updateTrackingAreas]; if (_area) [self removeTrackingArea:_area];
    _area = [[NSTrackingArea alloc] initWithRect:self.bounds options:NSTrackingMouseMoved | NSTrackingMouseEnteredAndExited | NSTrackingActiveInKeyWindow owner:self userInfo:nil]; [self addTrackingArea:_area];
}
- (void)point:(NSPoint)p { _inside = YES; _pointer = p; _hotRow = [self rowAt:p]; _hotColumn = [self columnAt:p]; if (p.y >= Head && _hotRow < 0) _hotColumn = -1; self.needsDisplay = YES; if (_says) _says(self.routeUnderPointer); }
- (void)mouseMoved:(NSEvent *)e { [self point:[self convertPoint:e.locationInWindow fromView:nil]]; }
- (void)mouseEntered:(NSEvent *)e { [self mouseMoved:e]; }
- (void)mouseExited:(NSEvent *)e { _inside = NO; _hotRow = _hotColumn = -1; self.needsDisplay = YES; if (_says) _says(nil); }
- (void)scrollWheel:(NSEvent *)e { [self scrollTo:_scroll - e.scrollingDeltaY * (e.hasPreciseScrollingDeltas ? 1 : Line)]; }
- (void)mouseDown:(NSEvent *)e {
    NSPoint p = [self convertPoint:e.locationInWindow fromView:nil]; if (!self.travel || p.x < NSMinX(self.track) - MXZ(3) || p.y < Head) { [self press:p]; return; }
    NSRect k = self.knob; CGFloat hold = p.y >= NSMinY(k) && p.y < NSMaxY(k) ? p.y - k.origin.y : k.size.height / 2, way = NSInsetRect(self.track, 1, 1).size.height - k.size.height;
    for (;; e = [self.window nextEventMatchingMask:NSEventMaskLeftMouseUp | NSEventMaskLeftMouseDragged]) {
        [self scrollTo:([self convertPoint:e.locationInWindow fromView:nil].y - hold - self.track.origin.y - 1) / MAX(1, way) * self.travel]; if (e.type == NSEventTypeLeftMouseUp) break;
    }
}
/* A free cell connects, and what the destination had before is gone; a connected one lets go. */
- (void)press:(NSPoint)p {
    int r = [self rowAt:p], c = [self columnAt:p]; if (r < 0) return; int s = _rows[r].source; if (!s) { _open[_rows[r].group] ^= YES; [self rebuild]; return; } if (c < 0) return;
    int o = [self partner:c], to[2] = {MIN(c, o), MAX(c, o)}, n = o == c ? 1 : 2, from = n == 2 ? s - !(s & 1) : s; BOOL off = YES; for (int i = 0; i < n; i++) off &= [self sourceAt:to[i]] == from + i;
    if (!off && (!_columns[c].works || ![self works:s])) { NSBeep(); return; }
    if (!off && _view == MXRouteInputs && s > 28 && s <= 54 && !MXAgreeToLoopback()) return;
    for (int i = 0; i < n; i++) [_device setSource:off ? 0 : from + i in:_view channel:_columns[to[i]].channel];
    [self point:p];
}
@end

#pragma mark Test

#import "Status.h"
#import "Store.h"
#import "MatrixFiles.h"
#import "AuxMix.h"
static void SavePicture(NSView *v, NSString *file) {
    NSSize z = v.bounds.size; NSBitmapImageRep *b = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:2 * z.width pixelsHigh:2 * z.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    b.size = z; [v cacheDisplayInRect:v.bounds toBitmapImageRep:b]; [[b representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:file atomically:YES];
}
static id Find(NSView *v, Class c) { if ([v isKindOfClass:c]) return v; for (NSView *s in v.subviews) { id x = Find(s, c); if (x) return x; } return nil; }
void MXPoseMatrix(NSView *tab) {
    MXRouteMatrix *m = Find(tab, MXRouteMatrix.class); [(MXSegments *)Find(tab, MXSegments.class) pick:1]; for (NSString *g in @[@"Analog In", @"DAW Playback"]) [m setGroup:g open:NO]; [m setGroup:@"Aux Sends" open:YES];
    NSRect r = [m cellOfSource:55 to:17]; [m point:NSMakePoint(NSMidX(r), NSMidY(r))];
}
int MXTestRouter(id controller, NSString *dir) {
    __block int n = 0, bad = 0; void (^is)(const char *, BOOL) = ^(const char *what, BOOL ok) { n++; if (!ok) { bad++; printf("WRONG %s\n", what); } }; void (^settle)(void) = ^{ [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.1]]; };
    MXPanelWindowController *w = controller; MXDeviceModel *d = w.deviceModel; NSMutableDictionary *g = [d.persistent.content valueForKey:@"generalSettings"]; MXPrefs.enhanced = NO;
    for (NSTabViewItem *i in w.tabView.tabViewItems) if ([i.label isEqual:@"Router"]) [w.tabView selectTabViewItem:i]; settle();
    NSView *root = w.tabView.selectedTabViewItem.view, *all = w.window.contentView; MXRouteMatrix *m = Find(root, MXRouteMatrix.class); NSMutableString *(^places)(void) = ^{ NSMutableString *t = [NSMutableString string]; for (NSView *v in root.subviews) if (![@[@"MXRouteMatrix", @"MXSegments", @"NSTextField"] containsObject:v.className]) { [t appendFormat:@"%p %@ %d\n", v, NSStringFromRect(v.frame), v.hidden]; for (NSView *x in v.subviews) { [t appendFormat:@" %p %@ %d\n", x, NSStringFromRect(x.frame), x.hidden]; for (NSView *y in x.subviews) [t appendFormat:@"  %@ %d\n", NSStringFromRect(y.frame), y.hidden]; } } return t; }; NSString *before = places();
    is("the original is what opens", m && m.hidden); if (dir) SavePicture(all, [dir stringByAppendingString:@"/original.png"]); MXPrefs.enhanced = YES; settle(); is("enhanced", !m.hidden);
    PFRouting (^table)(void) = ^{ return PFMakeRouting(d.persistent.content, PF2626, [g[@"sampleRate"] intValue]); }; int (^fed)(uint32_t) = ^int(uint32_t dst) { PFRouting r = table(); for (uint32_t i = 0; i < r.count; i++) if ((r.route[i] & 0xff) == dst) return r.route[i] >> 8; return -1; };
    BOOL (^press)(int, int) = ^BOOL(int s, int c) { NSRect r = [m cellOfSource:s to:c]; if (!r.size.width) return NO; [m press:NSMakePoint(NSMidX(r), NSMidY(r))]; settle(); return YES; }; __block NSString *said; void (^show)(NSString *) = m.says; m.says = ^(NSString *s) { said = s; show(s); };
    is("one cell", press(1, 5) && [d sourceIn:MXRouteOutputs channel:5] == 1 && fed(0x54) == 0x50 && fed(0x55) == 0xb5); is("only then custom", [d outputPairIsCustom:3]); is("the other side makes it a pair again", press(2, 6) && ![d outputPairIsCustom:3] && [g[@"outputRoutingPair3"] intValue] == 1);
    is("a second click lets go", press(1, 5) && fed(0x54) >> 4 == 0xf && fed(0x55) == 0x51); is("one source, two outputs", press(1, 5) && press(1, 6) && fed(0x54) == 0x50 && fed(0x55) == 0x50); is("a swap", press(31, 4) && press(32, 3) && fed(0x52) == 0xb3 && fed(0x53) == 0xb2);
    m.stereo = YES; is("stereo sets both, from either side", press(30, 8) && fed(0x56) == 0xb0 && fed(0x57) == 0xb1 && [g[@"outputRoutingPair4"] intValue] == 15); is("and lets both go", press(29, 7) && [g[@"outputRoutingPair4"] intValue] == 0 && ![d outputPairIsCustom:4]); m.stereo = NO;
    is("what it says", ([m point:NSMakePoint(NSMidX([m cellOfSource:32 to:3]), NSMidY([m cellOfSource:32 to:3]))], [said isEqual:@"DAW 4  \u2192  Analog Out 3 (Headphones 2 L)"])); if (dir) SavePicture(all, [dir stringByAppendingString:@"/1-outputs.png"]);
    [(MXSegments *)Find(root, MXSegments.class) pick:1]; __block int asked = 0; __block BOOL answer = NO; MXAgreeToLoopback = ^BOOL { asked++; return answer; };
    is("a loopback asks", press(29, 25) && asked == 1 && fed(0xc8) == 0x00); answer = YES; is("and connects", press(29, 25) && press(30, 26) && fed(0xc8) == 0xb0 && fed(0xc9) == 0xb1 && d.hasCustomInputs); PFRouting r = table(); is("the computer's channels stay", r.in[0] == 16 && r.in[1] == 10);
    is("the usual source again: nothing of ours", (press(1, 1), fed(0xb0) >> 4 == 0xf) && press(1, 1) && [g[PFInputKey(1)] intValue] == 0); [m point:NSMakePoint(NSMidX([m cellOfSource:29 to:25]), NSMidY([m cellOfSource:29 to:25]))];
    NSView *order = Find(root, MXChannelReorderingView.class); is("the order of the ports is there", !order.superview.hidden); if (dir) SavePicture(all, [dir stringByAppendingString:@"/2-daw-inputs.png"]);
    [(MXSegments *)Find(root, MXSegments.class) pick:2]; is("not with the mixer", order.superview.hidden); is("a mixer input", press(3, 1) && fed(0x20) == 0x52); is("and none", press(3, 1) && [d sourceIn:MXRouteMixer channel:1] == 0); if (dir) SavePicture(all, [dir stringByAppendingString:@"/3-mixer-inputs.png"]); press(1, 1);
    [(MXSegments *)Find(root, MXSegments.class) pick:0]; [m setGroup:@"ADAT A In" open:YES]; [g setValue:@96000 forKey:@"sampleRate"]; settle(); is("what the rate takes away cannot be chosen", press(13, 2) && [d sourceIn:MXRouteOutputs channel:2] == 70 && press(9, 13) && [d sourceIn:MXRouteOutputs channel:13] != 9);
    if (dir) SavePicture(all, [dir stringByAppendingString:@"/4-outputs-96.png"]); [g setValue:@44100 forKey:@"sampleRate"]; [m setGroup:@"ADAT A In" open:NO]; [g setValue:@1 forKey:@"opticalPortBMode"]; settle(); is("port B as S/PDIF", !NSIsEmptyRect([m cellOfSource:1 to:27]) && NSIsEmptyRect([m cellOfSource:1 to:17]) && press(1, 27) && fed(0x06) == 0x50); [g setValue:@0 forKey:@"opticalPortBMode"]; settle();
    [m scrollTo:1e6]; is("scrolls to the end", !NSIsEmptyRect([m cellOfSource:70 to:1])); [m scrollTo:0];
    /* undo, through a store on a file of its own */
    NSString *file = [NSTemporaryDirectory() stringByAppendingFormat:@"router test %d.plist", getpid()]; MXSettingsStore *s = [[MXSettingsStore alloc] initWithDevice:d path:file]; int was = [d sourceIn:MXRouteOutputs channel:1]; press(5, 1); [s flush]; is("undo knows its name", [s.undoName isEqual:@"Output Source"]); [s undo]; is("undone", [d sourceIn:MXRouteOutputs channel:1] == was); [s redo]; is("redone", [d sourceIn:MXRouteOutputs channel:1] == 5); [s stop]; unlink(file.fileSystemRepresentation);
    /* the menu of the matrices, on a store of its own */
    { NSString *f2 = [file stringByAppendingString:@".2"]; MXSettingsStore *t = [[MXSettingsStore alloc] initWithDevice:d path:f2]; MXDropButton *b = Find(root, MXDropButton.class); NSMenu *menu = b.menu; void (^choose)(NSString *) = ^(NSString *title) { [menu.delegate menuNeedsUpdate:menu]; NSInteger at = [menu indexOfItemWithTitle:title]; is(title.UTF8String, at >= 0); if (at >= 0) [menu performActionForItemAtIndex:at]; settle(); };
      is("the button is there, right of the route", b && !b.hidden && NSMaxX(b.frame) <= NSMaxX(m.frame) + 1); [d setSource:3 in:MXRouteOutputs channel:1]; [d setSource:55 in:MXRouteInputs channel:17]; [d setSource:33 in:MXRouteMixer channel:4]; [t flush]; NSDictionary *mine = MXMatrixOf(d);
      choose(@"Reset Outputs"); [t flush]; is("the outputs only", [d sourceIn:MXRouteOutputs channel:1] == 69 && [d sourceIn:MXRouteInputs channel:17] == 55 && [d sourceIn:MXRouteMixer channel:4] == 33); [t undo]; is("a reset undone", [MXMatrixOf(d) isEqual:mine]);
      choose(@"Reset All Three"); [t flush]; NSDictionary *reset = MXMatrixOf(d); is("all three", [d sourceIn:MXRouteInputs channel:17] == 17 && [d sourceIn:MXRouteMixer channel:4] == 4); [t undo]; is("undone in one step", [MXMatrixOf(d) isEqual:mine]); [t redo]; is("and redone", [MXMatrixOf(d) isEqual:reset]);
      MXLoadMatrix(mine, d); [t flush]; is("loaded", [MXMatrixOf(d) isEqual:mine]); [t undo]; is("a load undone in one step", [MXMatrixOf(d) isEqual:reset]);
      NSDictionary *c = d.persistent.content; for (id p in c[@"channelPairs"]) [p setValue:@-7 forKey:@"aux1L"]; [t flush]; MXPasteMix(MXCopyMix(c, 1), c, 3); [t flush]; is("a pasted mix is one step, with its name", [t.undoName isEqual:@"Aux Mix"] && [c[@"channelPairs"][8][@"aux3L"] intValue] == -7); [t undo]; is("undone", [c[@"channelPairs"][0][@"aux3L"] intValue] != -7 && [c[@"channelPairs"][8][@"aux3L"] intValue] != -7);
      [t stop]; unlink(f2.fileSystemRepresentation); }
    MXPrefs.enhanced = NO; settle(); is("back to the original, everything in its place", [before isEqual:places()] && m.hidden); if (dir) SavePicture(all, [dir stringByAppendingString:@"/5-original-custom.png"]);
    printf("router: %d checks, %d wrong\n", n, bad); return bad != 0;
}
