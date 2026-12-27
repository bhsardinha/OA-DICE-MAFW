#import "Test610.h"
#import "Mixer.h"
#import "Presets.h"
#import "Status.h"
#import "Store.h"
#import "Window.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

@interface NSObject (MXTest610) - (id)testPart:(NSString *)outlet strip:(int)n; - (void)copy:(id)x; - (void)paste:(id)x; - (void)userSet:(double)v; - (void)resetMenus; @end

@interface MXTest610Owner : NSObject <MXStatusOwner> @property (nonatomic, strong) MXDeviceModel *deviceModel; @property (nonatomic) BOOL connected; @property (nonatomic, copy) NSString *tab; @property (nonatomic, strong) NSMenu *presetsMenu; @end
@implementation MXTest610Owner
- (void)openPanelAtTab:(NSString *)t { _tab = t; }
- (void)presentationChanged {}
@end

int MXTest610(id controller, NSString *settings, NSString *memory) {
    PFUseOwnPeaks(); MXPanelWindowController *w = controller; MXDeviceModel *d = w.deviceModel; NSArray<NSTabViewItem *> *tabs = w.tabView.tabViewItems; __block int n = 0, bad = 0;
    void (^is)(const char *, double, double) = ^(const char *what, double got, double want) { n++; if (fabs(got - want) > 0.001) { bad++; printf("WRONG %s: %g, expected %g\n", what, got, want); } };
    void (^wait)(double) = ^(double s) { [NSRunLoop.currentRunLoop runUntilDate:[NSDate dateWithTimeIntervalSinceNow:s]]; };
    if (d.model != PF610 || tabs.count != 7) { printf("not the panel of a 610: model %d, %lu tabs\n", d.model, (unsigned long)tabs.count); return 1; }
    NSMutableDictionary *g = d.persistent.content[@"generalSettings"]; void (^set)(NSString *, id) = ^(NSString *k, id v) { [g setValue:v forKey:k]; };
    NSArray *keys = @[@"mixer12", @"mixer34", @"mixer56", @"mixer78", @"mixer910", @"Settings", @"About"]; for (int i = 0; i < 7; i++) is("the tabs, in the original's order", [[tabs[i].identifier tabKey] isEqual:keys[i]], 1);
    is("none of the 2626's own settings", g[@"openAudioOutput1"] || g[@"openAudioInput1"] || g[@"auxRowCount"], 0);
    is("all tabs fit", NSMaxX([w.tabView labelRectForItem:tabs[6]]) < w.tabView.bounds.size.width, 1);

    MXSettingsStore *s = memory ? [[MXSettingsStore alloc] initWithDevice:d path:settings] : nil;      /* from the start: it only writes what changes after it */
    set(@"sampleRate", @48000); set(@"metersOnlyView", @0);
    for (int i = 0; i < 5; i++) {
        MXTabItemController *c = tabs[i].identifier; [w.tabView selectTabViewItem:tabs[i]]; NSMutableDictionary *p = [d mixer:i][@"channelPairs"][2], *other = [d mixer:(i + 1) % 5][@"channelPairs"][2]; is("eight pairs", [[d mixer:i][@"channelPairs"] count], 8);
        [p setValue:@0 forKey:@"link"]; [other setValue:@-3 forKey:@"levelL"]; [[c testPart:@"fFaderL" strip:2] userSet:-10 - i]; is("a fader writes to its own mixer", [p[@"levelL"] doubleValue], -10 - i); is("and to no other", [other[@"levelL"] doubleValue], -3);
        is("the tab has the mixer's name", [tabs[i].label isEqual:[d mixer:i][@"generalSettings"][@"monitorName"]], 1); is("it is on", ((MXTabItem *)tabs[i]).disabledBecause == nil, 1);
        is("its channels' names", [[[c testPart:@"fChannelLabelL" strip:2] stringValue] isEqual:g[@"mixerLabelSPDIFIn1"]], 1); is("S/PDIF has sides", [[[c testPart:@"fChannelStaticLabelL" strip:2] stringValue] isEqual:@"L"], 1);
        is("the output's name", [[[c testPart:@"fChannelLabelL" strip:99] stringValue] isEqual:g[[@"mixerLabelMonitor" stringByAppendingString:[keys[i] substringFromIndex:5]]]], 1);
    }
    /* Names. */
    MXTabItemController *one = tabs[0].identifier, *three = tabs[2].identifier; [w.tabView selectTabViewItem:tabs[0]];
    [[d mixer:2][@"generalSettings"] setValue:@"Drummer" forKey:@"monitorName"]; is("a new name on the tab", [tabs[2].label isEqual:@"Drummer"], 1);
    id hardware = tabs[5].identifier; NSPopUpButton *b1 = [hardware valueForKey:@"fActiveMixer1Button"]; is("and in Settings", [[b1 itemAtIndex:2].title isEqual:@"Drummer"], 1);
    set(@"mixerLabelAnalogIn1", @"Voice"); is("a channel has one name in all mixers", [[[three testPart:@"fChannelLabelL" strip:0] stringValue] isEqual:@"Voice"], 1);
    /* Copy and paste. Not on the user's pasteboard. */
    MXMixerPasteboard = @"com.openaudio.dice.test"; NSDictionary *(^plain)(int) = ^NSDictionary *(int i) { return @{@"c": [NSPropertyListSerialization dataWithPropertyList:[d mixer:i][@"channelPairs"] format:NSPropertyListXMLFormat_v1_0 options:0 error:NULL]}; };
    [[d mixer:2][@"masterMixPair"] setValue:@-7 forKey:@"levelL"]; is("two different mixers", [plain(0) isEqual:plain(2)], 0); [one copy:nil]; [three paste:nil]; is("pasted, all of it", [plain(0) isEqual:plain(2)], 1);
    is("but not the output", [[d mixer:2][@"masterMixPair"][@"levelL"] doubleValue], -7); is("nor the name", [tabs[2].label isEqual:@"Drummer"], 1); [[NSPasteboard pasteboardWithName:MXMixerPasteboard] releaseGlobally];
    /* Above 96 kHz two mixers work. */
    set(@"activeMixerAt192kHz1", @0); set(@"activeMixerAt192kHz2", @1); is("the other menu's mixer is not to be chosen", [b1 itemAtIndex:1].enabled, 0); is("a free one is", [b1 itemAtIndex:2].enabled, 1);
    is("no choice below", [[hardware valueForKey:@"activeMixerMenuEnabled"] boolValue], 0); set(@"sampleRate", @192000); is("a choice at 192", [[hardware valueForKey:@"activeMixerMenuEnabled"] boolValue], 1);
    int on = 0; for (int i = 0; i < 5; i++) on += ((MXTabItem *)tabs[i]).disabledBecause == nil; is("two at 192 kHz", on, 2); is("the others' faders are off", [[three testPart:@"fFaderL" strip:0] isEnabled], 0); is("the first's are on", [[one testPart:@"fFaderL" strip:0] isEnabled], 1);
    set(@"activeMixerAt192kHz2", @2); is("the third chosen", [[three testPart:@"fFaderL" strip:0] isEnabled], 1); is("the reason", [((MXTabItem *)tabs[1]).disabledBecause containsString:@"192 kHz"], 1);
    set(@"sampleRate", @96000); on = 0; for (int i = 0; i < 5; i++) on += ((MXTabItem *)tabs[i]).disabledBecause == nil; is("five at 96 kHz", on, 5); set(@"sampleRate", @48000);
    /* Meters only. */
    [w.tabView selectTabViewItem:tabs[0]]; CGFloat high = one.idealSize.height, window = w.window.frame.size.height; NSView *fader = [one testPart:@"fFaderL" strip:0], *name = [one testPart:@"fChannelLabelL" strip:0]; NSRect was = name.frame;
    set(@"metersOnlyView", @1); is("lower by the controls", high - one.idealSize.height, 259); is("the window too, but for rounding", fabs(window - w.window.frame.size.height - MXZ(259)) <= 1, 1); is("no fader", fader.isHidden, 1); is("the name stays", name.isHidden, 0);
    set(@"metersOnlyView", @0); is("the window as before", w.window.frame.size.height, window); is("the fader is back", fader.isHidden, 0); is("the name where it was", NSEqualRects(was, name.frame), 1);

    /* A double click on a tab, a new name, Tab to the next one. */
    [w showWindow:nil]; NSTextField *(^field)(void) = ^NSTextField *{ for (NSView *v in w.tabView.subviews) if ([v.className isEqual:@"MXTabNameField"]) return (id)v; return nil; }; NSString *second = tabs[1].label;
    ((MXTabItem *)tabs[0]).rename(); NSTextView *e = (id)[field() currentEditor]; wait(0.2); is("a tab can be typed in, and stays so", e != nil && field().currentEditor == e, 1); [e insertText:@"Main" replacementRange:NSMakeRange(0, e.string.length)]; [e doCommandBySelector:@selector(insertTab:)]; wait(0.2);
    is("the tab's new name", [tabs[0].label isEqual:@"Main"], 1); is("Tab goes to the next", [[field() stringValue] isEqual:second], 1); e = (id)[field() currentEditor]; [e insertText:@"Nothing" replacementRange:NSMakeRange(0, e.string.length)]; [e doCommandBySelector:@selector(cancelOperation:)]; wait(0.2);
    is("Escape keeps the name", [tabs[1].label isEqual:second], 1); is("and closes the field", field() == nil, 1);
    /* The menu bar icon's menu. */
    MXTest610Owner *o = [MXTest610Owner new]; o.deviceModel = d; o.connected = YES; o.presetsMenu = [NSMenu new]; MXStatusMenu *icon = [MXStatusMenu new]; icon.owner = o; NSMenu *m = icon.menu; void (^again)(void) = ^{ [(id<NSMenuDelegate>)icon menuNeedsUpdate:m]; }; again();
    void (^pick)(NSString *) = ^(NSString *t) { NSInteger i = [m indexOfItemWithTitle:t]; if (i >= 0) [m performActionForItemAtIndex:i]; again(); }; int faders = 0; for (NSMenuItem *i in m.itemArray) faders += i.view != nil;
    is("five faders in the icon's menu", faders, 5); is("no Router there", [m indexOfItemWithTitle:@"Router"], -1); is("no Output Sources", [m indexOfItemWithTitle:@"Output Sources"], -1); pick(@"Drummer"); is("opens the renamed tab", [o.tab isEqual:@"mixer56"], 1);
    NSDictionary *out = [d mixer:2][@"masterMixPair"]; pick(@"Mute Drummer"); is("mutes that mixer", [out[@"muteL"] boolValue] && [out[@"muteR"] boolValue], 1); is("and no other", [[d mixer:1][@"masterMixPair"][@"muteL"] boolValue], 0); pick(@"Mute Drummer"); is("and back", [out[@"muteL"] boolValue], 0);
    set(@"activeMixerAt192kHz2", @1); set(@"sampleRate", @192000); again(); is("no mute for one that is off", [m itemWithTitle:@"Mute Drummer"].enabled, 0); is("Main has it", [m itemWithTitle:@"Mute Main"].enabled, 1); set(@"sampleRate", @48000);
    is("Enhanced is gray", [[m itemWithTitle:@"Panel Style"].submenu itemWithTitle:@"Enhanced"].enabled, 0);
    /* Presets; files only in a made-up home. */
    if (getenv("CFFIXED_USER_HOME")) {
        NSString *dir = PFSupportFile(@"Presets/ProFire 610"); [NSFileManager.defaultManager createDirectoryAtPath:dir withIntermediateDirectories:YES attributes:nil error:NULL];
        [@{@"generalSettings": @{@"sampleRate": @44100, @"auxRowCount": @3}} writeToFile:[dir stringByAppendingString:@"/A 2626.plist"] atomically:YES]; [@{@"generalSettings": @{@"activeMixerAt192kHz1": @3}} writeToFile:[dir stringByAppendingString:@"/A 610.plist"] atomically:YES];
        MXPresetMenu *pm = [[MXPresetMenu alloc] initWithWindow:^{ return w; }]; [pm menuNeedsUpdate:pm.menu]; NSMenu *x = pm.menu; is("the 2626's file is refused", [x itemWithTitle:@"A 2626"].enabled, 0); is("the 610's is not", [x itemWithTitle:@"A 610"].enabled, 1);
        BOOL ours = NO; for (NSDictionary *q in MXPresets()) ours |= [x indexOfItemWithTitle:q[@"name"]] >= 0; is("none of the 2626's presets", ours, 0);
    }

    if (memory) {                                                    /* the whole way, to the registers of the unit made of memory */
        enum { Quads = 0x4000, Global = 0x0a, RateAt = Global + 0x5c / 4 }; __block NSData *m = nil;
        BOOL (^reaches)(int) = ^BOOL(int rate) {
            uint32_t want[PFMixerSize]; PFMakeMixer(d.persistent.content, PF610, rate, want); PFRouting r = PFMakeRouting(d.persistent.content, PF610, rate);
            for (int i = 0; i < 40; i++) {
                wait(0.2); m = [NSData dataWithContentsOfFile:memory]; if (m.length != 2 * Quads * 4 + 16) continue; const uint32_t *q = m.bytes; BOOL ok = q[Quads + RateAt] == (uint32_t)rate && !memcmp(q + q[4] + 1, want, sizeof want);
                for (uint32_t k = 0; ok && k < r.count; k++) ok = (q[q[6] + k] & 0xffff) == r.route[k];
                if (ok) return YES;
            }
            return NO;
        };
        [w showWindow:nil];
        double low = -20; for (int i = 0; i < 5; i++) { [[tabs[i].identifier testPart:@"fFaderL" strip:4] userSet:low - i]; } [s flush]; is("five faders reach the unit", reaches(48000), 1);
        [[one testPart:@"fMuteButtonL" strip:4] performClick:nil]; [s flush]; is("a mute does", reaches(48000), 1);
        set(@"sampleRate", @192000); [s flush]; is("192 kHz with two mixers", reaches(192000), 1); set(@"activeMixerAt192kHz1", @4); [s flush]; is("another active mixer", reaches(192000), 1);
        set(@"sampleRate", @44100); [s flush]; is("back at 44.1", reaches(44100), 1); is("nothing written outside what is allowed", m.length ? ((const uint32_t *)m.bytes)[2 * Quads + 1] : 99, 0); [s stop];
    }
    printf("610: %d checks, %d wrong%s\n", n, bad, memory ? ", with the Agent" : ""); return bad != 0;
}
