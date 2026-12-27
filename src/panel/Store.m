#import "Store.h"
#import "Window.h"
#import "Mixer.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

static char Changed;
static NSDictionary *Frozen(id content) { return CFBridgingRelease(CFPropertyListCreateDeepCopy(NULL, (__bridge CFPropertyListRef)content, kCFPropertyListImmutable)); }

BOOL (^MXAgreeToFullLevel)(NSString *) = ^BOOL(NSString *outputs) {
    NSAlert *a = [NSAlert new]; a.messageText = [NSString stringWithFormat:@"Analog Out %@ will play at full level.", outputs]; a.informativeText = @"This takes the volume knob off these outputs. Turn down what is connected there first.";
    [a addButtonWithTitle:@"Cancel"]; [a addButtonWithTitle:@"Go On"]; [NSApp activateIgnoringOtherApps:YES]; return [a runModal] == NSAlertSecondButtonReturn;
};

/* Undo. A step is {values: what was there before, in the form of a difference; paths: which settings; time}. */
static id Before(id d, id old) {                                     /* the old values of what d changes */
    if ([d isKindOfClass:NSDictionary.class] && [old isKindOfClass:NSDictionary.class]) { NSMutableDictionary *b = [NSMutableDictionary dictionary]; for (NSString *k in d) { id v = old[k] ? Before(d[k], old[k]) : nil; if (v) b[k] = v; } return b; }
    if ([d isKindOfClass:NSArray.class] && [[old firstObject] isKindOfClass:NSDictionary.class]) { NSMutableArray *b = [NSMutableArray array]; for (NSUInteger i = 0; i < [d count] && i < [old count]; i++) [b addObject:Before(d[i], old[i])]; return b; }
    return old;
}
static void Paths(id d, NSString *at, NSMutableSet *into) {
    if ([d isKindOfClass:NSDictionary.class]) for (NSString *k in d) Paths(d[k], [at stringByAppendingFormat:@"/%@", k], into);
    else if ([d isKindOfClass:NSArray.class] && [[d firstObject] isKindOfClass:NSDictionary.class]) for (NSUInteger i = 0; i < [d count]; i++) Paths(d[i], [at stringByAppendingFormat:@"/%lu", i], into);
    else [into addObject:at];
}
static NSDictionary *Step(NSDictionary *d, NSDictionary *known) {
    NSMutableDictionary *b = [Before(d, known) mutableCopy], *g = [b[@"generalSettings"] mutableCopy]; [g removeObjectsForKeys:@[@"sampleRate", @"syncSource", PFMuteKey]]; if (g.count) b[@"generalSettings"] = g; else [b removeObjectForKey:@"generalSettings"];
    NSMutableSet *p = [NSMutableSet set]; Paths(b, @"", p); return p.count ? @{@"values": b, @"paths": p, @"time": @(NSProcessInfo.processInfo.systemUptime)} : nil;
}
static NSString *StepName(NSDictionary *step) {
    static NSArray<NSArray *> *names; if (!names) names = @[@[@"level", @"Level"], @[@"mute", @"Mute"], @[@"pan", @"Pan"], @[@"auxRow", @"Aux Rows"], @[@"aux", @"Aux Send"], @[@"label", @"Name"], @[@"link", @"Link"], @[@"mixerSource", @"Mixer Source"], @[@"outputRouting", @"Output Source"],
        @[@"openAudioOutput", @"Output Source"], @[@"openAudioInput", @"DAW Input"], @[@"activeInputs", @"Active Inputs"], @[@"activeSoftware", @"Software Returns"], @[@"masterVolume", @"Volume Knob"], @[@"inputChannelOrdering", @"Channel Order"], @[@"opticalPortB", @"Optical Port B"], @[@"standalone", @"Standalone"],
        @[@"mixerLabel", @"Name"], @[@"monitorName", @"Name"], @[@"activeMixer", @"Active Mixers"], @[@"metersOnly", @"Meters Only View"]];
    NSMutableSet *found = [NSMutableSet set]; for (NSString *p in step[@"paths"]) { NSString *n = @"Change"; for (NSArray *x in names) if ([p.lastPathComponent hasPrefix:x[0]]) { n = x[1]; break; } [found addObject:n]; }
    BOOL aux = YES, sends = NO; for (NSString *p in step[@"paths"]) { aux &= [p.lastPathComponent hasPrefix:@"aux"]; sends |= [p hasPrefix:@"/channelPairs"]; } if (aux && sends && [step[@"paths"] count] > 2) return @"Aux Mix";      /* a linked knob moves two */
    return !step ? nil : found.count == 1 ? found.anyObject : @"Several Changes";
}

@interface NSObject (MixerForTests) - (id)testPart:(NSString *)outlet strip:(NSUInteger)i; @end
@implementation MXSettingsStore { MXDeviceModel *_device; NSDictionary *_known; NSMutableArray *_observed; NSTimer *_live, *_calm, *_send; NSTimeInterval _sentAt; BOOL _direct; NSMutableArray<NSDictionary *> *_undo, *_redo, *_back; BOOL _taking, _complained; NSString *_stamp; }
/* _known: the settings as the file has them, as far as this panel knows. */
- (instancetype)initWithDevice:(MXDeviceModel *)d path:(NSString *)path {
    if (!(self = [super init])) return nil;
    _device = d; _path = [path copy]; _known = Frozen(d.persistent.content); _stamp = PFFileStamp(path); _observed = [NSMutableArray array]; _undo = [NSMutableArray array]; _redo = [NSMutableArray array]; [self observe:d.persistent.content];
    PFObserve(PFSettingsChanged, self, @selector(fileChanged:)); return self;
}
- (void)observe:(id)x {
    if ([x isKindOfClass:NSArray.class]) for (id y in x) [self observe:y];
    if (![x isKindOfClass:NSDictionary.class]) return;
    for (NSString *k in [x allKeys]) {
        id v = x[k]; if ([v isKindOfClass:NSDictionary.class] || ([v isKindOfClass:NSArray.class] && [[v firstObject] isKindOfClass:NSDictionary.class])) [self observe:v];
        else { [x addObserver:self forKeyPath:k options:0 context:&Changed]; [_observed addObject:@[x, k]]; }
    }
}
/* Mixer values go straight to the Agent while the mouse is still down: the first one at once, then 60 times a second at most, and to the file when it rests for 0.3 s; without an Agent that
   listens, to the file ten times a second. The rest goes to the file at once, but waits until it is up: a channel block on its way to another place
   passes others, and each of those orders would be loaded into the unit. */
- (void)observeValueForKeyPath:(NSString *)k ofObject:(id)o change:(NSDictionary *)c context:(void *)x {
    if (x != &Changed || _taking) return;
    BOOL general = o == [_device.persistent.content valueForKey:@"generalSettings"];
    if (!general && !_send) { _send = [NSTimer timerWithTimeInterval:MAX(0, _sentAt + 1 / 60.0 - NSProcessInfo.processInfo.systemUptime) target:self selector:@selector(sendMixer:) userInfo:nil repeats:NO]; [NSRunLoop.mainRunLoop addTimer:_send forMode:NSRunLoopCommonModes]; }
    if (!general && _direct && _live) { _live.fireDate = [NSDate dateWithTimeIntervalSinceNow:0.3]; return; }
    if (general ? _calm != nil : _live != nil) return;
    NSTimer *t = [NSTimer timerWithTimeInterval:general ? 0 : _direct ? 0.3 : 0.1 target:self selector:@selector(save:) userInfo:nil repeats:NO];
    [NSRunLoop.mainRunLoop addTimer:t forMode:general ? NSDefaultRunLoopMode : NSRunLoopCommonModes]; if (general) _calm = t; else _live = t;
}
- (void)sendMixer:(NSTimer *)t {
    [_send invalidate]; _send = nil; _sentAt = NSProcessInfo.processInfo.systemUptime; uint32_t q[PFMixerSize]; NSDictionary *s = _device.persistent.content; PFMakeMixer(s, _device.model, [s[@"generalSettings"][@"sampleRate"] intValue], q);
    _direct = PFSendMixer([[_device valueForKey:@"GUID"] unsignedLongLongValue], q);
}
- (void)save:(NSTimer *)t {
    BOOL mixerOnly = t && t == _live; if (mixerOnly) _live = nil; else { [_calm invalidate]; [_live invalidate]; [_send invalidate]; _calm = _live = _send = nil; }
    NSDictionary *now = Frozen(_device.persistent.content); if (!now) { NSLog(@"the settings hold something that cannot be saved"); return; }
    NSMutableDictionary *d = [PFDifference(_known, now) mutableCopy]; if (mixerOnly) [d removeObjectForKey:@"generalSettings"];
    if (!d.count) return;
    NSError *e; if (PFChangeSettings(_path, d, &e)) { [self remember:Step(d, _known)]; _known = PFMergeSettings(_known, d); _complained = NO; return; }
    NSLog(@"%@ not saved: %@", _path, e); if (_complained) return;
    _complained = YES; NSAlert *a = [NSAlert new]; a.messageText = @"The settings could not be saved."; a.informativeText = e.localizedDescription ?: @""; dispatch_async(dispatch_get_main_queue(), ^{ [a runModal]; });
}
- (void)remember:(NSDictionary *)step {
    if (!step) return; if (_back) { [_back addObject:step]; return; }    /* the way back of an undo or a redo */
    NSDictionary *last = _undo.lastObject; double pause = [step[@"time"] doubleValue] - [last[@"time"] doubleValue]; [_redo removeAllObjects];
    if (last && pause < 1 && [last[@"paths"] isEqual:step[@"paths"]]) { NSMutableDictionary *m = [last mutableCopy]; m[@"time"] = step[@"time"]; _undo[_undo.count - 1] = m; return; }      /* the same fader, still on its way */
    [_undo addObject:step]; if (_undo.count > 100) [_undo removeObjectAtIndex:0];
}
- (void)go:(NSMutableArray *)from back:(NSMutableArray *)to {
    [self save:nil]; NSDictionary *step = from.lastObject; if (!step) return;
    NSDictionary *g = [_device.persistent.content valueForKey:@"generalSettings"], *v = step[@"values"][@"generalSettings"]; NSMutableArray *full = [NSMutableArray array];
    for (NSString *o in @[@"1_2", @"3_4", @"5_6", @"7_8"]) { NSString *k = [@"masterVolumeKnobAnalogOut" stringByAppendingString:o]; if (v[k] && ![v[k] boolValue] && [g[k] boolValue]) [full addObject:[o stringByReplacingOccurrencesOfString:@"_" withString:@"/"]]; }
    if (full.count && !MXAgreeToFullLevel([full componentsJoinedByString:@", "])) return;
    [from removeLastObject]; _back = to; [self lay:step[@"values"] except:nil over:_device.persistent.content]; [self save:nil]; _back = nil;
    NSMutableDictionary *closed = [to.lastObject mutableCopy]; if (closed) { closed[@"time"] = @0; to[to.count - 1] = closed; }        /* the next change is a step of its own */
}
- (void)undo { [self go:_undo back:_redo]; }
- (void)redo { [self go:_redo back:_undo]; }
- (NSString *)undoName { return StepName(_undo.lastObject); }
- (NSString *)redoName { return StepName(_redo.lastObject); }
- (void)flush { [self save:nil]; }
- (void)fileChanged:(NSNotification *)n { if ([n.object isEqual:_path]) [self readFile]; }
- (void)readFile {
    NSString *stamp = PFFileStamp(_path); if (!stamp || [stamp isEqual:_stamp]) return;
    NSDictionary *file = PFReadSettings(_path); if (!file) return;
    _stamp = stamp; NSDictionary *d = PFDifference(_known, PFMergeSettings(_known, file)); if (!d) return;
    /* A value the user has changed and that is not written yet stays: it is the newer one. */
    NSDictionary *mine = PFDifference(_known, Frozen(_device.persistent.content)); _known = PFMergeSettings(_known, d);
    _taking = YES; [self lay:d except:mine over:_device.persistent.content]; _taking = NO;
}
- (void)lay:(NSDictionary *)d except:(NSDictionary *)mine over:(NSMutableDictionary *)into {
    for (NSString *k in d) {
        id v = d[k], m = mine[k], old = into[k];
        if ([old isKindOfClass:NSDictionary.class] && [v isKindOfClass:NSDictionary.class]) [self lay:v except:m over:old];
        else if ([old isKindOfClass:NSArray.class] && [[old firstObject] isKindOfClass:NSDictionary.class]) { for (NSUInteger i = 0; i < [old count] && i < [v count]; i++) [self lay:v[i] except:i < [m count] ? m[i] : nil over:old[i]]; }
        else if (!m && ![old isEqual:v]) [into setValue:v forKey:k];
    }
}
- (void)stop {
    [self flush]; [NSObject cancelPreviousPerformRequestsWithTarget:self]; [NSDistributedNotificationCenter.defaultCenter removeObserver:self];
    for (NSArray *o in _observed) [o[0] removeObserver:self forKeyPath:o[1] context:&Changed];
    [_observed removeAllObjects];
}
@end

#pragma mark Test

int MXTestStore(id controller) {
    PFUseOwnPeaks();
    MXPanelWindowController *w = controller; MXDeviceModel *d = w.deviceModel; __block int n = 0, bad = 0;
    void (^is)(const char *, BOOL) = ^(const char *what, BOOL ok) { n++; if (!ok) { bad++; printf("WRONG %s\n", what); } };
    void (^wait)(double) = ^(double s) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; };
    NSString *file = [NSTemporaryDirectory() stringByAppendingFormat:@"panel-test.%d.plist", getpid()]; unlink(file.fileSystemRepresentation);
    MXSettingsStore *s = [[MXSettingsStore alloc] initWithDevice:d path:file]; [w showWindow:nil];
    for (NSTabViewItem *i in w.tabView.tabViewItems) { [w.tabView selectTabViewItem:i]; wait(0.3); }
    is("looking at every tab writes nothing", !PFFileStamp(file));
    MXTabItemController *router = nil; for (NSTabViewItem *i in w.tabView.tabViewItems) if ([i.label isEqual:@"Router"]) { router = i.identifier; [w.tabView selectTabViewItem:i]; }
    id (^general)(NSString *) = ^id(NSString *k) { return PFReadSettings(file)[@"generalSettings"][k]; };

    /* Every output menu, used as the mouse would, against the pair the unit's table is made from. */
    struct { const char *outlet; int pair; } menus[] = {{"fAnalogOut12PopUpButton", 1}, {"fAnalogOut34PopUpButton", 2}, {"fAnalogOut56PopUpButton", 3}, {"fAnalogOut78PopUpButton", 4}, {"fADATOutA12PopUpButton", 5}, {"fADATOutA34PopUpButton", 6},
        {"fADATOutA56PopUpButton", 7}, {"fADATOutA78PopUpButton", 8}, {"fADATOutB12PopUpButton", 9}, {"fADATOutB34PopUpButton", 10}, {"fADATOutB56PopUpButton", 11}, {"fADATOutB78PopUpButton", 12}, {"fSPDIFCoaxPopUpButton", 13}, {"fSPDIFPortBPopUpButton", 14}};
    for (int i = 0; i < 14; i++) {
        MXMenuButton *b = [router valueForKey:@(menus[i].outlet)]; NSString *k = [NSString stringWithFormat:@"outputRoutingPair%d", menus[i].pair]; int tag = 35 - i;
        if ([[d.persistent valueForKeyPath:[@"selection.generalSettings." stringByAppendingString:k]] intValue] == tag) tag = 1;
        [b.menu performActionForItemAtIndex:[b indexOfItemWithTag:tag]]; wait(0.3); is(menus[i].outlet, [general(k) intValue] == tag);
    }
    PFRouting t = PFMakeRouting(PFMergeSettings([d valueForKey:@"factorySettings"], PFReadSettings(file)), d.model, 44100); uint32_t out1 = 0; for (uint32_t i = 0; i < t.count; i++) if ((t.route[i] & 0xff) == 0x50) out1 = t.route[i] >> 8;
    is("Mixer Out or its stand-in reaches analog out 1 in the unit's table", out1 == 0x20 || out1 == 0x50);
    is("the file holds only what was changed", [PFReadSettings(file) count] == 1 && [PFReadSettings(file)[@"generalSettings"] count] == 14);
    NSButton *analog = [router valueForKey:@"fActiveInputAnalog"]; [analog performClick:nil]; wait(0.3); is("an input switched off", general(@"activeInputsAnalog") && ![general(@"activeInputsAnalog") boolValue]); [analog performClick:nil]; wait(0.3); is("and on", [general(@"activeInputsAnalog") boolValue]);
    id blocks = [router valueForKey:@"fChannelReorderingView"]; NSMutableArray *views = [blocks valueForKey:@"_blocks"]; [views exchangeObjectAtIndex:0 withObjectAtIndex:1]; [blocks tile:YES]; wait(0.3); is("the order of the blocks", [general(@"inputChannelOrdering") isEqual:(@[@1, @0, @2, @3])]);

    MXTabItemController *mixer = w.tabView.tabViewItems.firstObject.identifier; [w.tabView selectTabViewItemAtIndex:0]; MXMenuButton *source = [(id)mixer testPart:@"fInputSelectorL" strip:4];
    [source.menu performActionForItemAtIndex:[source indexOfItemWithTag:33]]; for (int i = 0; i < 10 && [PFReadSettings(file)[@"channelPairs"][4][@"mixerSourceL"] intValue] != 33; i++) wait(0.2); is("a mixer source, without the mouse", [PFReadSettings(file)[@"channelPairs"][4][@"mixerSourceL"] intValue] == 33);
    NSTabViewItem *settings = w.tabView.tabViewItems[2]; [w.tabView selectTabViewItem:settings]; NSTextField *(^notLocked)(void) = ^NSTextField *{ NSMutableArray *v = [NSMutableArray arrayWithObject:settings.view]; for (NSUInteger i = 0; i < v.count; i++) { NSDictionary *b = [v[i] infoForBinding:NSHiddenBinding]; if ([b[NSObservedKeyPathKey] hasSuffix:@"syncLocked"]) return v[i]; [v addObjectsFromArray:[v[i] subviews]]; } return nil; };
    is("no lock warning", notLocked() && notLocked().hidden); d.syncLocked = NO; is("a lock warning", !notLocked().hidden); d.syncLocked = YES; is("gone again", notLocked().hidden); [w.tabView selectTabViewItemAtIndex:0];
    uint16_t peak[PFMeters]; for (int i = 0; i < PFMeters; i++) peak[i] = 4095; NSInteger level = w.window.level; w.window.level = NSStatusWindowLevel; [w.window orderFrontRegardless];      /* meters rest in a covered window, and the user's may cover this one */
    for (int i = 0; i < 30 && !(w.window.occlusionState & NSWindowOcclusionStateVisible); i++) wait(0.1); is("the test's window is not covered", (w.window.occlusionState & NSWindowOcclusionStateVisible) != 0);
    PFPublishPeaks([[d valueForKey:@"GUID"] unsignedLongLongValue], peak); MXUpdateMeters(w);
    is("the Agent's levels reach the meters", [[[(id)mixer testPart:@"fPeakMeterView1" strip:0] valueForKey:@"_lit"] intValue] == 22); w.window.level = level; [w.tabView selectTabViewItem:w.tabView.tabViewItems[1]];

    /* Undo and redo. */
    NSMutableDictionary *us = [d.persistent.content valueForKey:@"channelPairs"][6], *ug = [d.persistent.content valueForKey:@"generalSettings"]; wait(1.1); int route = [ug[@"outputRoutingPair5"] intValue];
    for (int i = 1; i <= 12; i++) { [us setValue:@(-i) forKey:@"levelL"]; wait(0.05); } wait(0.4); is("a fader's way is a level step", [s.undoName isEqual:@"Level"] && !s.redoName);
    [ug setValue:@24 forKey:@"outputRoutingPair5"]; wait(0.3); is("then a source", [s.undoName isEqual:@"Output Source"]);
    [s undo]; is("the source goes back", [ug[@"outputRoutingPair5"] intValue] == route && [general(@"outputRoutingPair5") intValue] == route); is("the fader does not", [us[@"levelL"] intValue] == -12);
    [s undo]; is("the fader goes all the way back", [us[@"levelL"] doubleValue] == 0 && [PFReadSettings(file)[@"channelPairs"][6][@"levelL"] doubleValue] == 0); is("both can be redone", [s.redoName isEqual:@"Level"]);
    [s redo]; [s redo]; is("redone", [us[@"levelL"] intValue] == -12 && [general(@"outputRoutingPair5") intValue] == 24 && !s.redoName && [s.undoName isEqual:@"Output Source"]);
    [s undo]; [us setValue:@YES forKey:@"muteL"]; wait(0.4); is("a new change ends the redo", !s.redoName && [s.undoName isEqual:@"Mute"]); [s undo]; is("unmuted", ![us[@"muteL"] boolValue]);
    __block int warned = 0; __block BOOL go = NO; BOOL (^realLevel)(NSString *) = MXAgreeToFullLevel; MXAgreeToFullLevel = ^BOOL(NSString *o) { warned += [o isEqual:@"5/6"]; return go; };
    [ug setValue:@0 forKey:@"masterVolumeKnobAnalogOut5_6"]; wait(0.3); [ug setValue:@1 forKey:@"masterVolumeKnobAnalogOut5_6"]; wait(0.3); [s undo]; is("full level is asked about", warned == 1 && [ug[@"masterVolumeKnobAnalogOut5_6"] boolValue] && [s.undoName isEqual:@"Volume Knob"]);
    go = YES; [s undo]; is("and done when agreed", warned == 2 && ![general(@"masterVolumeKnobAnalogOut5_6") boolValue]); MXAgreeToFullLevel = realLevel;
    NSString *before = s.undoName; [ug setValue:@1 forKey:PFMuteKey]; wait(0.3); is("a mute of all outputs is no step", s.undoName == before || [s.undoName isEqual:before]); [ug setValue:@0 forKey:PFMuteKey]; wait(0.3);
    PFChangeSettings(file, @{@"generalSettings": @{@"outputRoutingPair5": @(route)}}, NULL); wait(0.3); is("nor what others write", [s.undoName isEqual:before]);

    /* A new rate is written like the rest; it is no step of the undo. */
    NSMutableDictionary *gs = [d.persistent.content valueForKey:@"generalSettings"]; int old = [gs[@"sampleRate"] intValue], other = old == 48000 ? 44100 : 48000; NSString *step = s.undoName;
    [gs setValue:@(other) forKey:@"sampleRate"]; wait(0.4); is("a new rate is written", [general(@"sampleRate") intValue] == other); is("and is no step", s.undoName == step || [s.undoName isEqual:step]);
    [gs setValue:@(old) forKey:@"sampleRate"]; wait(0.4); is("and back", [general(@"sampleRate") intValue] == old);

    /* What the Agent writes comes back; what the user has just changed stays. */
    [d.persistent setValue:@19 forKeyPath:@"selection.generalSettings.outputRoutingPair3"];
    PFChangeSettings(file, @{@"generalSettings": @{@"sampleRate": @96000, @"outputRoutingPair3": @20, @"outputRoutingPair4": @21}}, NULL); [s readFile];
    is("the Agent's rate shows", [[d.persistent valueForKeyPath:@"selection.generalSettings.sampleRate"] intValue] == 96000); is("and its routing", [[router valueForKey:@"fAnalogOut78PopUpButton"] selectedItem].tag == 21);
    is("the user's newer value stays", [[d.persistent valueForKeyPath:@"selection.generalSettings.outputRoutingPair3"] intValue] == 19); wait(0.4); is("and is saved", [general(@"outputRoutingPair3") intValue] == 19); is("with the Agent's kept", [general(@"sampleRate") intValue] == 96000);
    MXMenuButton *b = [router valueForKey:@"fAnalogOut12PopUpButton"]; PFChangeSettings(file, @{@"generalSettings": @{@"outputRoutingPair1": @7}}, NULL); wait(0.4); is("told by the notification alone", b.selectedItem.tag == 7); is("ADAT A 5/6 is marked at 96 kHz", b.selectionIsInvalid);
    PFChangeSettings(file, @{@"generalSettings": @{@"outputRoutingPair1": @15}}, NULL); wait(0.4); is("and no longer with a return", !b.selectionIsInvalid);
    NSMutableDictionary *strip = [d.persistent valueForKeyPath:@"selection.channelPairs"][2]; for (int i = 0; i < 20; i++) { [strip setValue:@(-i) forKey:@"levelL"]; wait(0.02); }
    wait(0.3); is("a fader ends where it was left", [PFReadSettings(file)[@"channelPairs"][2][@"levelL"] intValue] == -19);
    __block int moves = 0; __block uint32_t last = 0; id line = PFListenForMixer([[d valueForKey:@"GUID"] unsignedLongLongValue], ^(const uint32_t *q) { moves++; last = q[4]; }); [strip setValue:@-20 forKey:@"levelL"]; wait(0.4); moves = 0; NSString *was = PFFileStamp(file);
    for (int i = 0; i < 25; i++) { [strip setValue:@(-20 - i) forKey:@"levelL"]; wait(0.02); } is("a moving fader goes to the Agent directly", moves >= 12 && last > 0); is("and not to the file", [was isEqual:PFFileStamp(file)]); wait(0.6); is("which gets where it rests", [PFReadSettings(file)[@"channelPairs"][2][@"levelL"] intValue] == -44); is("as the Agent did", last == (uint32_t)(pow(10, (-44 - 3.0103) / 20) * 16384)); line = nil;
    [strip setValue:@-33 forKey:@"levelL"]; [s stop]; is("closing saves what was waiting", [PFReadSettings(file)[@"channelPairs"][2][@"levelL"] intValue] == -33);
    NSString *stamp = PFFileStamp(file); [strip setValue:@-3 forKey:@"levelL"]; wait(0.3); is("after that nothing is written", [stamp isEqual:PFFileStamp(file)]);
    unlink(file.fileSystemRepresentation); printf("store and router: %d checks, %d wrong\n", n, bad); return bad != 0;
}
