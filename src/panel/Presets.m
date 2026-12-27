#import "Presets.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

/* Ours are for the 2626: they set its router. */
NSArray<NSDictionary *> *MXPresets(void) { static NSArray *all; if (!all) all = [NSArray arrayWithContentsOfFile:[NSBundle.mainBundle pathForResource:@"Presets" ofType:@"plist"]] ?: @[]; return all; }
static NSString *BackupFile(MXDeviceModel *d) { return PFSupportFile([NSString stringWithFormat:@"Before preset %llX.plist", [[d valueForKey:@"GUID"] unsignedLongLongValue]]); }
/* A preset that knows nothing of the mono routes means: none. Otherwise those of before would stay. */
static NSDictionary *Whole(NSDictionary *s, MXDeviceModel *d) { return s[@"generalSettings"] && d.model == PF2626 ? PFMergeSettings(@{@"generalSettings": PFMonoDefaults()}, s) : s; }
static BOOL IsActive(NSDictionary *settings, MXDeviceModel *d) { return !PFDifference(d.persistent.content, Whole(settings, d)); }

/* What the user should know before the sound changes. */
static NSString *Warnings(NSDictionary *settings, MXDeviceModel *d) {
    NSDictionary *old = d.persistent.content, *g = old[@"generalSettings"], *now = PFMergeSettings(old, Whole(settings, d)), *n = now[@"generalSettings"]; NSMutableArray *w = [NSMutableArray array], *full = [NSMutableArray array];
    NSArray *keys = @[@"1_2", @"3_4", @"5_6", @"7_8"];
    for (NSString *k in keys) if (![n[[@"masterVolumeKnobAnalogOut" stringByAppendingString:k]] boolValue]) [full addObject:[k stringByReplacingOccurrencesOfString:@"_" withString:@"/"]];
    if (full.count) [w addObject:[NSString stringWithFormat:@"Analog Out %@ will play at full level, whatever the volume knob says. Turn down what is connected there.", [full componentsJoinedByString:@", "]]];
    PFRouting a = PFMakeRouting(old, d.model, [g[@"sampleRate"] intValue]), b = PFMakeRouting(now, d.model, [n[@"sampleRate"] intValue]);
    int in = a.in[0] + a.in[1], out = a.out[0] + a.out[1], in2 = b.in[0] + b.in[1], out2 = b.out[0] + b.out[1];
    if (in != in2 || out != out2) [w addObject:[NSString stringWithFormat:@"The Mac will see %d inputs and %d outputs instead of %d and %d. Quit the DAW first.", in2, out2, in, out]];
    if (![g[@"sampleRate"] isEqual:n[@"sampleRate"]] || ![g[@"syncSource"] isEqual:n[@"syncSource"]]) [w addObject:[NSString stringWithFormat:@"The clock changes to %@, %@ kHz.", [n[@"syncSource"] intValue] == 12 ? @"Internal" : @"an external source", @([n[@"sampleRate"] intValue] / 1000.0)]];
    if (settings[PFMixerName(0)]) [w addObject:@"The five mixers get new names and levels."];
    if (settings[@"channelPairs"]) [w addObject:@"The Mixer tab gets new sources, names and levels."];
    return [w componentsJoinedByString:@"\n\n"];
}
static void Lay(NSDictionary *d, id into) {
    for (NSString *k in d) {
        id v = d[k], old = into[k];
        if ([old isKindOfClass:NSDictionary.class]) Lay(v, old);
        else if ([old isKindOfClass:NSArray.class] && [[old firstObject] isKindOfClass:NSDictionary.class]) { for (NSUInteger i = 0; i < [old count] && i < [v count]; i++) Lay(v[i], old[i]); }
        else if (![old isEqual:v]) [into setValue:v forKey:k];
    }
}
static BOOL Load(NSDictionary *settings, MXDeviceModel *d) {
    if (![d.persistent.content writeToFile:BackupFile(d) atomically:YES]) return NO;       /* no way back, no change */
    Lay(Whole(settings, d), d.persistent.content); return YES;
}
static NSDictionary *Backup(MXDeviceModel *d) {
    NSMutableDictionary *b = [PFReadSettings(BackupFile(d)) mutableCopy]; if (!b) return nil;
    NSMutableDictionary *g = [b[@"generalSettings"] mutableCopy]; [g removeObjectForKey:PFMuteKey]; b[@"generalSettings"] = g ?: @{}; return b;      /* a mute is for now, not a setting to return to */
}

/* The user's presets hold every setting of the three tabs, in the format of the settings file, which is also the original panel's. */
static NSString *Folder(MXDeviceModel *d) { NSString *f = PFSupportFile(d.model == PF610 ? @"Presets/ProFire 610" : @"Presets"); [NSFileManager.defaultManager createDirectoryAtPath:f withIntermediateDirectories:YES attributes:nil error:NULL]; return f; }
NSArray<NSString *> *MXFilesIn(NSString *folder) {
    NSMutableArray *n = [NSMutableArray array]; for (NSString *f in [NSFileManager.defaultManager contentsOfDirectoryAtPath:folder error:NULL]) if ([f.pathExtension isEqual:@"plist"] && ![f hasPrefix:@"."]) [n addObject:f.stringByDeletingPathExtension];
    return [n sortedArrayUsingSelector:@selector(localizedStandardCompare:)];
}
static NSArray<NSString *> *OwnNames(MXDeviceModel *d) { return MXFilesIn(Folder(d)); }
static NSString *OwnFile(NSString *name, MXDeviceModel *d) { return [Folder(d) stringByAppendingFormat:@"/%@.plist", name]; }
static NSString *CleanName(NSString *s) {                             /* what can be a file's name; nil if nothing is left */
    s = [[s componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"/:\n"]] componentsJoinedByString:@"-"]; s = [s stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    while ([s hasPrefix:@"."]) s = [s substringFromIndex:1]; return s.length ? [s substringToIndex:MIN(s.length, 80)] : nil;
}
/* Only what the factory settings know, and only values of the same kind: a file from anywhere may hold anything. */
static id Known(id known, id v) {
    if ([known isKindOfClass:NSDictionary.class]) {
        if (![v isKindOfClass:NSDictionary.class]) return nil;
        NSMutableDictionary *d = [NSMutableDictionary dictionary]; for (NSString *k in known) { id x = v[k] ? Known(known[k], v[k]) : nil; if (x) d[k] = x; } return d;
    }
    if ([known isKindOfClass:NSArray.class]) {
        if (![v isKindOfClass:NSArray.class] || [v count] != [known count]) return nil;
        if (![[known firstObject] isKindOfClass:NSDictionary.class]) return [[NSSet setWithArray:v] isEqual:[NSSet setWithArray:known]] ? v : nil;      /* the order of the four input blocks */
        NSMutableArray *a = [NSMutableArray array]; for (NSUInteger i = 0; i < [known count]; i++) [a addObject:Known(known[i], v[i]) ?: @{}]; return a;
    }
    Class kind = [known isKindOfClass:NSNumber.class] ? NSNumber.class : NSString.class; return [v isKindOfClass:kind] ? v : nil;
}
/* Both interfaces share names such as sampleRate, so a file is known by what only one of them has. */
static BOOL IsForOther(NSDictionary *f, MXDeviceModel *d) { NSDictionary *g = [f[@"generalSettings"] isKindOfClass:NSDictionary.class] ? f[@"generalSettings"] : @{}; return d.model == PF610 ? f[@"channelPairs"] || g[@"auxRowCount"] || g[@"activeInputsAnalog"] : f[PFMixerName(0)] || g[@"activeMixerAt192kHz1"]; }
static NSDictionary *FromFile(NSString *path, MXDeviceModel *d) { NSDictionary *f = PFReadSettings(path); f = f && !IsForOther(f, d) ? Known([d valueForKey:@"factorySettings"], f) : nil; return [f[@"generalSettings"] count] ? f : nil; }
static BOOL SaveOwn(NSString *name, MXDeviceModel *d) { NSDictionary *s = Known([d valueForKey:@"factorySettings"], d.persistent.content); return [s writeToFile:OwnFile(name, d) atomically:YES]; }      /* the mute is not in it */
static NSDictionary *Factory(MXDeviceModel *d) { return PFMergeSettings([d valueForKey:@"factorySettings"], @{@"generalSettings": @{PFMuteKey: @0}}); }

NSString *MXAskForName(NSString *title, NSString *text, NSString *kind, NSString *folder) {
    NSAlert *a = [NSAlert new]; a.messageText = title; a.informativeText = text;
    NSTextField *t = [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, 260, 24)]; t.placeholderString = @"Name"; a.accessoryView = t; a.window.initialFirstResponder = t; [a addButtonWithTitle:@"Save"]; [a addButtonWithTitle:@"Cancel"];
    [NSApp activateIgnoringOtherApps:YES]; if ([a runModal] != NSAlertFirstButtonReturn) return nil;
    NSString *name = CleanName(t.stringValue); if (!name) { NSBeep(); return nil; }
    if ([NSFileManager.defaultManager fileExistsAtPath:[folder stringByAppendingFormat:@"/%@.plist", name]]) {
        NSAlert *r = [NSAlert new]; r.messageText = [NSString stringWithFormat:@"Replace \u201c%@\u201d?", name]; r.informativeText = [kind stringByAppendingString:@" with this name exists already."]; [r addButtonWithTitle:@"Replace"]; [r addButtonWithTitle:@"Cancel"]; if ([r runModal] != NSAlertFirstButtonReturn) return nil;
    }
    return name;
}

@implementation MXPresetMenu { MXPanelWindowController *(^_window)(void); }
- (instancetype)initWithWindow:(MXPanelWindowController *(^)(void))w { if ((self = [super init])) { _window = [w copy]; _menu = [[NSMenu alloc] initWithTitle:@"Presets"]; _menu.delegate = self; _menu.autoenablesItems = NO; } return self; }
- (NSMenuItem *)add:(NSString *)t action:(SEL)a what:(id)w { NSMenuItem *i = [_menu addItemWithTitle:t action:a keyEquivalent:@""]; i.target = self; i.representedObject = w; return i; }
- (void)menuNeedsUpdate:(NSMenu *)m {
    [m removeAllItems]; MXDeviceModel *d = _window().deviceModel; NSDictionary *b = d ? Backup(d) : nil;
    BOOL ours = d.model != PF610; NSString *tabs = ours ? @"Mixer, Router and Settings tabs" : @"mixers and the Settings tab";
    if (ours) for (NSDictionary *p in MXPresets()) { NSMenuItem *i = [self add:p[@"name"] action:@selector(load:) what:p]; i.enabled = d != nil; i.state = d && IsActive(p[@"settings"], d); i.toolTip = p[@"summary"]; }
    NSArray *own = OwnNames(d); if (own.count && ours) [m addItem:NSMenuItem.separatorItem];
    for (NSString *name in own) { NSDictionary *s = d ? FromFile(OwnFile(name, d), d) : nil; NSMenuItem *i = [self add:name action:@selector(load:) what:@{@"name": name, @"summary": [NSString stringWithFormat:@"Your own preset, with every setting of the %@.", tabs], @"settings": s ?: @{}}]; i.enabled = s != nil; i.state = s && IsActive(s, d); }
    if (m.numberOfItems) [m addItem:NSMenuItem.separatorItem]; [self add:@"Save Preset\u2026" action:@selector(save:) what:nil].enabled = d != nil; [self add:@"Load Preset from File\u2026" action:@selector(open:) what:nil].enabled = d != nil;
    if (own.count) [self add:@"Show My Presets in Finder" action:@selector(show:) what:nil];
    [m addItem:NSMenuItem.separatorItem]; [self add:@"Reset to Factory Settings\u2026" action:@selector(load:) what:@{@"name": @"the factory settings", @"summary": [NSString stringWithFormat:@"Everything in the %@ goes back to M-Audio's own values, standalone mode included.", tabs], @"settings": d ? Factory(d) : @{}}].enabled = d != nil;
    [self add:@"Back to Before the Preset" action:@selector(load:) what:@{@"name": @"the settings from before the preset", @"summary": @"Everything goes back to how it was when the last preset was loaded.", @"settings": b ?: @{}}].enabled = b && !IsActive(b, d);
    if (!ours) return;
    [m addItem:NSMenuItem.separatorItem]; NSMenu *guides = [NSMenu new]; [m addItemWithTitle:@"Routing Guides (PDF)" action:NULL keyEquivalent:@""].submenu = guides;
    for (NSDictionary *p in MXPresets()) { NSMenuItem *i = [guides addItemWithTitle:p[@"name"] action:@selector(guide:) keyEquivalent:@""]; i.target = self; i.representedObject = p[@"guide"]; }
}
- (void)load:(NSMenuItem *)i {
    MXPanelWindowController *w = _window(); NSDictionary *p = i.representedObject; NSAlert *a = [NSAlert new]; a.messageText = [NSString stringWithFormat:@"Load \u201c%@\u201d?", p[@"name"]];
    NSString *warn = Warnings(p[@"settings"], w.deviceModel); a.informativeText = warn.length ? [NSString stringWithFormat:@"%@\n\n%@", p[@"summary"], warn] : p[@"summary"];
    [a addButtonWithTitle:@"Load"]; [a addButtonWithTitle:@"Cancel"]; [NSApp activateIgnoringOtherApps:YES]; if ([a runModal] != NSAlertFirstButtonReturn) return;
    if (!Load(p[@"settings"], w.deviceModel)) { NSAlert *e = [NSAlert new]; e.messageText = @"The preset was not loaded."; e.informativeText = @"The settings of now could not be kept, so there would be no way back."; [e runModal]; }
}
- (void)save:(NSMenuItem *)i {
    MXDeviceModel *d = _window().deviceModel; NSString *name = MXAskForName(@"Save the settings as a preset", [NSString stringWithFormat:@"It keeps everything in the %@ as it is now.", d.model == PF610 ? @"mixers and the Settings tab" : @"Mixer, Router and Settings tabs"], @"A preset", Folder(d));
    if (name && !SaveOwn(name, d)) { NSAlert *e = [NSAlert new]; e.messageText = @"The preset was not saved."; [e runModal]; }
}
- (void)open:(NSMenuItem *)i {
    NSOpenPanel *o = [NSOpenPanel openPanel]; o.allowedFileTypes = @[@"plist"]; o.directoryURL = [NSURL fileURLWithPath:Folder(_window().deviceModel)]; o.message = @"Choose a preset or a settings file"; [NSApp activateIgnoringOtherApps:YES]; if ([o runModal] != NSModalResponseOK) return;
    NSDictionary *s = FromFile(o.URL.path, _window().deviceModel); if (!s) { NSAlert *e = [NSAlert new]; e.messageText = [NSString stringWithFormat:@"This file holds no settings of a %@.", _window().deviceModel.displayName]; [e runModal]; return; }
    NSMenuItem *x = [NSMenuItem new]; x.representedObject = @{@"name": o.URL.lastPathComponent.stringByDeletingPathExtension, @"summary": @"Settings from a file.", @"settings": s}; [self load:x];
}
- (void)show:(NSMenuItem *)i { [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:Folder(_window().deviceModel)]]; }
- (void)guide:(NSMenuItem *)i { NSString *f = [NSBundle.mainBundle pathForResource:i.representedObject ofType:nil inDirectory:@"Routing guides"]; if (!f || ![NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:f]]) NSBeep(); }
@end

#pragma mark Test

int MXTestPresets(MXPanelWindowController *w) {
    __block int n = 0, bad = 0; void (^is)(NSString *, BOOL) = ^(NSString *what, BOOL ok) { n++; if (!ok) { bad++; printf("WRONG %s\n", what.UTF8String); } };
    MXDeviceModel *d = w.deviceModel; [d setValue:@0x7e57 forKey:@"GUID"]; unlink(BackupFile(d).fileSystemRepresentation); MXPresetMenu *pm = [[MXPresetMenu alloc] initWithWindow:^{ return w; }];
    /* Sources of analog out 1-8, ADAT A 1 and 8, ADAT B 1 and 8, coax 1, then the channels in and out: the unit's numbers, worked out by hand. b0-bf: computer 1-16, c0: 17-; 20: Mixer Out; 22, 24, 26: aux 1 to 3; fe and ff: nothing, left and right. */
    static const int want[6][15] = {
        {0xb0, 0xb1, 0xb0, 0xb1, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xbf, 0xc0, 0xc7, 0xb0, 26, 26}, {0x22, 0x23, 0x24, 0x25, 0x20, 0x21, 0x26, 0x27, 0xb8, 0xbf, 0xc0, 0xc7, 0x20, 26, 26},
        {0xb0, 0xb1, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xbf, 0xfe, 0xff, 0xfe, 10, 16}, {0xb0, 0xb1, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xbf, 0xc0, 0xc7, 0xfe, 10, 24},
        {0xb0, 0xb1, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xbf, 0xfe, 0xff, 0xfe, 16, 16}, {0xb0, 0xb1, 0xb2, 0xb3, 0xb4, 0xb5, 0xb6, 0xb7, 0xb8, 0xbf, 0xc0, 0xc7, 0xfe, 24, 24}};
    static const uint32_t outs[13] = {0x50, 0x51, 0x52, 0x53, 0x54, 0x55, 0x56, 0x57, 0x10, 0x17, 0x18, 0x1f, 0x00}, knobs[6] = {3, 4, 0, 0, 0, 0};
    is(@"six presets", MXPresets().count == 6); NSDictionary *start = CFBridgingRelease(CFPropertyListCreateDeepCopy(NULL, (__bridge CFPropertyListRef)d.persistent.content, 0));
    for (int i = 0; i < 6 && i < (int)MXPresets().count; i++) {
        NSDictionary *p = MXPresets()[i]; NSString *name = p[@"name"]; is([name stringByAppendingString:@": loads"], Load(p[@"settings"], d)); NSDictionary *s = d.persistent.content;
        PFRouting r = PFMakeRouting(s, PF2626, 48000); uint32_t app[4]; PFMakeApplication(s, app); is([name stringByAppendingString:@": knob"], app[0] == knobs[i]);
        for (int k = 0; k < 13; k++) { int src = -1; for (uint32_t x = 0; x < r.count; x++) if ((r.route[x] & 0xff) == outs[k]) src = r.route[x] >> 8; is([NSString stringWithFormat:@"%@: output %x gets %x", name, outs[k], src], src == want[i][k]); }
        is([name stringByAppendingString:@": channels"], (int)(r.in[0] + r.in[1]) == want[i][13] && (int)(r.out[0] + r.out[1]) == want[i][14]); is([name stringByAppendingString:@": 48 kHz, own clock"], [s[@"generalSettings"][@"sampleRate"] intValue] == 48000 && [s[@"generalSettings"][@"syncSource"] intValue] == 12);
        [pm menuNeedsUpdate:pm.menu]; int on = 0; for (NSMenuItem *m in pm.menu.itemArray) on += m.state; is([name stringByAppendingString:@": the only one checked"], on == 1 && [pm.menu itemAtIndex:i].state); is([name stringByAppendingString:@": standalone untouched"], [s[@"generalSettings"][@"standaloneSyncSource"] isEqual:start[@"generalSettings"][@"standaloneSyncSource"]]);
        is([name stringByAppendingString:@": has its guide"], [NSBundle.mainBundle pathForResource:p[@"guide"] ofType:nil inDirectory:@"Routing guides"] != nil);
        if (i == 1) {
            static uint32_t q[PFMixerSize]; PFMakeMixer(s, PF2626, 48000, q); uint32_t (^c)(int, int) = ^(int out, int in) { return q[out * PFMixerInputs + in]; };
            is(@"cue: in 1 in the main mix and in all three cues, alike", c(0, 0) > 5000 && c(0, 0) == c(2, 0) && c(2, 0) == c(4, 0) && c(4, 0) == c(6, 0)); is(@"cue: not in aux 4", c(8, 0) < 2);
            is(@"cue: click in the cues only", c(0, 14) == 0 && c(1, 15) == 0 && c(2, 14) > 3000 && c(7, 15) > 3000); is(@"cue: DAW mix at 0 dB, stereo", c(0, 16) == 0x4000 && c(1, 17) == 0x4000 && c(1, 16) == 0 && c(2, 16) == 0x4000);
            int src = 0; for (uint32_t x = 0; x < r.count; x++) if ((r.route[x] & 0xff) == 0x2e) src = r.route[x] >> 8; is(@"cue: the click is computer 3", src == 0xb2);
        }
        if (i == 2) { is(@"the 16 warns of the channels", [Warnings(MXPresets()[0][@"settings"], d) containsString:@"26 inputs and 26 outputs instead of 10 and 16"]); is(@"and of full level", [Warnings(p[@"settings"], d) containsString:@"1/2, 3/4, 5/6, 7/8 will play at full level"]); }
        if (i == 0) { is(@"the way back", IsActive(Backup(d), d) == NO); Lay(Backup(d), d.persistent.content); is(@"leads to the start", !PFDifference(d.persistent.content, start) && !PFDifference(start, d.persistent.content)); }
    }
    /* The user's own, under a name nobody has. */
    NSString *mine = [NSString stringWithFormat:@"panel test %d", getpid()]; NSMutableDictionary *g = d.persistent.content[@"generalSettings"], *strip = d.persistent.content[@"channelPairs"][3];
    [g setValue:@30 forKey:@"outputRoutingPair4"]; [g setValue:@(1) forKey:PFMuteKey]; [strip setValue:@-12.5f forKey:@"levelR"]; [strip setValue:@"Vox / 1" forKey:@"labelL"]; is(@"saves", SaveOwn(mine, d)); is(@"is listed", [OwnNames(d) containsObject:mine]);
    is(@"reset", Load(Factory(d), d) && [g[@"outputRoutingPair1"] intValue] == 35 && [g[@"outputRoutingPair4"] intValue] == 18 && [strip[@"levelR"] doubleValue] == 0 && [strip[@"labelL"] isEqual:@"7"] && [g[PFMuteKey] intValue] == 0 && [g[@"masterVolumeKnobAnalogOut1_2"] intValue] == 1);
    [pm menuNeedsUpdate:pm.menu]; is(@"reset is known as it is", IsActive(Factory(d), d) && ![pm.menu itemWithTitle:mine].state); NSDictionary *back = FromFile(OwnFile(mine, d), d);
    is(@"loads", back && Load(back, d) && [g[@"outputRoutingPair4"] intValue] == 30 && [strip[@"levelR"] doubleValue] == -12.5 && [strip[@"labelL"] isEqual:@"Vox / 1"]); is(@"a saved preset never mutes", [g[PFMuteKey] intValue] == 0); [pm menuNeedsUpdate:pm.menu]; is(@"is checked", [pm.menu itemWithTitle:mine].state == 1);
    is(@"and the reset can be undone", IsActive(Backup(d), d) == NO); is(@"names", [CleanName(@" ../a/b ") isEqual:@"-a-b"] && !CleanName(@"  ") && !CleanName(@"..."));
    [@{@"generalSettings": @{@"outputRoutingPair1": @"x", @"outputRoutingPair2": @20, @"inputChannelOrdering": @[@1, @1, @1, @1], @"junk": @1}, @"channelPairs": @5} writeToFile:OwnFile(mine, d) atomically:YES]; NSDictionary *odd = FromFile(OwnFile(mine, d), d);
    is(@"of a damaged file only what makes sense", [odd isEqual:@{@"generalSettings": @{@"outputRoutingPair2": @20}}]); [@{@"other": @1} writeToFile:OwnFile(mine, d) atomically:YES]; is(@"another program's file", !FromFile(OwnFile(mine, d), d)); unlink(OwnFile(mine, d).fileSystemRepresentation);
    [d setSource:30 in:MXRouteOutputs channel:1]; [d setSource:29 in:MXRouteInputs channel:3]; is(@"mono routes: not the preset any more", !IsActive(MXPresets()[0][@"settings"], d) && SaveOwn(mine, d)); [g setValue:@12 forKey:@"syncSource"];
    is(@"a preset without any takes them away", Load(MXPresets()[0][@"settings"], d) && [d sourceIn:MXRouteOutputs channel:1] == 29 && [d sourceIn:MXRouteInputs channel:3] == 3 && IsActive(MXPresets()[0][@"settings"], d));
    is(@"the user's own keep them", Load(FromFile(OwnFile(mine, d), d), d) && [d sourceIn:MXRouteOutputs channel:1] == 30 && [d sourceIn:MXRouteInputs channel:3] == 29); unlink(OwnFile(mine, d).fileSystemRepresentation);
    unlink(BackupFile(d).fileSystemRepresentation); printf("presets: %d checks, %d wrong\n", n, bad); return bad != 0;
}
