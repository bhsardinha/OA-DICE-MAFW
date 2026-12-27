#import "Window.h"
#import "Links.h"
#import "Updates.h"
#import "Matrix.h"
#import "MatrixFiles.h"
#import "Status.h"
#import "../agent/ProFireModel.h"
#import <sys/sysctl.h>
#import <IOKit/kext/KextManager.h>

@interface MXDisplayNameForSampleRateTransformer : NSValueTransformer @end
@implementation MXDisplayNameForSampleRateTransformer
+ (Class)transformedValueClass { return NSString.class; }
+ (BOOL)allowsReverseTransformation { return YES; }
+ (void)load { @autoreleasepool { [NSValueTransformer setValueTransformer:[self new] forName:@"DisplayNameForSampleRate"]; } }
- (id)each:(id)v with:(id (^)(id))f {
    if (![v isKindOfClass:NSArray.class]) return v ? f(v) : nil;
    NSMutableArray *a = [NSMutableArray array]; for (id x in v) [a addObject:f(x)]; return a;
}
- (id)transformedValue:(id)v {
    return [self each:v with:^id(id x) { int r = [x intValue]; return r % 1000 < 100 ? [NSString stringWithFormat:@"%d kHz", r / 1000] : [NSString stringWithFormat:@"%d.%d kHz", r / 1000, r % 1000 / 100]; }];
}
- (id)reverseTransformedValue:(id)v { return [self each:v with:^id(id x) { return @((int)lround([x doubleValue] * 10) * 100); }]; }
@end

#pragma mark Tabs

@implementation MXTabItemController { NSSize _ideal; }
- (void)awakeFromNib { [super awakeFromNib]; if (!_ideal.width) _ideal = fRootView.frame.size; }   /* runs again for every nib the tab loads */
- (NSString *)labelString { return @"Unknown"; }
- (NSString *)tabKey { return self.labelString; }
- (NSTabViewItem *)makeTab { NSTabViewItem *i = [[NSTabViewItem alloc] initWithIdentifier:self]; i.label = self.labelString; return i; }
- (NSSize)idealSize { return _ideal; }
- (NSView *)rootView { return fRootView; }
- (MXDeviceModel *)device { return deviceDescription; }
- (void)setDevice:(MXDeviceModel *)d { deviceDescription = d; fDeviceSettings.content = [d.persistent valueForKeyPath:@"selection.generalSettings"]; }
- (int)setting:(NSString *)key { id v = [fDeviceSettings valueForKeyPath:[@"selection." stringByAppendingString:key]]; return [v respondsToSelector:@selector(intValue)] ? [v intValue] : 0; }
- (void)observeSettings:(NSArray<NSString *> *)keys context:(NSString *)context {
    for (NSString *k in keys) [fDeviceSettings addObserver:self forKeyPath:[@"selection." stringByAppendingString:k] options:0 context:(void *)context];
}
- (void)refresh:(NSArray<NSString *> *)keys { for (NSString *k in keys) { [self willChangeValueForKey:k]; [self didChangeValueForKey:k]; } }
@end

static NSString *const RateContext = @"rate", *const SourceContext = @"source", *const PortBContext = @"port B", *const StandaloneContext = @"standalone", *const KnobContext = @"knob", *const ReturnsContext = @"returns", *const RoutingContext = @"routing";
enum { ClockSPDIF = 0, ClockADATA = 5, ClockADATB = 6, ClockWord = 7, ClockInternal = 12 };

@interface MXHardwareSettingsController : MXTabItemController @end
@implementation MXHardwareSettingsController {
    IBOutlet NSObjectController *fDeviceConstants;
    IBOutlet NSButton *fMasterVolumeControl12, *fMasterVolumeControl34, *fMasterVolumeControl56, *fMasterVolumeControl78;
    IBOutlet MXMenuButton *fOpticalPortBModeMenuButton, *fSampleRateMenuButton, *fStandaloneConverterModeMenuButton, *fStandaloneOpticalPortBModeMenuButton, *fStandaloneSyncSourceMenuButton, *fSyncSourceMenuButton;
}
- (NSString *)labelString { return @"Settings"; }
- (void)setDevice:(MXDeviceModel *)d {
    [super setDevice:d];
    [self observeSettings:@[@"sampleRate"] context:RateContext]; [self observeSettings:@[@"syncSource"] context:SourceContext]; [self observeSettings:@[@"opticalPortBMode"] context:PortBContext];
    [self observeSettings:@[@"standaloneOpticalPortBMode", @"standaloneSampleRate", @"standaloneSyncSource", @"standaloneSMUXMode"] context:StandaloneContext];
    [self observeSettings:@[@"masterVolumeKnobAnalogOut1_2", @"masterVolumeKnobAnalogOut3_4", @"masterVolumeKnobAnalogOut5_6", @"masterVolumeKnobAnalogOut7_8"] context:KnobContext];
    [self refresh:@[@"syncSourceIsADAT", @"standaloneSampleRatesVisible", @"standaloneADATModesVisible"]]; [self showKnob];
}
- (void)showKnob {
    fMasterVolumeControl12.state = [self setting:@"masterVolumeKnobAnalogOut1_2"]; fMasterVolumeControl34.state = [self setting:@"masterVolumeKnobAnalogOut3_4"];
    fMasterVolumeControl56.state = [self setting:@"masterVolumeKnobAnalogOut5_6"]; fMasterVolumeControl78.state = [self setting:@"masterVolumeKnobAnalogOut7_8"];
}
- (IBAction)masterVolumeCheckboxClicked:(id)sender { [NSApp sendAction:@selector(masterVolumeControlClicked:) to:nil from:sender]; [self showKnob]; }

- (int)standaloneSampleRate {
    if ([self setting:@"standaloneSyncSource"] == ClockInternal) return [self setting:@"standaloneSampleRate"];
    int m = [self setting:@"standaloneSMUXMode"]; return m == 0 ? 88200 : m == 1 ? 96000 : m == 2 ? 192000 : 0;
}
- (BOOL)standaloneSampleRatesVisible { return [self setting:@"standaloneSyncSource"] == ClockInternal; }
- (BOOL)autoStandaloneRate { int s = [self setting:@"standaloneSyncSource"]; return s == ClockWord || s == ClockSPDIF; }
- (BOOL)standaloneADATModesVisible { int s = [self setting:@"standaloneSyncSource"]; return s == ClockADATA || (s == ClockADATB && [self setting:@"standaloneOpticalPortBMode"] == 0); }
- (BOOL)standalonePortBEnablesSPDIF { int r = [self standaloneSampleRate]; return r == 32000 || r == 44100 || r == 48000 || r == 88200 || r == 96000 || [self autoStandaloneRate]; }
- (BOOL)standalonePortBEnablesADAT { int r = [self standaloneSampleRate]; return r == 88200 || r == 96000 || r == 176400 || r == 192000 || [self autoStandaloneRate]; }
- (BOOL)syncSourceIsADAT { int s = [self setting:@"syncSource"]; return s == ClockADATA || (s == ClockADATB && [self setting:@"opticalPortBMode"] == 0); }
- (BOOL)sampleRateMenuEnabled { return [self setting:@"syncSource"] == ClockInternal; }
- (void)adjustOpticalPortBSetting {                                  /* leave a mode this rate does not allow */
    int m = [self setting:@"standaloneOpticalPortBMode"]; NSString *k = @"selection.standaloneOpticalPortBMode";
    if (m == 1 && ![self standalonePortBEnablesSPDIF]) [fDeviceSettings setValue:@0 forKeyPath:k];
    if (m == 0 && ![self standalonePortBEnablesADAT]) [fDeviceSettings setValue:@1 forKeyPath:k];
    fStandaloneOpticalPortBModeMenuButton.needsDisplay = YES;
}
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    NSString *what = (__bridge NSString *)x;
    if (what == StandaloneContext) {
        [self refresh:@[@"standaloneSampleRatesVisible", @"standaloneADATModesVisible", @"standalonePortBEnablesADAT", @"standalonePortBEnablesSPDIF"]];
        [self performSelector:@selector(adjustOpticalPortBSetting) withObject:nil afterDelay:0];
    } else if (what == SourceContext) { [self refresh:@[@"sampleRateMenuEnabled", @"syncSourceIsADAT"]]; fSyncSourceMenuButton.needsDisplay = YES; }
    else if (what == PortBContext) { [self refresh:@[@"syncSourceIsADAT"]]; fOpticalPortBModeMenuButton.needsDisplay = YES; }
    else if (what == RateContext) fSampleRateMenuButton.needsDisplay = YES;
    else if (what == KnobContext) [self showKnob];
}
@end

/* The 610's: fewer clocks, no optical ports, and the two mixers that work above 96 kHz. */
@interface MX610HardwareSettingsController : MXHardwareSettingsController @end
@implementation MX610HardwareSettingsController { IBOutlet MXMenuButton *fActiveMixer1Button, *fActiveMixer2Button; }
static NSString *const MixersContext = @"mixers";
- (void)setDevice:(MXDeviceModel *)d {
    [super setDevice:d]; [self observeSettings:@[@"activeMixerAt192kHz1", @"activeMixerAt192kHz2"] context:MixersContext];
    for (int i = 0; i < PF610Mixers; i++) [[d mixer:i][@"generalSettings"] addObserver:self forKeyPath:@"monitorName" options:0 context:(void *)MixersContext];
    [self resetMenus]; [self refresh:@[@"sampleRateMenuEnabled", @"standaloneSampleRateMenuEnabled", @"activeMixerMenuEnabled"]];
}
- (void)adjustOpticalPortBSetting {}                                 /* it has none, and nothing about one may get into its settings */
- (BOOL)standaloneSampleRateMenuEnabled { return self.standaloneSampleRatesVisible; }
- (BOOL)activeMixerMenuEnabled { return [self setting:@"sampleRate"] > 96000; }
- (void)resetMenus {                                                 /* the mixer chosen in one cannot be chosen in the other */
    int one = [self setting:@"activeMixerAt192kHz1"], two = [self setting:@"activeMixerAt192kHz2"]; NSArray *b = @[fActiveMixer1Button, fActiveMixer2Button];
    for (int k = 0; k < 2; k++) { NSMenu *m = [b[k] menu]; m.autoenablesItems = NO; for (int i = 0; i < PF610Mixers && i < m.numberOfItems; i++) { NSMenuItem *t = [m itemAtIndex:i]; t.title = [self.device mixer:i][@"generalSettings"][@"monitorName"] ?: @""; t.enabled = i != (k ? one : two); } [b[k] setNeedsDisplay:YES]; }
}
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    NSString *what = (__bridge NSString *)x; if (what == MixersContext) { [self resetMenus]; return; }
    [super observeValueForKeyPath:p ofObject:o change:c context:x];
    if (what == RateContext) [self refresh:@[@"activeMixerMenuEnabled"]]; if (what == StandaloneContext) [self refresh:@[@"standaloneSampleRateMenuEnabled"]];
}
@end

@interface MXRouterController : MXTabItemController @end
@implementation MXRouterController {
    IBOutlet MXMenuButton *fAnalogOut12PopUpButton, *fAnalogOut34PopUpButton, *fAnalogOut56PopUpButton, *fAnalogOut78PopUpButton;
    IBOutlet MXMenuButton *fADATOutA12PopUpButton, *fADATOutA34PopUpButton, *fADATOutA56PopUpButton, *fADATOutA78PopUpButton;
    IBOutlet MXMenuButton *fADATOutB12PopUpButton, *fADATOutB34PopUpButton, *fADATOutB56PopUpButton, *fADATOutB78PopUpButton, *fSPDIFCoaxPopUpButton, *fSPDIFPortBPopUpButton;
    IBOutlet NSTextField *fADATOutB12Label, *fADATOutB34Label, *fADATOutB56Label, *fADATOutB78Label, *fADATOutB34Subtext, *fADATOutB56Subtext, *fADATOutB78Subtext, *fSPDIFPortBLabel;
    IBOutlet NSButton *fActiveInputAnalog, *fActiveInputSPDIF, *fActiveInputOpticalA, *fActiveInputOpticalB;
    IBOutlet MXChannelReorderingView *fChannelReorderingView;
    NSMapTable<NSMenu *, MXMenuButton *> *_buttonOfMenu;
    MXDropButton *_drop; MXMatrixMenu *_files; MXRouteMatrix *_matrix; MXSegments *_views, *_sides; NSTextField *_route, *_orderTitle; NSMapTable<NSView *, NSValue *> *_places;      /* Enhanced; where the nib had things */
}
- (NSString *)labelString { return @"Router"; }
- (void)setDevice:(MXDeviceModel *)d {
    [super setDevice:d];
    [fChannelReorderingView setBlockDescriptions:[d valueForKey:@"reorderableChannelBlocks"]];
    [fChannelReorderingView bind:@"portOrder" toObject:d.persistent withKeyPath:@"selection.generalSettings.inputChannelOrdering" options:nil];
    [self observeSettings:@[@"opticalPortBMode"] context:PortBContext]; [self observeSettings:@[@"activeSoftwareReturns"] context:ReturnsContext];
    [self observeSettings:@[@"sampleRate", @"activeInputsAnalog", @"activeInputsCoaxSPDIF", @"activeInputsOpticalPortA", @"activeInputsOpticalPortB"] context:RateContext];
    NSMutableArray *pairs = [NSMutableArray array]; for (int i = 1; i <= 14; i++) [pairs addObject:[NSString stringWithFormat:@"outputRoutingPair%d", i]];
    [self observeSettings:[pairs arrayByAddingObjectsFromArray:PFMonoDefaults().allKeys] context:RoutingContext];             /* the status menu and the settings file change them too */
    [self prepareEnhanced]; [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(showStyle) name:MXPanelStyleChanged object:nil];
    [self adjustForOpticalPortBMode]; [self adjustForSampleRateChange];
}
/* Which output pair a menu belongs to: the nib binds it to outputRoutingPairN. */
static int PairOf(MXMenuButton *b) { return [[[b infoForBinding:NSSelectedTagBinding][NSObservedKeyPathKey] componentsSeparatedByString:@"Pair"].lastObject intValue]; }
- (void)mark:(MXMenuButton *)b { BOOL custom = [deviceDescription outputPairIsCustom:PairOf(b)]; b.instead = custom ? @"Custom" : nil; b.selectionIsInvalid = !custom && ![deviceDescription isValidMixPointPair:b.selectedItem.tag]; }
- (void)markInvalidMenus {
    for (MXMenuButton *b in _buttonOfMenu.objectEnumerator) [self mark:b];
    _orderTitle.attributedStringValue = [!MXPrefs.enhanced && deviceDescription.hasCustomInputs ? @"Input Channel Order (custom inputs)" : @"Input Channel Order" themeSectionHeaderAttributedString];
}

/* The Enhanced router takes the place of the output menus; the nib's boxes for the ports, the returns and the channel order stay, laid out anew. */
static NSRect Zoomed(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { return NSMakeRect(MXZ(x), MXZ(y), MXZ(x + w) - MXZ(x), MXZ(y + h) - MXZ(y)); }
- (void)prepareEnhanced {
    NSView *ports = fActiveInputAnalog.superview, *order = fChannelReorderingView.superview; _places = [NSMapTable strongToStrongObjectsMapTable];
    for (NSView *v in [@[ports, order] arrayByAddingObjectsFromArray:[ports.subviews arrayByAddingObjectsFromArray:order.subviews]]) [_places setObject:[NSValue valueWithRect:v.frame] forKey:v];
    for (NSView *v in fRootView.subviews) if (v != ports && v != order && [v isKindOfClass:NSClassFromString(@"MXElementGroupBox")]) [_places setObject:[NSValue valueWithRect:v.frame] forKey:v];
    for (NSView *v in order.subviews) if ([v isKindOfClass:NSTextField.class]) _orderTitle = (NSTextField *)v;
    _matrix = [[MXRouteMatrix alloc] initWithFrame:NSZeroRect]; _views = [[MXSegments alloc] initWithTitles:@[@"Outputs", @"DAW Inputs", @"Mixer Inputs"] widths:@[@96, @108, @116] origin:NSMakePoint(28, 588)]; _sides = [[MXSegments alloc] initWithTitles:@[@"Mono", @"Stereo"] widths:@[@66, @72] origin:NSMakePoint(372, 588)];
    _route = [NSTextField labelWithString:@""]; _route.frame = Zoomed(520, 590, 341, 18); __weak typeof(self) me = self; __weak NSTextField *route = _route; MXRouteMatrix *table = _matrix;
    _matrix.says = ^(NSString *s) { NSMutableAttributedString *t = [[s ?: @"" themeControlTitleAttributedString] mutableCopy]; NSMutableParagraphStyle *p = [NSMutableParagraphStyle new]; p.alignment = NSTextAlignmentRight; p.lineBreakMode = NSLineBreakByTruncatingTail; [t addAttribute:NSParagraphStyleAttributeName value:p range:NSMakeRange(0, t.length)]; route.attributedStringValue = t; };
    __weak MXRouteMatrix *m = table; _views.picked = ^(NSInteger i) { m.view = (MXRouteView)i; [me showStyle]; }; _sides.picked = ^(NSInteger i) { m.stereo = i == 1; };
    _drop = [[MXDropButton alloc] initWithFrame:Zoomed(869, 588, 48, 23)]; _drop.toolTip = @"Save, load and reset the matrices"; _files = [[MXMatrixMenu alloc] initWithDevice:deviceDescription view:^{ return m.view; }]; _drop.menu = _files.menu;
    for (NSView *v in @[_matrix, _views, _sides, _route, _drop]) { v.hidden = YES; [fRootView addSubview:v]; } _matrix.device = deviceDescription;
}
- (void)showStyle {
    BOOL on = MXPrefs.enhanced, inputs = _matrix.view == MXRouteInputs; NSView *ports = fActiveInputAnalog.superview, *order = fChannelReorderingView.superview; NSArray *ours = @[_matrix, _views, _sides, _route, _drop];
    for (NSView *v in _places) v.frame = [_places objectForKey:v].rectValue;
    for (NSView *v in fRootView.subviews) v.hidden = [ours containsObject:v] ? !on : [_places objectForKey:v] ? NO : on;
    if (on) {
        ports.frame = Zoomed(28, 9, 683, 60); int i = 0; for (NSView *b in @[fActiveInputAnalog, fActiveInputOpticalA, fActiveInputOpticalB, fActiveInputSPDIF]) b.frame = Zoomed(14 + 164 * i++, 7, 164, 26);
        for (NSView *v in fRootView.subviews) if ([_places objectForKey:v] && v != ports && v != order) v.frame = Zoomed(721, 9, 196, 60);
        for (NSView *v in ports.subviews) if ([v isKindOfClass:NSTextField.class]) [v setFrameOrigin:NSMakePoint(MXZ(14), MXZ(60) - v.frame.size.height - MXZ(4))];
        order.hidden = !inputs; order.frame = Zoomed(28, 79, 889, 60); [_orderTitle setFrameOrigin:NSMakePoint(MXZ(14), MXZ(60) - _orderTitle.frame.size.height - MXZ(4))]; fChannelReorderingView.frame = Zoomed(188, 0, 696, 60);
        _matrix.frame = Zoomed(28, inputs ? 149 : 79, 889, inputs ? 429 : 499);
    } else [self showPortB];
    fChannelReorderingView.compact = on; [self markInvalidMenus]; fRootView.needsDisplay = YES;
}
- (void)resetMenus {
    [deviceDescription validateMixPoints]; NSMenu *menu = [deviceDescription sourcesMenuWithTarget:self action:@selector(adjustMenuButtonValidity:)]; _buttonOfMenu = [NSMapTable strongToStrongObjectsMapTable];
    for (MXMenuButton *b in @[fAnalogOut12PopUpButton, fAnalogOut34PopUpButton, fAnalogOut56PopUpButton, fAnalogOut78PopUpButton, fADATOutA12PopUpButton, fADATOutA34PopUpButton, fADATOutA56PopUpButton,
         fADATOutA78PopUpButton, fADATOutB12PopUpButton, fADATOutB34PopUpButton, fADATOutB56PopUpButton, fADATOutB78PopUpButton, fSPDIFCoaxPopUpButton, fSPDIFPortBPopUpButton]) {
        b.menu = [menu copy]; [_buttonOfMenu setObject:b forKey:b.menu]; [self mark:b];
    }
}
- (IBAction)adjustMenuButtonValidity:(NSMenuItem *)i {                /* also when chosen with the keyboard, which never gets to mouseDown: */
    MXMenuButton *b = [_buttonOfMenu objectForKey:i.menu]; [b selectItem:i]; [b storeSelection]; [deviceDescription setSourcePair:(int)i.tag ofOutputPair:PairOf(b)]; [self mark:b];
}
- (BOOL)enableADAT34 { return [self setting:@"sampleRate"] < 96001; }
- (BOOL)enableADAT5678 { return [self setting:@"sampleRate"] < 48001; }
- (NSAttributedString *)subtextForADATPopUp34 { return [[self enableADAT34] ? @"" : @"not available above 96 kHz" themeInertSmallControlTextAttributedString]; }
- (NSAttributedString *)subtextForADATPopUp5678 { return [[self enableADAT5678] ? @"" : @"not available above 48 kHz" themeInertSmallControlTextAttributedString]; }
- (void)adjustForOpticalPortBMode { [self showStyle]; [self resetMenus]; [self adjustChannelBlocks]; }
- (void)showPortB {
    BOOL spdif = [self setting:@"opticalPortBMode"] > 0;
    fSPDIFPortBPopUpButton.hidden = fSPDIFPortBLabel.hidden = !spdif;
    for (NSView *v in @[fADATOutB12PopUpButton, fADATOutB34PopUpButton, fADATOutB56PopUpButton, fADATOutB78PopUpButton, fADATOutB12Label, fADATOutB34Label, fADATOutB56Label, fADATOutB78Label,
         fADATOutB34Subtext, fADATOutB56Subtext, fADATOutB78Subtext]) v.hidden = spdif;
}
- (void)adjustForSampleRateChange {
    [self resetMenus]; [self refresh:@[@"subtextForADATPopUp5678", @"subtextForADATPopUp34", @"enableADAT34", @"enableADAT5678"]];
    NSArray<NSButton *> *all = @[fActiveInputAnalog, fActiveInputSPDIF, fActiveInputOpticalA, fActiveInputOpticalB]; int on = 0;
    for (NSButton *b in all) on += b.state == 1;
    for (NSButton *b in all) b.enabled = !(on == 1 && b.state == 1);  /* the last one cannot be switched off */
    [self adjustChannelBlocks];
}
- (void)adjustChannelBlocks {
    int rate = [self setting:@"sampleRate"], adat = rate < 48001 ? 8 : rate < 96001 ? 4 : 2; BOOL spdif = [self setting:@"opticalPortBMode"] != 0;
    [fChannelReorderingView setChannelCount:fActiveInputAnalog.state ? 8 : 0 forPortIndex:0];
    [fChannelReorderingView setChannelCount:fActiveInputSPDIF.state ? 2 : 0 forPortIndex:3];
    [fChannelReorderingView setChannelCount:fActiveInputOpticalA.state ? adat : 0 forPortIndex:1];
    [fChannelReorderingView setChannelCount:fActiveInputOpticalB.state ? spdif ? 2 : adat : 0 forPortIndex:2];
}
- (void)observeValueForKeyPath:(NSString *)p ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    NSString *what = (__bridge NSString *)x;
    if (what == PortBContext) [self adjustForOpticalPortBMode]; else if (what == RateContext) [self adjustForSampleRateChange]; else if (what == ReturnsContext) [self resetMenus];
    else if (what == RoutingContext) { [NSObject cancelPreviousPerformRequestsWithTarget:self selector:@selector(markInvalidMenus) object:nil]; [self performSelector:@selector(markInvalidMenus) withObject:nil afterDelay:0]; }   /* once the menus have the new values */
}
@end

/* M-Audio's banner with our line in its empty band, between the words and the picture of the unit (108 to 140 of its 255 points). Their file stays as it is. */
/* The 610's picture has no room between its words and the unit: there the unit stands 18 points lower, on the same black. */
static NSImage *Banner(NSImage *original, BOOL is610) {
    if (!original) return nil;
    NSSize s = original.size; CGFloat k = s.width / 660;
    return [NSImage imageWithSize:s flipped:NO drawingHandler:^BOOL(NSRect r) {
        [original drawInRect:r fromRect:NSZeroRect operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil];
        if (is610) { CGFloat h = s.height - 110 * k; [NSColor.blackColor set]; NSRectFill(NSMakeRect(0, 0, s.width, h)); [original drawInRect:NSMakeRect(0, 0, s.width, h - 18 * k) fromRect:NSMakeRect(0, 18 * k, s.width, h - 18 * k) operation:NSCompositingOperationSourceOver fraction:1 respectFlipped:YES hints:nil]; }
        NSFont *f = [NSFont fontWithName:@"Avenir-Light" size:15 * k] ?: [NSFont systemFontOfSize:15 * k weight:NSFontWeightLight]; NSMutableParagraphStyle *middle = [NSMutableParagraphStyle new]; middle.alignment = NSTextAlignmentCenter;
        CGFloat base = s.height - (is610 ? 120 : 122) * k - f.capHeight / 2;         /* the capitals stand in the middle of the band; 331 is the middle of the original's words */
        [@"\u2013  OpenAudio Project MOD  \u2013" drawWithRect:NSMakeRect(((is610 ? 343 : 331) - 300) * k, base, 600 * k, 0) options:0 attributes:@{NSFontAttributeName: f, NSForegroundColorAttributeName: NSColor.whiteColor, NSKernAttributeName: @(2.4 * k), NSParagraphStyleAttributeName: middle}];
        return YES;
    }];
}

/* The one in the kernel, not the file on the disk: until a restart they can differ. */
static NSString *DriverVersion(void) {
    NSString *const name = @"com.m-audio.driver.firewire.dice"; NSDictionary *all = CFBridgingRelease(KextManagerCopyLoadedKextInfo((__bridge CFArrayRef)@[name], (__bridge CFArrayRef)@[@"CFBundleVersion"]));
    return all[name][@"CFBundleVersion"];
}
static NSString *AgentVersion(void) {
    NSString *app = @"/Library/Application Support/M-Audio/ProFire Agent.app";
#ifdef MX_TESTS
    app = [NSUserDefaults.standardUserDefaults stringForKey:@"AgentPath"] ?: app;      /* the pictures show the Agent built with this panel */
#endif
    return [NSDictionary dictionaryWithContentsOfFile:[app stringByAppendingString:@"/Contents/Info.plist"]][@"CFBundleShortVersionString"];
}

@interface MXAboutController : MXTabItemController @end
@implementation MXAboutController { IBOutlet NSImageView *fAboutImageView; IBOutlet MXKeyValueTextView *fSupportTextView; IBOutlet NSTextView *fCopyRightTextView; }
- (NSString *)labelString { return @"About"; }
enum { FooterExtra = 14 };                                           /* room for our line under M-Audio's */
- (NSSize)idealSize { NSSize s = super.idealSize; s.height += FooterExtra; return s; }
- (void)awakeFromNib {
    [super awakeFromNib]; NSView *foot = fCopyRightTextView.enclosingScrollView; if (!foot || fRootView.frame.size.height > super.idealSize.height) return;
    fRootView.autoresizesSubviews = NO; [fRootView setFrameSize:self.idealSize]; fRootView.autoresizesSubviews = YES;
    for (NSView *v in fRootView.subviews) { NSRect f = v.frame; if (v == foot) f.size.height += FooterExtra; else f.origin.y += FooterExtra; v.frame = f; }
}
- (void)setDevice:(MXDeviceModel *)d {
    [super setDevice:d]; MXReplaceLinks(fRootView);
    fAboutImageView.imageAlignment = NSImageAlignTopLeft; fAboutImageView.imageScaling = NSImageScaleNone; fAboutImageView.image = Banner(MXThemeImage([d valueForKey:@"aboutGraphicName"]), d.model == PF610);
    fCopyRightTextView.string = [[d valueForKey:@"aboutCopyRightString"] ?: @"" stringByAppendingString:@"\nOpenAudio mod \u00a9 2026 Bernardo Sardinha. Independent; not made, endorsed or supported by M-Audio or inMusic."];
    NSDictionary *os = [NSDictionary dictionaryWithContentsOfFile:@"/System/Library/CoreServices/SystemVersion.plist"]; NSString *unknown = MXLocalized(@"<unknown>");
    uint64_t hz = 0, guid = [[d valueForKey:@"GUID"] unsignedLongLongValue]; size_t n = sizeof hz; sysctlbyname("hw.cpufrequency", &hz, &n, NULL, 0);
    char cpu[128] = ""; n = sizeof cpu; sysctlbyname("machdep.cpu.brand_string", cpu, &n, NULL, 0);
    NSString *brand = @(cpu); for (NSString *w in @[@"(R)", @"(TM)", @"CPU", @"Genuine"]) brand = [brand stringByReplacingOccurrencesOfString:w withString:@" "];
    brand = [brand componentsSeparatedByString:@"@"].firstObject; NSMutableArray *words = [[brand componentsSeparatedByString:@" "] mutableCopy]; [words removeObject:@""];
    void (^row)(NSString *, NSString *) = ^(NSString *k, NSString *v) { [self->fSupportTextView setValue:v forKey:MXLocalized(k)]; };
    row(@"Hardware:", [d.displayName stringByAppendingFormat:@" (%llX)", guid & 0x3fffff]);
    row(@"Firmware:", d.firmwareVersion ?: unknown);
    row(@"Driver:", [NSString stringWithFormat:@"%@  Agent: %@  Panel: %@", DriverVersion() ?: @"off", AgentVersion() ?: @"none", MXOurVersion()]);
    row(@"OS:", os ? [NSString stringWithFormat:@"%@ %@", os[@"ProductName"], os[@"ProductUserVisibleVersion"]] : unknown);
    row(@"CPU:", [NSString stringWithFormat:hz ? @"%@ %.3g GHz" : @"%@", [words componentsJoinedByString:@" "], hz / 1e9]);
    [fSupportTextView tile];
}
- (IBAction)goToSenderTooltipURL:(NSView *)sender { MXOpenLink(sender); }
@end

#pragma mark Window

/* The nibs rely on views clipping what sticks out (RouterView has a leftover title outside its box). Since the macOS 14 SDK that is off by default. */
static void ClipAll(NSView *v) { v.clipsToBounds = YES; for (NSView *s in v.subviews) ClipAll(s); }

void MXPrepareNoDeviceWindow(NSWindow *w) {
    w.restorable = NO; w.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua]; w.backgroundColor = NSColor.elementGroupBoxBackgroundThemeColor;
    NSView *v = w.contentView; NSSize z = v.frame.size; v.autoresizesSubviews = NO; [w setContentSize:NSMakeSize(MXZ(z.width), MXZ(z.height))]; [v setFrameSize:z]; MXZoomTree(v);
    for (NSScrollView *s in v.subviews) if ([s isKindOfClass:NSScrollView.class]) {      /* the text breaks into more lines than it did: room for all of it */
        NSTextView *t = s.documentView; [t.layoutManager ensureLayoutForTextContainer:t.textContainer];
        CGFloat more = ceil([t.layoutManager usedRectForTextContainer:t.textContainer].size.height + 2 * t.textContainerInset.height - s.contentSize.height); if (more <= 0) continue;
        [w setContentSize:NSMakeSize(v.frame.size.width, v.frame.size.height + more)]; [s setFrameSize:NSMakeSize(s.frame.size.width, s.frame.size.height + more)]; [t setFrameSize:s.contentSize];
        for (NSView *o in v.subviews) if ([o isKindOfClass:NSImageView.class]) [o setFrameOrigin:NSMakePoint(o.frame.origin.x, o.frame.origin.y + more)];
    }
    [w center];
}

@implementation MXPanelWindowController {
    IBOutlet NSWindow *fPanelWindow; IBOutlet MXTabView *fTabView; IBOutlet MXTabItemController *fTabViewItemInstance;
    MXDeviceModel *_device; NSMutableArray *_keep; MXTabItemController *_selected; BOOL _awake; NSPoint _anchor; NSRect _placed;
}
- (void)awakeFromNib { [super awakeFromNib]; if (!_awake) {
    _awake = YES; self.window = fPanelWindow;
    /* The whole window is one layer: drawn when something changes, kept and shown by the GPU otherwise. */
    NSView *c = fPanelWindow.contentView; c.wantsLayer = YES; c.canDrawSubviewsIntoLayer = YES; c.layerContentsRedrawPolicy = NSViewLayerContentsRedrawOnSetNeedsDisplay;
    c.autoresizesSubviews = NO; [self layOut];
} }   /* also runs for every tab's nib */
- (void)layOut {                                                      /* the margins are the nib's */
    NSView *c = fPanelWindow.contentView; NSSize s = c.bounds.size;
    fTabView.frame = NSMakeRect(MXZ(5), MXZ(6), s.width - 2 * MXZ(5), s.height - MXZ(13)); c.needsDisplay = YES;
}
- (MXTabView *)tabView { return fTabView; }
- (MXDeviceModel *)deviceModel { return _device; }
- (void)setDeviceModel:(MXDeviceModel *)d {
    _device = d; _keep = [NSMutableArray array]; self.window.title = d.displayName; int mixers = 0;
    for (NSString *name in [d valueForKey:@"controllerNibs"]) {
        fTabViewItemInstance = nil; NSArray *top = nil; NSNib *nib = [[NSNib alloc] initWithNibNamed:name bundle:nil];
        if (![nib instantiateWithOwner:self topLevelObjects:&top] || !fTabViewItemInstance) { NSLog(@"the %@ nib did not load", name); continue; }
        if (![fTabViewItemInstance isKindOfClass:MXTabItemController.class]) { NSLog(@"%@: its controller is not written yet, left out", name); continue; }
        MXTabItemController *c = fTabViewItemInstance; if ([name isEqual:@"610MixerView"]) c.mixerIndex = mixers++; [_keep addObject:top]; [_keep addObject:c];
        /* Laid out once at the original's size, enlarged, then frozen: changing tabs moves no control. */
        NSView *v = [c valueForKey:@"rootView"]; NSSize ideal = c.idealSize; [v setFrameSize:NSMakeSize(ideal.width - 10, ideal.height - 6)]; MXZoomTree(v); c.device = d; ClipAll(v);
        __weak typeof(self) me = self; __weak MXTabItemController *tab = c; c.sizeChanged = ^{ if (tab && tab == me.selected) [me fitWindow]; };
        NSTabViewItem *i = [c makeTab]; i.view = v; [fTabView addTabViewItem:i];
    }
}
/* The tab's own size plus 10 on each side and 43 above. The original counted a 22 point title bar as well; its height has changed since. */
- (void)tabView:(NSTabView *)v didSelectTabViewItem:(NSTabViewItem *)i {
    if (_selected == i.identifier) return;
    if (_selected) self.nextResponder = _selected.nextResponder;
    _selected = i.identifier; _selected.nextResponder = self.nextResponder; self.nextResponder = _selected; [self fitWindow];
}
- (void)selectTab:(NSString *)key { for (NSTabViewItem *i in fTabView.tabViewItems) if ([[i.identifier tabKey] isEqual:key]) { [fTabView selectTabViewItem:i]; return; } }
- (NSString *)selectedTab { return [fTabView.selectedTabViewItem.identifier tabKey]; }
- (MXTabItemController *)selected { return _selected; }
- (void)fitWindow {
    NSSize s = _selected.idealSize; NSRect old = self.window.frame, f = [self.window frameRectForContentRect:NSMakeRect(0, 0, MXZ(s.width - 10) + 2 * MXZ(5) + 2 * MXZ(10), MXZ(s.height - 6) + MXZ(13) + MXZ(33) + MXZ(13))];
    /* The middle of the top edge stays in place. It is remembered until the user moves the window, or rounding would make it creep. */
    if (!NSEqualRects(old, _placed)) _anchor = NSMakePoint(NSMidX(old), NSMaxY(old));
    f.origin = NSMakePoint(round(_anchor.x - f.size.width / 2), _anchor.y - f.size.height);
    NSRect screen = self.window.screen.visibleFrame;                 /* inside the screen if it fits; the title bar always in reach */
    if (screen.size.height) { f.origin.x = MAX(MIN(f.origin.x, NSMaxX(screen) - f.size.width), NSMinX(screen)); f.origin.y = MIN(MAX(f.origin.y, NSMinY(screen)), NSMaxY(screen) - f.size.height); }
    [self.window setFrame:f display:NO]; _placed = self.window.frame; [self layOut];
}

static NSString *const KnobKey[] = {@"1_2", @"3_4", @"5_6", @"7_8"}, *const KnobName[] = {@"1/2", @"3/4", @"5/6", @"7/8"};
- (int)volumeKnobPorts { int m = 0; for (int i = 0; i < 4; i++) if ([[_device.persistent valueForKeyPath:[@"selection.generalSettings.masterVolumeKnobAnalogOut" stringByAppendingString:KnobKey[i]]] intValue]) m |= 1 << i; return m; }
- (void)setVolumeKnobPorts:(int)m {
    for (int i = 0, old = [self volumeKnobPorts]; i < 4; i++) if ((old ^ m) >> i & 1) [_device.persistent setValue:@(m >> i & 1) forKeyPath:[@"selection.generalSettings.masterVolumeKnobAnalogOut" stringByAppendingString:KnobKey[i]]];
}
- (IBAction)masterVolumeControlClicked:(NSButton *)b {               /* taking the knob off a pair sends it at full level: ask first */
    int old = [self volumeKnobPorts], bit = 1 << b.tag, now = b.state == 1 ? old | bit : old & ~bit, off = old & ~now;
    if (!off || [NSUserDefaults.standardUserDefaults boolForKey:@"doNotShowMasterVolumeWarningAgain"]) { [self setVolumeKnobPorts:now]; return; }
    NSMutableArray *names = [NSMutableArray array]; for (int i = 0; i < 4; i++) if (off >> i & 1) [names addObject:KnobName[i]];
    NSString *ports = [names componentsJoinedByString:@", "]; NSAlert *a = [NSAlert new]; a.alertStyle = NSAlertStyleWarning;
    a.messageText = [NSString stringWithFormat:MXLocalized(@"MasterVolumeWarningTitle"), ports];
    a.informativeText = [[MXLocalized(@"MasterVolumeWarningText") stringByReplacingOccurrencesOfString:@"%@" withString:@"\x01"] copy];
    NSMutableArray *parts = [[a.informativeText componentsSeparatedByString:@"\x01"] mutableCopy]; NSMutableString *text = [parts.firstObject mutableCopy];
    for (NSUInteger i = 1; i < parts.count; i++) { [text appendString:i + 1 == parts.count ? _device.displayName : ports]; [text appendString:parts[i]]; }
    a.informativeText = text;
    [a addButtonWithTitle:MXLocalized(@"MasterVolumeWarningCancel")]; [a addButtonWithTitle:MXLocalized(@"MasterVolumeWarningDisable")]; a.showsSuppressionButton = YES;
    [a.suppressionButton bind:NSValueBinding toObject:NSUserDefaultsController.sharedUserDefaultsController withKeyPath:@"values.doNotShowMasterVolumeWarningAgain" options:nil];
    [a beginSheetModalForWindow:self.window completionHandler:^(NSModalResponse r) { if (r == NSAlertSecondButtonReturn) [self setVolumeKnobPorts:now]; }];
}
@end
