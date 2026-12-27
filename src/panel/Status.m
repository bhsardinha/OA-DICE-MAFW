#import "Status.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"
#import "Units.h"

enum { ClockInternal = 12, MixerOut = 35, Lowest = -84 };

#pragma mark Preferences

static NSString *const JobLabel = @"com.openaudio.dice.panel";
NSString *const MXPanelStyleChanged = @"MXPanelStyleChanged";
@implementation MXPrefs
+ (BOOL)get:(NSString *)k { id v = [NSUserDefaults.standardUserDefaults objectForKey:k]; return v ? [v boolValue] : YES; }
+ (void)set:(NSString *)k to:(BOOL)on other:(NSString *)o { NSUserDefaults *d = NSUserDefaults.standardUserDefaults; [d setBool:on forKey:k]; if (!on) [d setBool:YES forKey:o]; }
+ (BOOL)showInMenuBar { return [self get:@"ShowInMenuBar"]; }
+ (void)setShowInMenuBar:(BOOL)on { [self set:@"ShowInMenuBar" to:on other:@"ShowInDock"]; }
+ (BOOL)showInDock { return [self get:@"ShowInDock"]; }
+ (void)setShowInDock:(BOOL)on { [self set:@"ShowInDock" to:on other:@"ShowInMenuBar"]; }
static int Trial = -1;                                                /* a test's own: the preferences are the user's */
+ (void)tryStyles { Trial = 0; }
+ (BOOL)enhanced { return Trial >= 0 ? Trial : [NSUserDefaults.standardUserDefaults boolForKey:@"EnhancedRouter"]; }      /* the name is from when it was the Router alone */
+ (void)setEnhanced:(BOOL)on { if (Trial >= 0) Trial = on; else [NSUserDefaults.standardUserDefaults setBool:on forKey:@"EnhancedRouter"]; [NSNotificationCenter.defaultCenter postNotificationName:MXPanelStyleChanged object:nil]; }
+ (NSString *)jobFile { return [NSHomeDirectory() stringByAppendingFormat:@"/Library/LaunchAgents/%@.plist", JobLabel]; }
+ (NSDictionary *)job { return @{@"Label": JobLabel, @"ProgramArguments": @[NSBundle.mainBundle.executablePath, @"--background"], @"RunAtLoad": @YES, @"ProcessType": @"Interactive"}; }
+ (BOOL)launchAtLogin { return [NSFileManager.defaultManager fileExistsAtPath:self.jobFile]; }
+ (void)setLaunchAtLogin:(BOOL)on {
    NSFileManager *m = NSFileManager.defaultManager; if (!on) { [m removeItemAtPath:self.jobFile error:NULL]; return; }
    [m createDirectoryAtPath:self.jobFile.stringByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:NULL]; if (![self.job writeToFile:self.jobFile atomically:YES]) NSBeep();
}
/* Only then: macOS 13 and later announce every rewrite to the user. */
+ (void)updateLaunchAgentIfMoved { if (self.launchAtLogin && ![[NSDictionary dictionaryWithContentsOfFile:self.jobFile] isEqual:self.job]) self.launchAtLogin = YES; }
@end

#pragma mark A fader in the menu

@interface MXMenuFader : NSView
@property (nonatomic, readonly) NSSlider *slider;
- (instancetype)initWithTitle:(NSString *)title pair:(NSMutableDictionary *)pair note:(NSString *)note;    /* note: why it does nothing now; nil if it does */
@end
@implementation MXMenuFader { NSMutableDictionary *_pair; NSTextField *_value; double _offL, _offR; }
static NSTextField *Text(NSString *s, NSRect f, CGFloat size, NSColor *c) { NSTextField *t = [NSTextField labelWithString:s]; t.frame = f; t.font = [NSFont menuFontOfSize:size]; t.textColor = c; return t; }
- (instancetype)initWithTitle:(NSString *)title pair:(NSMutableDictionary *)pair note:(NSString *)note {
    if (!(self = [super initWithFrame:NSMakeRect(0, 0, 270, 46)])) return nil;
    _pair = pair; double l = [pair[@"levelL"] doubleValue], r = [pair[@"levelR"] doubleValue], top = MAX(l, r); _offL = l - top; _offR = r - top;       /* the louder side is shown; the difference stays */
    [self addSubview:Text(title, NSMakeRect(20, 25, 110, 17), 13, note ? NSColor.disabledControlTextColor : NSColor.labelColor)];
    _value = Text(note ?: @"", NSMakeRect(120, 25, 132, 17), 11, NSColor.secondaryLabelColor); _value.alignment = NSTextAlignmentRight; [self addSubview:_value];
    _slider = [NSSlider sliderWithValue:0 minValue:0 maxValue:1 target:self action:@selector(moved)]; _slider.frame = NSMakeRect(18, 4, 236, 20); _slider.continuous = YES; _slider.enabled = !note; [self addSubview:_slider];
    _slider.doubleValue = top <= Lowest ? 0 : 1 - MIN(1, log(fabs(top) + 1) / log(-Lowest)); if (!note) [self show:top]; return self;      /* the travel of the Mixer tab's faders */
}
- (void)show:(double)dB { _value.stringValue = dB <= Lowest ? @"-\u221e dB" : [NSString stringWithFormat:@"%.1f dB", dB]; }
- (void)moved {
    double t = _slider.doubleValue, dB = t <= 0 ? Lowest : t >= 1 ? 0 : 1 - pow(-Lowest, 1 - t); [self show:dB];
    [_pair setValue:@((float)MAX(Lowest, dB + _offL)) forKey:@"levelL"]; [_pair setValue:@((float)MAX(Lowest, dB + _offR)) forKey:@"levelR"];
}
@end

#pragma mark The menu

@implementation MXStatusMenu { NSStatusItem *_item; NSTimer *_timer; NSString *_shown; }
- (instancetype)init { if ((self = [super init])) { _menu = [NSMenu new]; _menu.delegate = self; _menu.autoenablesItems = NO; } return self; }
- (BOOL)installed { return _item != nil; }
- (void)setInstalled:(BOOL)on {
    if (on == self.installed) return;
    [_timer invalidate]; _timer = nil; _shown = nil;
    if (!on) { [NSStatusBar.systemStatusBar removeStatusItem:_item]; _item = nil; return; }
    _item = [NSStatusBar.systemStatusBar statusItemWithLength:NSSquareStatusItemLength]; NSStatusBarButton *b = _item.button;
    b.target = self; b.action = @selector(clicked); [b sendActionOn:NSEventMaskLeftMouseUp | NSEventMaskRightMouseUp];
    __weak typeof(self) me = self; _timer = [NSTimer timerWithTimeInterval:2 repeats:YES block:^(NSTimer *t) { [me refresh]; }]; _timer.tolerance = 0.5; [NSRunLoop.mainRunLoop addTimer:_timer forMode:NSRunLoopCommonModes]; [self refresh];
}
- (void)clicked { NSEvent *e = NSApp.currentEvent; if (e.type == NSEventTypeRightMouseUp || e.modifierFlags & NSEventModifierFlagControl) [self open]; else [self openPanel:nil]; }
/* Attached only while it is shown, or every click would open it. */
- (void)open { if (!_item) return; _item.menu = _menu; [_item.button performClick:nil]; _item.menu = nil; }

- (NSMutableDictionary *)general { return [_owner.deviceModel.persistent.content valueForKey:@"generalSettings"]; }
- (int)setting:(NSString *)k { return [self.general[k] intValue]; }
- (void)set:(NSString *)k to:(id)v { [self.general setValue:v forKey:k]; [self refresh]; }
- (NSDictionary *)state { return PFState([[_owner.deviceModel valueForKey:@"GUID"] unsignedLongLongValue]); }

- (void)refresh {
    if (!_item) return;
    BOOL on = _owner.connected, agent = on && MXAgentIsRunning(), muted = [self setting:PFMuteKey] != 0; NSDictionary *s = self.state; BOOL loose = agent && s && ![s[@"locked"] boolValue];
    NSString *tip = !on ? @"ProFire: no interface connected" : [NSString stringWithFormat:@"%@%@%@%@", _owner.deviceModel.displayName, agent ? @"" : @" - its Agent is not running", loose ? @" - clock not locked" : @"", muted ? @" - outputs muted" : @""];
    if ([tip isEqual:_shown]) return;
    _shown = tip; NSStatusBarButton *b = _item.button; b.image = [MXStatusMenu iconMuted:muted unlocked:loose]; b.appearsDisabled = !on; b.toolTip = tip;
}
/* A template image, so it follows a light or a dark menu bar. Three faders where the BeBoB panel has three level bars: both icons can be there at once.
   Muted and not locked are marked as they are there: a stroke across, a ring at the top right. */
+ (NSImage *)iconMuted:(BOOL)muted unlocked:(BOOL)unlocked {
    NSImage *i = [NSImage imageWithSize:NSMakeSize(18, 18) flipped:NO drawingHandler:^BOOL(NSRect r) {
        [NSColor.blackColor set]; const CGFloat x[] = {4, 9, 14}, cap[] = {10, 5, 8};
        for (int n = 0; n < 3; n++) {
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x[n] - 0.5, 2, 1, unlocked && n == 2 ? 9 : 14) xRadius:0.5 yRadius:0.5] fill];
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(x[n] - 2, cap[n] - (unlocked && n == 2 ? 3 : 0), 4, 3) xRadius:1 yRadius:1] fill];
        }
        if (unlocked) { NSBezierPath *o = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(12, 12, 5, 5)]; o.lineWidth = 1.4; [o stroke]; }
        if (muted) { NSBezierPath *p = [NSBezierPath bezierPath]; p.lineWidth = 1.8; p.lineCapStyle = NSLineCapStyleRound; [p moveToPoint:NSMakePoint(1.5, 16)]; [p lineToPoint:NSMakePoint(16.5, 1.5)]; [p stroke]; }
        return YES;
    }];
    i.template = YES; return i;
}

static NSMenuItem *Add(NSMenu *m, NSString *title, id target, SEL action, id what, BOOL on) {
    NSMenuItem *i = [m addItemWithTitle:title action:action keyEquivalent:@""]; i.target = target; i.representedObject = what; i.state = on; i.enabled = action != NULL; return i;
}
static NSMenu *Sub(NSMenu *m, NSString *title) { NSMenu *s = [NSMenu new]; s.autoenablesItems = NO; [m addItemWithTitle:title action:NULL keyEquivalent:@""].submenu = s; return s; }
- (NSString *)rateText { return [[NSValueTransformer valueTransformerForName:@"DisplayNameForSampleRate"] transformedValue:@([self setting:@"sampleRate"])]; }

/* The 610's five mixers, each with its fader and its mute. Its outputs have no sources to choose. */
- (void)addMixersTo:(NSMenu *)m {
    MXDeviceModel *d = _owner.deviceModel;
    for (int i = 0; i < PF610Mixers; i++) {
        NSDictionary *mixer = [d mixer:i]; NSMutableDictionary *master = mixer[@"masterMixPair"]; NSString *name = mixer[@"generalSettings"][@"monitorName"]; BOOL on = PFMixerSlot(self.general, PF610, i, [self setting:@"sampleRate"]) >= 0;
        NSMenuItem *fader = [NSMenuItem new]; fader.view = [[MXMenuFader alloc] initWithTitle:name pair:master note:on ? nil : @"off above 96 kHz"]; [m addItem:fader];
        Add(m, [@"Mute " stringByAppendingString:name], self, @selector(toggleMixer:), master, [master[@"muteL"] boolValue] && [master[@"muteR"] boolValue]).enabled = on;
    }
}
- (void)addMixerAndOutputsTo:(NSMenu *)m rate:(int)rate {
    MXDeviceModel *d = _owner.deviceModel;
    BOOL spdif = [self setting:@"opticalPortBMode"] != 0, mixer = NO; NSMutableArray *outs = [NSMutableArray array];
    void (^out)(NSString *, int) = ^(NSString *name, int pair) { [outs addObject:@[name, @(pair)]]; };
    for (int i = 0; i < 4; i++) out([NSString stringWithFormat:@"Analog %d/%d", 2 * i + 1, 2 * i + 2], 1 + i);
    out(@"S/PDIF Coax", 13); if (spdif) out(@"S/PDIF Port B", 14);
    int adat = rate <= 48000 ? 4 : rate <= 96000 ? 2 : 1;
    for (int p = 0; p < (spdif ? 1 : 2); p++) for (int i = 0; i < adat; i++) out([NSString stringWithFormat:@"ADAT %@ %d/%d", p ? @"B" : @"A", 2 * i + 1, 2 * i + 2], 5 + 4 * p + i);
    for (NSArray *o in outs) for (int c = 2 * [o[1] intValue] - 1, e = c + 1; c <= e; c++) if (([d sourceIn:MXRouteOutputs channel:c] + 1) / 2 == MixerOut) mixer = YES;
    NSMutableDictionary *master = [d.persistent.content valueForKey:@"masterMixPair"]; NSMenuItem *fader = [NSMenuItem new];
    fader.view = [[MXMenuFader alloc] initWithTitle:@"Mixer Out" pair:master note:mixer ? nil : @"not on any output"]; [m addItem:fader];
    NSMenuItem *mute = Add(m, @"Mute Mixer Out", self, @selector(toggleMixer:), master, [master[@"muteL"] boolValue] && [master[@"muteR"] boolValue]); mute.enabled = mixer;
    NSMenu *routes = Sub(m, @"Output Sources");
    for (NSArray *o in outs) {
        BOOL custom = [d outputPairIsCustom:[o[1] intValue]]; int now = custom ? -1 : [self setting:[NSString stringWithFormat:@"outputRoutingPair%@", o[1]]]; NSMenu *s = [d sourcesMenuWithTarget:self action:@selector(route:)]; NSString *source = custom ? @"Custom" : [s itemWithTag:now].title;
        for (NSMenuItem *i in s.itemArray) { i.representedObject = o[1]; i.state = i.tag == now && !i.isSeparatorItem; }
        [routes addItemWithTitle:[NSString stringWithFormat:@"%@:  %@%@", o[0], source, custom || [d isValidMixPointPair:now] ? @"" : @" (off)"] action:NULL keyEquivalent:@""].submenu = s;
    }
}

- (void)menuNeedsUpdate:(NSMenu *)m {
    for (NSMenuItem *i in m.itemArray) if (i.submenu) i.submenu = nil;   /* the presets' menu is used again, and may hang in one place only */
    [m removeAllItems]; MXDeviceModel *d = _owner.deviceModel; Add(m, @"Open Panel", self, @selector(openPanel:), nil, NO);
    if (d) {
        BOOL six = d.model == PF610; if (six) for (int i = 0; i < PF610Mixers; i++) Add(m, [d mixer:i][@"generalSettings"][@"monitorName"], self, @selector(openPanel:), PFMixerName(i), NO).indentationLevel = 1;
        for (NSString *tab in six ? @[@"Settings"] : @[@"Mixer", @"Router", @"Settings"]) Add(m, tab, self, @selector(openPanel:), tab, NO).indentationLevel = 1;
        [m addItem:NSMenuItem.separatorItem]; [d validateMixPoints];
        Add(m, @"Mute All Outputs", self, @selector(toggle:), PFMuteKey, [self setting:PFMuteKey] != 0);
        int rate = [self setting:@"sampleRate"]; if (d.model == PF610) [self addMixersTo:m]; else [self addMixerAndOutputsTo:m rate:rate];
        if (_owner.presetsMenu) [m addItemWithTitle:@"Presets" action:NULL keyEquivalent:@""].submenu = _owner.presetsMenu;
        [m addItem:NSMenuItem.separatorItem]; NSDictionary *clock = [d valueForKey:@"clock"]; NSMenu *sync = Sub(m, @"Sync Source"), *rates = Sub(m, @"Sample Rate"); BOOL internal = [self setting:@"syncSource"] == ClockInternal;
        for (NSDictionary *c in clock[@"clockSources"]) Add(sync, c[@"name"], self, @selector(sync:), c[@"ID"], [c[@"ID"] intValue] == [self setting:@"syncSource"]);
        for (NSNumber *r in clock[@"availableSampleRates"]) Add(rates, [[NSValueTransformer valueTransformerForName:@"DisplayNameForSampleRate"] transformedValue:r], self, @selector(rate:), r, r.intValue == rate).enabled = internal;
        if (!internal) { [rates addItem:NSMenuItem.separatorItem]; Add(rates, @"Set by the external clock", nil, NULL, nil, NO); }
    }
    Add(m, @"Audio MIDI Setup", self, @selector(openAudioMIDISetup), nil, NO); [m addItem:NSMenuItem.separatorItem];
    BOOL one = d.model == PF610, better = MXPrefs.enhanced && !one; NSMenu *style = Sub(m, @"Panel Style"); Add(style, @"Original", self, @selector(style:), @NO, !better).enabled = !one; Add(style, @"Enhanced", self, @selector(style:), @YES, better).enabled = !one;      /* the 610 has the original's look only */
    NSMenu *show = Sub(m, @"Show Panel In"); Add(show, @"Dock", self, @selector(toggleDock), nil, MXPrefs.showInDock); Add(show, @"Menu Bar", self, @selector(toggleMenuBar), nil, MXPrefs.showInMenuBar);
    Add(m, @"Launch at Login", self, @selector(toggleLogin), nil, MXPrefs.launchAtLogin); [m addItem:NSMenuItem.separatorItem];
    NSString *line; NSDictionary *s = self.state;
    if (!d || !_owner.connected) line = @"No interface connected";
    else if (!MXAgentIsRunning()) line = @"The ProFire Agent is not running: changes wait";
    else line = [NSString stringWithFormat:@"%@  \u00b7  %@%@", d.displayName, self.rateText, !s ? @"" : ![s[@"loaded"] boolValue] ? @"  \u00b7  loading" : [s[@"locked"] boolValue] ? @"  \u00b7  locked" : @"  \u00b7  not locked"];
    Add(m, line, nil, NULL, nil, NO); Add(m, @"Quit OA DICE MAFW", NSApp, @selector(terminate:), nil, NO);
}

- (void)openPanel:(NSMenuItem *)i { [_owner openPanelAtTab:i.representedObject]; }
- (void)toggle:(NSMenuItem *)i { [self set:i.representedObject to:@(![self setting:i.representedObject])]; }
- (void)toggleMixer:(NSMenuItem *)i { NSMutableDictionary *p = i.representedObject; BOOL on = !([p[@"muteL"] boolValue] && [p[@"muteR"] boolValue]); [p setValue:@(on) forKey:@"muteL"]; [p setValue:@(on) forKey:@"muteR"]; }
- (void)route:(NSMenuItem *)i { [_owner.deviceModel setSourcePair:(int)i.tag ofOutputPair:[i.representedObject intValue]]; [self refresh]; }
- (void)style:(NSMenuItem *)i { MXPrefs.enhanced = [i.representedObject boolValue]; }
- (void)sync:(NSMenuItem *)i { [self set:@"syncSource" to:i.representedObject]; }
- (void)rate:(NSMenuItem *)i { [self set:@"sampleRate" to:i.representedObject]; }
- (void)openAudioMIDISetup { NSURL *u = [NSWorkspace.sharedWorkspace URLForApplicationWithBundleIdentifier:@"com.apple.audio.AudioMIDISetup"]; if (u) [NSWorkspace.sharedWorkspace openURL:u]; else NSBeep(); }
- (void)toggleDock { MXPrefs.showInDock = !MXPrefs.showInDock; [_owner presentationChanged]; }
- (void)toggleMenuBar { MXPrefs.showInMenuBar = !MXPrefs.showInMenuBar; [_owner presentationChanged]; }
- (void)toggleLogin { MXPrefs.launchAtLogin = !MXPrefs.launchAtLogin; }
@end

#pragma mark Test

@interface MXTestOwner : NSObject <MXStatusOwner> @property (nonatomic, strong) MXDeviceModel *deviceModel; @property (nonatomic) BOOL connected; @property (nonatomic, copy) NSString *tab; @property (nonatomic, strong) NSMenu *presetsMenu; @end
@implementation MXTestOwner
- (void)openPanelAtTab:(NSString *)t { _tab = t; }
- (void)presentationChanged {}
@end
static void Print(NSMenu *m, int depth) {
    for (NSMenuItem *i in m.itemArray) {
        if (i.isSeparatorItem) { printf("%*s--\n", depth * 2, ""); continue; }
        printf("%*s%s%s%s\n", depth * 2, "", i.state ? "\u2713 " : "", i.view ? "[Mixer Out fader]" : i.title.UTF8String, i.enabled ? "" : "  (gray)"); if (i.submenu && depth < 1) Print(i.submenu, depth + 1);
    }
}
int MXTestStatus(MXPanelWindowController *w, NSString *iconFile) {
    __block int n = 0, bad = 0; void (^is)(const char *, BOOL) = ^(const char *what, BOOL ok) { n++; if (!ok) { bad++; printf("WRONG %s\n", what); } };
    MXTestOwner *o = [MXTestOwner new]; o.deviceModel = w.deviceModel; o.connected = YES; MXStatusMenu *s = [MXStatusMenu new]; s.owner = o; NSMenu *m = s.menu; NSMutableDictionary *g = s.general, *master = [o.deviceModel.persistent.content valueForKey:@"masterMixPair"];
    void (^pick)(NSMenu *, NSString *) = ^(NSMenu *in, NSString *t) { [in performActionForItemAtIndex:[in indexOfItemWithTitle:t]]; [s menuNeedsUpdate:m]; };
    NSMenu *(^sub)(NSMenu *, NSString *) = ^NSMenu *(NSMenu *in, NSString *t) { for (NSMenuItem *i in in.itemArray) if ([i.title hasPrefix:t]) return i.submenu; return nil; };
    [g setValue:@12 forKey:@"syncSource"]; [g setValue:@44100 forKey:@"sampleRate"]; [g setValue:@0 forKey:@"opticalPortBMode"]; for (int i = 1; i <= 14; i++) [g setValue:@(14 + MIN(i, 13)) forKey:[NSString stringWithFormat:@"outputRoutingPair%d", i]];
    o.presetsMenu = [NSMenu new]; [s menuNeedsUpdate:m]; [s menuNeedsUpdate:m]; is("the presets hang in it", [m itemWithTitle:@"Presets"].submenu == o.presetsMenu); Print(m, 0);
    pick(m, @"Router"); is("opens the Router tab", [o.tab isEqual:@"Router"]); pick(m, @"Mute All Outputs"); is("mute", [g[PFMuteKey] intValue] == 1 && [m itemWithTitle:@"Mute All Outputs"].state == 1); pick(m, @"Mute All Outputs"); is("and back", [g[PFMuteKey] intValue] == 0);
    is("13 outputs", sub(m, @"Output Sources").numberOfItems == 13); is("the mixer is on no output", ![m itemWithTitle:@"Mute Mixer Out"].enabled);
    pick(sub(sub(m, @"Output Sources"), @"Analog 1/2"), @"Mixer Out"); is("routes the mixer to analog 1/2", [g[@"outputRoutingPair1"] intValue] == 35); is("then its mute works", [m itemWithTitle:@"Mute Mixer Out"].enabled); pick(m, @"Mute Mixer Out"); is("both sides", [master[@"muteL"] boolValue] && [master[@"muteR"] boolValue]); pick(m, @"Mute Mixer Out");
    BOOL was = MXPrefs.enhanced; pick(sub(m, @"Panel Style"), @"Enhanced"); is("panel style: enhanced", MXPrefs.enhanced && [sub(m, @"Panel Style") itemWithTitle:@"Enhanced"].state == 1); pick(sub(m, @"Panel Style"), @"Original"); is("and original", !MXPrefs.enhanced); MXPrefs.enhanced = was;
    [o.deviceModel setSource:29 in:MXRouteOutputs channel:3]; [o.deviceModel setSource:29 in:MXRouteOutputs channel:4]; [s menuNeedsUpdate:m]; is("a mono route is called custom", [sub(m, @"Output Sources") indexOfItemWithTitle:@"Analog 3/4:  Custom"] >= 0); pick(sub(sub(m, @"Output Sources"), @"Analog 3/4"), @"Mixer Out"); is("a pair takes its place", ![o.deviceModel outputPairIsCustom:2] && [o.deviceModel sourceIn:MXRouteOutputs channel:4] == 70);
    [master setValue:@-10 forKey:@"levelL"]; [master setValue:@-16 forKey:@"levelR"]; [s menuNeedsUpdate:m]; NSSlider *f = nil; for (NSMenuItem *i in m.itemArray) if (i.view) f = ((MXMenuFader *)i.view).slider;
    double at = f.doubleValue; [f sendAction:f.action to:f.target]; is("the fader shows the louder side", fabs([master[@"levelL"] doubleValue] + 10) < 0.01); f.doubleValue = at / 2; [f sendAction:f.action to:f.target];
    is("and keeps the difference", [master[@"levelL"] doubleValue] < -11 && fabs([master[@"levelL"] doubleValue] - [master[@"levelR"] doubleValue] - 6) < 0.01); f.doubleValue = 1; [f sendAction:f.action to:f.target]; is("0 dB at the top", [master[@"levelL"] doubleValue] == 0);
    pick(sub(m, @"Sample Rate"), @"96 kHz"); is("sample rate", [g[@"sampleRate"] intValue] == 96000); is("9 outputs at 96", sub(m, @"Output Sources").numberOfItems == 9); pick(sub(m, @"Sync Source"), @"WordClock"); is("sync source", [g[@"syncSource"] intValue] == 7); is("no rate to choose then", ![sub(m, @"Sample Rate") itemAtIndex:0].enabled);
    [g setValue:@1 forKey:@"opticalPortBMode"]; [s menuNeedsUpdate:m]; is("port B as S/PDIF", sub(sub(m, @"Output Sources"), @"S/PDIF Port B") && !sub(sub(m, @"Output Sources"), @"ADAT B")); o.connected = NO; [s menuNeedsUpdate:m]; is("says when none is connected", [m itemWithTitle:@"No interface connected"] != nil);
    if (iconFile) {                                                   /* the four icons, eight times their size, on white and on black */
        NSBitmapImageRep *b = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:640 pixelsHigh:160 bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
        [NSGraphicsContext saveGraphicsState]; NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:b]; [NSColor.whiteColor set]; NSRectFill(NSMakeRect(0, 0, 640, 160));
        for (int i = 0; i < 4; i++) { NSImage *im = [MXStatusMenu iconMuted:i & 1 unlocked:i >> 1]; [im drawInRect:NSMakeRect(8 + i * 160, 8, 144, 144)]; [im drawInRect:NSMakeRect(i * 160, 140, 18, 18)]; }
        [NSGraphicsContext restoreGraphicsState]; [[b representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:iconFile atomically:YES];
    }
    printf("status menu: %d checks, %d wrong\n", n, bad); return bad != 0;
}
