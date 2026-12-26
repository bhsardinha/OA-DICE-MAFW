#import "Visor.h"

NSArray<NSString *> *MXVisorLines(int s) {
    if (s < 1 || s > 54) return @[@"---", @""];
    if (s <= 8) return @[@"ANLG", @(s).stringValue]; if (s <= 24) return @[@"ADAT", [NSString stringWithFormat:@"%c%d", s <= 16 ? 'A' : 'B', (s - 9) % 8 + 1]];
    if (s <= 28) return @[@"SPDIF", [NSString stringWithFormat:@"%@ %c", s <= 26 ? @"CX" : @"OP", s & 1 ? 'L' : 'R']]; return @[@"DAW", @(s - 28).stringValue];
}
NSSize MXVisorSize(void) { return NSMakeSize(MXZ(43), MXZ(35)); }

/* 7 rows from the top, the leftmost dot in the highest of the letter's bits */
typedef struct { char c; int wide; uint8_t row[7]; } Letter;
static const Letter Letters[] = {
    {'A', 5, {14, 17, 17, 31, 17, 17, 17}}, {'B', 5, {30, 17, 17, 30, 17, 17, 30}}, {'C', 5, {14, 17, 16, 16, 16, 17, 14}}, {'D', 5, {30, 17, 17, 17, 17, 17, 30}}, {'F', 5, {31, 16, 16, 30, 16, 16, 16}}, {'G', 5, {14, 17, 16, 23, 17, 17, 14}},
    {'I', 3, {7, 2, 2, 2, 2, 2, 7}}, {'L', 5, {16, 16, 16, 16, 16, 16, 31}}, {'N', 5, {17, 25, 21, 19, 17, 17, 17}}, {'O', 5, {14, 17, 17, 17, 17, 17, 14}}, {'P', 5, {30, 17, 17, 30, 16, 16, 16}}, {'R', 5, {30, 17, 17, 30, 20, 18, 17}},
    {'S', 5, {15, 16, 16, 14, 1, 1, 30}}, {'T', 5, {31, 4, 4, 4, 4, 4, 4}}, {'W', 5, {17, 17, 17, 21, 21, 27, 17}}, {'X', 5, {17, 17, 10, 4, 10, 17, 17}}, {'-', 5, {0, 0, 0, 31, 0, 0, 0}}, {' ', 3, {0}},
    {'0', 5, {14, 17, 19, 21, 25, 17, 14}}, {'1', 3, {2, 6, 2, 2, 2, 2, 7}}, {'2', 5, {14, 17, 1, 2, 4, 8, 31}}, {'3', 5, {31, 2, 4, 2, 1, 17, 14}}, {'4', 5, {2, 6, 10, 18, 31, 2, 2}}, {'5', 5, {31, 16, 30, 1, 1, 17, 14}},
    {'6', 5, {6, 8, 16, 30, 17, 17, 14}}, {'7', 5, {31, 1, 2, 4, 8, 8, 8}}, {'8', 5, {14, 17, 17, 14, 17, 17, 14}}, {'9', 5, {14, 17, 17, 15, 1, 2, 12}}};
static const Letter *Find(unichar c) { for (size_t i = 0; i < sizeof Letters / sizeof *Letters; i++) if (Letters[i].c == c) return &Letters[i]; return NULL; }
static int Wide(NSString *t) { int w = 0; for (NSUInteger i = 0; i < t.length; i++) { const Letter *l = Find([t characterAtIndex:i]); if (l) w += l->wide + 1; } return MAX(0, w - 1); }
static NSColor *Amber(CGFloat a) { return [NSColor colorWithSRGBRed:(24 + 200 * a) / 255 green:(18 + 128 * a) / 255 blue:(9 + 23 * a) / 255 alpha:1]; }      /* 0: a dot that is off */

void MXDrawVisor(NSRect r, int source, BOOL dim) {
    NSArray<NSString *> *lines = MXVisorLines(source); CGContextRef g = NSGraphicsContext.currentContext.CGContext; BOOL flipped = NSGraphicsContext.currentContext.isFlipped;
    CGFloat s = MAX(1, round(fabs(CGContextConvertSizeToDeviceSpace(g, CGSizeMake(1, 1)).width)));      /* the screen's pixels in a point */
    [[NSColor colorWithDeviceWhite:0.5 alpha:1] set]; [[NSBezierPath bezierPathWithRoundedRect:r cornerRadius:MXZ(4)] fill]; NSRect in = NSInsetRect(r, 1, 1); NSBezierPath *glass = [NSBezierPath bezierPathWithRoundedRect:in cornerRadius:MXZ(4) - 1];
    [NSColor.blackColor set]; [glass fill]; [NSGraphicsContext saveGraphicsState]; [glass addClip];
    /* Every dot is whole pixels, or the letters blur. As at 100%, where a dot is a point: one size for all names, and never more than 0.75 of the glass for the longest, SPDIF, 27 dots. */
    int room = (int)floor(in.size.width * s), dot = (int)MAX(1, MIN(round(MXZoom() * s), floor(0.75 * room / 27))), gap = dot > 3, across = 29;
    for (int n = 0; n < 2; n++) {
        CGFloat away = MIN(0.21 * r.size.height, 8.5 * dot / s), middle = r.size.height / 2 + (n ? away : -away), top = round((middle * s - 3.5 * dot)) / s; int first = (int)round((room - Wide(lines[n]) * dot) / 2.0), left = (room - across * dot) / 2;
        void (^put)(int, int) = ^(int px, int row) { CGFloat w = (dot - gap) / s, y = top + row * dot / s; NSRectFill(NSMakeRect(in.origin.x + px / s, flipped ? r.origin.y + y : NSMaxY(r) - y - w, w, w)); };
        if (dot > 1) { [Amber(0) set]; for (int row = 0; row < 7; row++) for (int c = 0; c < across; c++) { CGFloat w = (dot - 1) / s, y = top + row * dot / s; NSRectFill(NSMakeRect(in.origin.x + (left + c * dot) / s, flipped ? r.origin.y + y : NSMaxY(r) - y - w, w, w)); } }
        [NSGraphicsContext saveGraphicsState]; if (!dim) CGContextSetShadowWithColor(g, CGSizeZero, 2.5 * dot + 1, [Amber(1) colorWithAlphaComponent:0.75].CGColor);      /* a soft glow, about the letters as one */
        CGContextBeginTransparencyLayer(g, NULL); [Amber(dim ? 0.32 : 1) set]; int x = first;
        for (NSUInteger i = 0; i < lines[n].length; i++) { const Letter *l = Find([lines[n] characterAtIndex:i]); if (!l) continue; for (int row = 0; row < 7; row++) for (int c = 0; c < l->wide; c++) if (l->row[row] >> (l->wide - 1 - c) & 1) put(x + c * dot, row); x += (l->wide + 1) * dot; }
        CGContextEndTransparencyLayer(g); [NSGraphicsContext restoreGraphicsState];
    }
    NSRect shine = in; shine.size.height = round(in.size.height * 0.45); if (!flipped) shine.origin.y = NSMaxY(in) - shine.size.height; NSColor *high = [NSColor colorWithDeviceWhite:1 alpha:0.12], *none = [NSColor colorWithDeviceWhite:1 alpha:0];
    [[[NSGradient alloc] initWithStartingColor:flipped ? high : none endingColor:flipped ? none : high] drawInRect:shine angle:90]; [NSGraphicsContext restoreGraphicsState];
}
