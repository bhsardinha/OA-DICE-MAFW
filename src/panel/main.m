/* The ProFire control panel, 64-bit. It edits the settings file; the Agent takes the changes from there to the interface. This program never touches it.
   --background      no window until the menu bar icon is clicked (launch at login)
   --tab NAME        open at this tab
   --choose-size N   as Window > Panel Size does (100 to 200), to try it
   --open-status-menu   as a right click on the icon does, for pictures
   --check-updates   print what the update check finds
   Without an interface it shows only the original's "no device" window. Checks without one exist only in the build of `build.sh --tests`:
   --settings FILE   edit this file instead of a connected interface's
   --test-router [--shots DIR]   the Enhanced router, with pictures of its three views
   --test-visors [--shots DIR]   the sources on the Mixer's LCDs
   --610             the ProFire 610's panel instead of the 2626's; also when FILE is one's of a 610
   --test-610 [MEMORY]   its tabs; with the memory file of the test Agent, also the way to the unit
   --test-mixer | --test-store | --test-presets | --test-status [ICONS.png]
   --shots DIR       write a picture of each tab to DIR and quit; --live: from the screen; --meters: show example levels */
#import "Window.h"
#import "Links.h"
#import "Updates.h"
#import "Matrix.h"
#import "Mixer.h"
#import "Presets.h"
#import "Status.h"
#import "Store.h"
#import "Units.h"
#import "Test610.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

static NSString *Option(NSString *name) { NSArray *a = NSProcessInfo.processInfo.arguments; NSUInteger i = [a indexOfObject:name]; return i == NSNotFound || i + 1 >= a.count ? nil : a[i + 1]; }

@interface MXPanelAppDelegate : NSObject <NSApplicationDelegate, MXStatusOwner, NSMenuDelegate> { IBOutlet MXPanelWindowController *fDeviceWindowInstance; IBOutlet NSWindow *fNoDeviceWindow; } @end
enum { StaysTag = 1000 };                                             /* where the Window menu's fixed part begins */
@implementation MXPanelAppDelegate { NSMutableArray *_keep; MXSettingsStore *_store; MXUnits *_units; MXStatusMenu *_status; MXPresetMenu *_barPresets, *_iconPresets; NSNumber *_guid; NSTimer *_meters; BOOL _fixedFile, _askedForUpdates; }
- (BOOL)applicationSupportsSecureRestorableState:(NSApplication *)a { return YES; }
- (void)applicationDidFinishLaunching:(NSNotification *)n {          /* AppKit would swallow an exception here and leave an app without a window */
    @try { [self start]; } @catch (NSException *e) { NSLog(@"%@\n%@", e, e.callStackSymbols); exit(1); }
}
- (void)start {
    NSArray *args = NSProcessInfo.processInfo.arguments; _keep = [NSMutableArray array];
#ifdef MX_TESTS
    NSString *file = Option(@"--settings"), *shots = Option(@"--shots");
    NSString *tested = [args containsObject:@"--610"] || [file.lastPathComponent containsString:@"profire610"] ? @"ProFire 610" : @"ProFire 2626"; unsigned long long guid = 0; NSArray *parts = [file.lastPathComponent componentsSeparatedByString:@"."];   /* com.m-audio.profire2626.GUID.plist */
    if (parts.count == 5) [[NSScanner scannerWithString:parts[3]] scanHexLongLong:&guid];
    BOOL test = shots != nil; for (NSString *a in args) if ([a hasPrefix:@"--test-"]) test = YES;
    if (file || test) {
        [MXPrefs tryStyles]; [_keep addObject:[NSProcessInfo.processInfo beginActivityWithOptions:NSActivityUserInitiated | NSActivityLatencyCritical reason:@"tests"]];      /* macOS slows the timers of a program without a window */
        _fixedFile = YES; [self openUnit:@{@"name": tested, @"guid": @(guid)} file:file save:!test];
        if (test && ![args containsObject:@"--live"]) { fDeviceWindowInstance.window.alphaValue = 0.01; fDeviceWindowInstance.window.ignoresMouseEvents = YES; }      /* nothing to be seen; at 0 it would count as hidden, and hidden meters rest */
        if ([args containsObject:@"--test-610"]) exit(MXTest610(fDeviceWindowInstance, file, Option(@"--test-610")));
        if ([args containsObject:@"--test-router"]) exit(MXTestRouter(fDeviceWindowInstance, shots));
        if ([args containsObject:@"--test-visors"]) exit(MXTestVisors(fDeviceWindowInstance, shots));
        if ([args containsObject:@"--test-mixer"]) exit(MXTestMixer(fDeviceWindowInstance));
        if ([args containsObject:@"--test-store"]) exit(MXTestStore(fDeviceWindowInstance));
        if ([args containsObject:@"--test-presets"]) exit(MXTestPresets(fDeviceWindowInstance));
        if ([args containsObject:@"--test-status"]) exit(MXTestStatus(fDeviceWindowInstance, Option(@"--test-status")));
        if ([args containsObject:@"--meters"]) { NSArray *dB = @[@-9, @-14, @-18, @-7, @-12, @-21, @-16, @-11, @-19, @-24, @-13, @-15, @-28, @-26, @-20, @-20, @-6, @-5, @-4, @-5]; [(id)fDeviceWindowInstance.tabView.tabViewItems.firstObject.identifier setPeaks:dB]; }
        if (shots) { [self shoot:shots]; [NSApp terminate:nil]; return; }
    }
#endif
    __unsafe_unretained typeof(self) owner = self; MXPanelWindowController *(^window)(void) = ^MXPanelWindowController *{ return owner.deviceModel ? owner->fDeviceWindowInstance : nil; };   /* the delegate lives as long as the program */
    _barPresets = [[MXPresetMenu alloc] initWithWindow:window]; _iconPresets = [[MXPresetMenu alloc] initWithWindow:window];               /* a menu can hang in one place only */
    [self installMenuBar]; _units = [MXUnits new]; __weak typeof(self) me = self; _units.changed = ^{ [me unitsChanged]; };
    [self unitsChanged];
    _status = [MXStatusMenu new]; _status.owner = self; [self presentationChanged]; [MXPrefs updateLaunchAgentIfMoved];
    PFObserve(PFStateChanged, self, @selector(stateChanged:)); PFObserve(PFSettingsChanged, self, @selector(stateChanged:)); [self showLock];
    void (^levels)(void) = ^{ __strong typeof(self) s = me; if (s.deviceModel) MXUpdateMeters(s->fDeviceWindowInstance); }; PFOnPeaks(levels);
    _meters = [NSTimer timerWithTimeInterval:0.25 repeats:YES block:^(NSTimer *t) { levels(); }]; _meters.tolerance = 0.05; [NSRunLoop.mainRunLoop addTimer:_meters forMode:NSRunLoopCommonModes];
    if (![args containsObject:@"--background"]) [self openPanelAtTab:Option(@"--tab")];
    if (Option(@"--tab")) [NSNotificationCenter.defaultCenter addObserverForName:NSApplicationDidFinishRestoringWindowsNotification object:nil queue:nil usingBlock:^(NSNotification *n) { [owner openPanelAtTab:Option(@"--tab")]; }];   /* macOS brings back the tab of the last time */
    if (Option(@"--choose-size")) { NSMenuItem *i = [NSMenuItem new]; i.tag = Option(@"--choose-size").intValue; [self performSelector:@selector(chooseSize:) withObject:i afterDelay:1]; }
    if ([args containsObject:@"--open-status-menu"]) dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{ [self->_status open]; });
}
/* The settings of another interface get a window of their own; the old one is only put away: its nib objects still watch each other. */
- (void)openUnit:(NSDictionary *)unit file:(NSString *)file save:(BOOL)save {
    uint64_t guid = [unit[@"guid"] unsignedLongLongValue]; if (!file && guid) file = PFSettingsPath(unit[@"name"], guid);
    MXDeviceModel *d = [[MXDeviceModel alloc] initWithName:unit[@"name"] GUID:guid settings:PFReadSettings(file)];
    d.firmwareVersion = PFFirmwareText(PFKnownUnits()[[NSString stringWithFormat:@"%llX", guid]][@"firmware"], d.model);   /* the Agent asks the unit; this only reads its note */
    NSArray *top = nil; NSNib *nib = [[NSNib alloc] initWithNibNamed:@"DeviceWindow" bundle:nil]; BOOL visible = fDeviceWindowInstance.window.isVisible; [_store stop]; _store = nil; [fDeviceWindowInstance.window orderOut:nil];
    if (!d || ![nib instantiateWithOwner:self topLevelObjects:&top]) { NSLog(@"cannot open the panel"); exit(1); }
    [_keep addObjectsFromArray:@[top, fDeviceWindowInstance]]; NSWindow *w = fDeviceWindowInstance.window; w.releasedWhenClosed = NO; w.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    [fDeviceWindowInstance setDeviceModel:d]; _guid = @(guid); if (save && file) _store = [[MXSettingsStore alloc] initWithDevice:d path:file];
    [self showLock]; if (visible) [fDeviceWindowInstance showWindow:self];
}
/* One window. With more than one interface it shows the one chosen last in the Window menu, else a 2626, else the first. */
static NSString *const ChosenUnit = @"Interface";
static NSString *UnitID(NSDictionary *u) { return [NSString stringWithFormat:@"%llX", [u[@"guid"] unsignedLongLongValue]]; }
static NSDictionary *UnitToShow(NSArray<NSDictionary *> *all, NSString *chosen) {
    for (NSDictionary *u in all) if ([UnitID(u) isEqual:chosen]) return u;
    for (NSDictionary *u in all) if ([u[@"model"] intValue] == PF2626) return u;
    return all.firstObject;
}
- (void)unitsChanged {
    NSDictionary *u = self.deviceModel ? nil : UnitToShow(_units.all, [NSUserDefaults.standardUserDefaults stringForKey:ChosenUnit]); if (u && ![u[@"guid"] isEqual:_guid]) [self openUnit:u file:nil save:YES];
    [self showLock]; [self swapWindows]; [_status refresh];
}
/* As the original: no interface, no panel, but its window that says so. One takes the other's place only if that is on screen; nothing pops up by itself.
   The panel of an interface that is gone is kept out of sight, for when it comes back. */
static BOOL IsUp(NSWindow *w) { return w.isVisible || w.isMiniaturized; }
- (NSWindow *)rightWindow {
    if (self.deviceModel) return fDeviceWindowInstance.window;
    if (!fNoDeviceWindow) {
        NSArray *top = nil; if (![[[NSNib alloc] initWithNibNamed:@"NoDevicesWindow" bundle:nil] instantiateWithOwner:self topLevelObjects:&top] || !fNoDeviceWindow) { NSLog(@"cannot open the no device window"); return nil; }
        [_keep addObject:top]; NSWindow *w = fNoDeviceWindow; w.releasedWhenClosed = NO; MXPrepareNoDeviceWindow(w);
    }
    return fNoDeviceWindow;
}
- (void)swapWindows {
    BOOL here = self.deviceModel != nil; NSWindow *wrong = here ? fNoDeviceWindow : fDeviceWindowInstance.window; if (!IsUp(wrong)) return;
    if (wrong.attachedSheet) [wrong endSheet:wrong.attachedSheet returnCode:NSModalResponseCancel];
    [self.rightWindow orderFront:nil]; [wrong orderOut:nil];             /* in this order: without a window the program may end */
    if (NSApp.isActive) [self.rightWindow makeKeyWindow];
}
- (void)stateChanged:(NSNotification *)n { [_status refresh]; [self showLock]; }
- (void)showLock {                                                    /* as the original: its own clock is always locked */
    MXDeviceModel *d = self.deviceModel; NSDictionary *s = self.connected ? PFState(_guid.unsignedLongLongValue) : nil;
    d.syncLocked = !s || [[d.persistent valueForKeyPath:@"selection.generalSettings.syncSource"] intValue] == 12 || [s[@"locked"] boolValue];
}

- (void)chooseUnit:(NSMenuItem *)i {
    NSDictionary *u = i.representedObject; if (![_units.all containsObject:u]) return; [NSUserDefaults.standardUserDefaults setObject:UnitID(u) forKey:ChosenUnit]; if ([u[@"guid"] isEqual:_guid]) return;
    NSWindow *w = fDeviceWindowInstance.window; [w makeFirstResponder:nil]; if (w.attachedSheet) [w endSheet:w.attachedSheet returnCode:NSModalResponseCancel]; [self openUnit:u file:nil save:YES]; [_status refresh]; [self openPanelAtTab:nil];
}
- (NSMenu *)presetsMenu { return _iconPresets.menu; }
- (MXDeviceModel *)deviceModel { return _fixedFile || self.connected ? fDeviceWindowInstance.deviceModel : nil; }      /* nil: no interface */
- (MXSettingsStore *)store { return self.deviceModel ? _store : nil; }
- (BOOL)connected { for (NSDictionary *u in _units.all) if ([u[@"guid"] isEqual:_guid]) return YES; return NO; }
- (void)openPanelAtTab:(NSString *)key {
    if (!self.deviceModel) { [self.rightWindow makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES]; return; }
    [_store readFile]; if (key) [fDeviceWindowInstance selectTab:key];
    [fDeviceWindowInstance.window deminiaturize:nil]; [fDeviceWindowInstance showWindow:self]; [NSApp activateIgnoringOtherApps:YES];
    if (!_askedForUpdates) { _askedForUpdates = YES; MXCheckForUpdatesDaily(^(NSString *v) { MXShowNewerVersion(v); }); }
}
- (void)presentationChanged {
    _status.installed = MXPrefs.showInMenuBar; NSApplicationActivationPolicy p = MXPrefs.showInDock ? NSApplicationActivationPolicyRegular : NSApplicationActivationPolicyAccessory;
    if (NSApp.activationPolicy == p) return;
    BOOL visible = fDeviceWindowInstance.window.isVisible || fNoDeviceWindow.isVisible; [NSApp setActivationPolicy:p];
    if (visible) dispatch_async(dispatch_get_main_queue(), ^{ [NSApp activateIgnoringOtherApps:YES]; [self.rightWindow makeKeyAndOrderFront:nil]; });    /* leaving the Dock hides the windows */
}
- (void)showTab:(NSMenuItem *)i { [self openPanelAtTab:i.representedObject]; }
/* The least a Mac application needs. */
/* While a name is being typed, undo belongs to the text. */
- (NSUndoManager *)typing { NSResponder *r = NSApp.keyWindow.firstResponder; return [r isKindOfClass:NSTextView.class] && [(NSTextView *)r isEditable] ? r.undoManager ?: [NSUndoManager new] : nil; }
- (void)undoChange:(id)x { NSUndoManager *t = self.typing; if (!t) [self.store undo]; else if (t.canUndo) [t undo]; }
- (void)redoChange:(id)x { NSUndoManager *t = self.typing; if (!t) [self.store redo]; else if (t.canRedo) [t redo]; }
/* The Window menu's own part: the tabs of the interface on show, and which interface when there are more. Also asked for the key equivalents. */
- (void)menuNeedsUpdate:(NSMenu *)m {
    while (m.numberOfItems && [m itemAtIndex:0].tag != StaysTag) [m removeItemAtIndex:0];
    int n = 0; for (NSTabViewItem *i in fDeviceWindowInstance.tabView.tabViewItems) { NSMenuItem *t = [m insertItemWithTitle:i.label action:@selector(showTab:) keyEquivalent:n < 9 ? @(n + 1).stringValue : @"" atIndex:n]; n++; t.target = self; t.representedObject = [i.identifier tabKey]; }
    if (self.deviceModel.model == PF610) { [m insertItem:NSMenuItem.separatorItem atIndex:n++]; NSMenuItem *t = [m insertItemWithTitle:@"Meters Only View" action:@selector(metersOnly:) keyEquivalent:@"" atIndex:n++]; t.target = self; }
    if (_units.all.count > 1) {
        [m insertItem:NSMenuItem.separatorItem atIndex:n++];
        for (NSDictionary *u in _units.all) { BOOL twin = NO; for (NSDictionary *v in _units.all) twin |= v != u && [v[@"name"] isEqual:u[@"name"]]; NSMenuItem *t = [m insertItemWithTitle:twin ? [NSString stringWithFormat:@"%@ (%llX)", u[@"name"], [u[@"guid"] unsignedLongLongValue] & 0x3fffff] : u[@"name"] action:@selector(chooseUnit:) keyEquivalent:@"" atIndex:n++]; t.target = self; t.representedObject = u; }
    }
}
- (NSMutableDictionary *)general { return self.deviceModel.persistent.content[@"generalSettings"]; }
- (void)metersOnly:(id)x { [self.general setValue:@(![self.general[@"metersOnlyView"] boolValue]) forKey:@"metersOnlyView"]; }
- (void)chooseStyle:(NSMenuItem *)i { MXPrefs.enhanced = i.tag == 1; }
- (BOOL)validateMenuItem:(NSMenuItem *)i {
    if (i.action == @selector(chooseStyle:)) { BOOL one = self.deviceModel.model == PF610; i.state = (i.tag == 1) == (MXPrefs.enhanced && !one); return !one; }      /* the 610 has the original's look only */
    if (i.action == @selector(metersOnly:)) { i.state = [self.general[@"metersOnlyView"] boolValue]; return YES; }
    if (i.action == @selector(chooseUnit:)) { i.state = [i.representedObject[@"guid"] isEqual:_guid]; return YES; }
    BOOL undo = i.action == @selector(undoChange:); if (!undo && i.action != @selector(redoChange:)) return YES;
    NSUndoManager *t = self.typing; NSString *n = undo ? self.store.undoName : self.store.redoName, *verb = undo ? @"Undo" : @"Redo";
    i.title = t || !n ? verb : [NSString stringWithFormat:@"%@ %@", verb, n]; return t ? (undo ? t.canUndo : t.canRedo) : n != nil;
}
/* The size is worked out once, when the panel starts. So a new size means a new start, at the same tab; this one goes only when the other is there. */
- (void)chooseSize:(NSMenuItem *)i {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults; id old = [u objectForKey:@"PanelZoom"]; if (i.tag < 100 || i.tag > 200 || i.tag == lround(MXZoom() * 100)) return;
    [fDeviceWindowInstance.window makeFirstResponder:nil]; [_store flush]; [u setDouble:i.tag / 100.0 forKey:@"PanelZoom"]; [u synchronize];
    NSMutableArray *args = [@[@"--tab", fDeviceWindowInstance.selectedTab ?: @"Mixer"] mutableCopy];
#ifdef MX_TESTS
    if (Option(@"--settings")) [args addObjectsFromArray:@[@"--settings", Option(@"--settings")]];
#endif
    NSError *e; if ([NSWorkspace.sharedWorkspace launchApplicationAtURL:NSBundle.mainBundle.bundleURL options:NSWorkspaceLaunchNewInstance configuration:@{NSWorkspaceLaunchConfigurationArguments: args} error:&e]) { [NSApp terminate:nil]; return; }
    if (old) [u setObject:old forKey:@"PanelZoom"]; else [u removeObjectForKey:@"PanelZoom"];
    NSAlert *a = [NSAlert new]; a.messageText = @"The panel could not be opened in the new size."; a.informativeText = e.localizedDescription ?: @""; [a runModal];
}
- (void)installMenuBar {
    NSMenu *bar = [NSMenu new]; NSMenu *(^menu)(NSString *) = ^(NSString *t) { NSMenu *m = [[NSMenu alloc] initWithTitle:t]; [bar addItemWithTitle:t action:NULL keyEquivalent:@""].submenu = m; return m; };
    NSMenu *m = menu(@"OA DICE MAFW"); [m addItemWithTitle:@"Hide OA DICE MAFW" action:@selector(hide:) keyEquivalent:@"h"]; [m addItem:NSMenuItem.separatorItem]; [m addItemWithTitle:@"Quit OA DICE MAFW" action:@selector(terminate:) keyEquivalent:@"q"];
    m = menu(@"Edit"); [m addItemWithTitle:@"Undo" action:@selector(undoChange:) keyEquivalent:@"z"].target = self; [m addItemWithTitle:@"Redo" action:@selector(redoChange:) keyEquivalent:@"Z"].target = self; [m addItem:NSMenuItem.separatorItem]; [m addItemWithTitle:@"Cut" action:@selector(cut:) keyEquivalent:@"x"]; [m addItemWithTitle:@"Copy" action:@selector(copy:) keyEquivalent:@"c"]; [m addItemWithTitle:@"Paste" action:@selector(paste:) keyEquivalent:@"v"]; [m addItemWithTitle:@"Select All" action:@selector(selectAll:) keyEquivalent:@"a"];
    [bar addItemWithTitle:@"Presets" action:NULL keyEquivalent:@""].submenu = _barPresets.menu;
    m = menu(@"Window"); m.delegate = self;
    NSMenu *styles = [[NSMenu alloc] initWithTitle:@"Panel Style"]; [m addItem:NSMenuItem.separatorItem]; m.itemArray.lastObject.tag = StaysTag; [m addItemWithTitle:@"Panel Style" action:NULL keyEquivalent:@""].submenu = styles;
    for (NSString *t in @[@"Original", @"Enhanced"]) { NSMenuItem *i = [styles addItemWithTitle:t action:@selector(chooseStyle:) keyEquivalent:@""]; i.target = self; i.tag = styles.numberOfItems - 1; }
    NSMenu *sizes = [[NSMenu alloc] initWithTitle:@"Panel Size"]; [m addItemWithTitle:@"Panel Size" action:NULL keyEquivalent:@""].submenu = sizes;
    for (NSNumber *z in @[@100, @115, @130, @150, @175, @200]) {
        NSMenuItem *i = [sizes addItemWithTitle:[NSString stringWithFormat:z.intValue == 115 ? @"%@%% (Default)" : @"%@%%", z] action:@selector(chooseSize:) keyEquivalent:@""];
        i.target = self; i.tag = z.intValue; i.state = i.tag == lround(MXZoom() * 100) ? NSControlStateValueOn : NSControlStateValueOff;
    }
    [m addItem:NSMenuItem.separatorItem]; [m addItemWithTitle:@"Close" action:@selector(performClose:) keyEquivalent:@"w"]; [m addItemWithTitle:@"Minimize" action:@selector(performMiniaturize:) keyEquivalent:@"m"]; NSApp.mainMenu = bar;
}
#ifdef MX_TESTS
/* Every control's place in its tab, to compare with the nib after the window has been shown and resized. */
static void Collect(NSView *v, NSString *path, NSMutableDictionary *into) {
    int n = 0; for (NSView *s in v.subviews) { NSString *p = [path stringByAppendingFormat:@"/%d:%@", n++, s.className]; into[p] = NSStringFromRect(s.frame); if (![s isKindOfClass:NSControl.class] && ![s isKindOfClass:NSScrollView.class]) Collect(s, p, into); }
}
- (void)checkLive:(NSString *)dir {
    MXTabView *t = fDeviceWindowInstance.tabView; NSMutableDictionary *first = [NSMutableDictionary dictionary]; [fDeviceWindowInstance showWindow:self];
    for (NSTabViewItem *i in t.tabViewItems) { NSMutableDictionary *m = [NSMutableDictionary dictionary]; Collect(i.view, @"", m); first[i.label] = m; NSLog(@"%@ at start: %@", i.label, NSStringFromRect(i.view.frame)); }
    for (int round = 0; round < 2; round++) for (NSTabViewItem *i in t.tabViewItems) {
        [t selectTabViewItem:i]; [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]];
        NSMutableDictionary *m = [NSMutableDictionary dictionary]; Collect(i.view, @"", m); int moved = 0;
        for (NSString *k in m) if (![m[k] isEqual:first[i.label][k]]) { if (moved++ < 4) NSLog(@"  moved %@ %@ -> %@", k, first[i.label][k], m[k]); }
        NSLog(@"round %d %@: view %@ in tab view %@ in window %@, backing %g, %d of %d moved", round, i.label, NSStringFromRect(i.view.frame), NSStringFromSize(t.frame.size), NSStringFromSize(t.window.contentView.frame.size), t.window.backingScaleFactor, moved, (int)m.count);
        [[NSTask launchedTaskWithLaunchPath:@"/usr/sbin/screencapture" arguments:@[@"-x", @"-o", [NSString stringWithFormat:@"-l%ld", (long)t.window.windowNumber], [dir stringByAppendingFormat:@"/live-%@.png", i.label]]] waitUntilExit];
    }
    NSLog(@"screen %@", NSScreen.mainScreen.deviceDescription);
}
- (void)shoot:(NSString *)dir {
    if ([NSProcessInfo.processInfo.arguments containsObject:@"--live"]) { [self checkLive:dir]; return; }
    MXTabView *t = fDeviceWindowInstance.tabView; NSView *v = fDeviceWindowInstance.window.contentView;
    for (int style = 0; style < (fDeviceWindowInstance.deviceModel.model == PF610 ? 1 : 2); style++) for (NSTabViewItem *i in t.tabViewItems) {
        if (style && ![@[@"Mixer", @"Router"] containsObject:i.label]) continue;      /* the other two have one look */
        MXPrefs.enhanced = style; [t selectTabViewItem:i]; if (style && [i.label isEqual:@"Router"]) MXPoseMatrix(i.view);
        [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.4]]; [v layoutSubtreeIfNeeded];
        NSSize z = v.bounds.size; NSBitmapImageRep *b = [[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL pixelsWide:2 * z.width pixelsHigh:2 * z.height bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0]; b.size = z; [v cacheDisplayInRect:v.bounds toBitmapImageRep:b];
        [[b representationUsingType:NSBitmapImageFileTypePNG properties:@{}] writeToFile:[dir stringByAppendingFormat:@"/%@%@.png", [i.identifier tabKey], style ? @"-Enhanced" : @""] atomically:YES];
        printf("%s %g x %g\n", i.label.UTF8String, v.bounds.size.width, v.bounds.size.height);
    }
}
#endif
/* With the icon the panel goes on without a window, as the BeBoB one. */
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return !MXPrefs.showInMenuBar; }
- (BOOL)applicationShouldHandleReopen:(NSApplication *)a hasVisibleWindows:(BOOL)visible { if (!visible) [self openPanelAtTab:nil]; return YES; }
- (void)applicationWillTerminate:(NSNotification *)n { [_store stop]; }
@end

static int CheckUpdates(void) {
    struct { NSString *a, *b; BOOL newer; } t[] = {{@"v0.10.0", @"0.9.2", YES}, {@"0.1.0", @"0.1.0", NO}, {@"0.1", @"0.1.0", NO}, {@"v0.1.1", @"0.1.0", YES}, {@"0.0.9", @"0.1.0", NO}, {@"1.0-beta", @"0.9", YES}, {@"junk", @"0.1.0", NO}};
    int bad = 0; for (int i = 0; i < 7; i++) if (MXVersionIsNewer(t[i].a, t[i].b) != t[i].newer) { printf("WRONG: %s against %s\n", t[i].a.UTF8String, t[i].b.UTF8String); bad = 1; }
    __block BOOL done = NO; MXFindUpdate(^(MXUpdateResult r, NSString *v, NSURL *page) {
        printf("comparisons %s; have %s; %s %s %s\n", bad ? "WRONG" : "ok", MXOurVersion().UTF8String, (const char *[]){"no release", "no answer", "up to date", "newer"}[r], v.UTF8String ?: "", page.absoluteString.UTF8String ?: ""); done = YES; });
    while (!done) [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]];
    return bad;
}
int main(void) {
    @autoreleasepool { if ([NSProcessInfo.processInfo.arguments containsObject:@"--check-updates"]) return CheckUpdates(); }
    @autoreleasepool { static MXPanelAppDelegate *d; d = [MXPanelAppDelegate new]; NSApplication *a = NSApplication.sharedApplication; a.delegate = d;
#ifdef MX_TESTS
        for (NSString *s in NSProcessInfo.processInfo.arguments) if ([s hasPrefix:@"--test-"] || [s isEqual:@"--shots"]) [a setActivationPolicy:NSApplicationActivationPolicyProhibited];      /* no icon in the Dock either */
#endif
        [a run]; }
    return 0;
}
