#import "MatrixFiles.h"
#import "Matrix.h"
#import "Presets.h"
#import "../agent/ProFireModel.h"
#import "../agent/ProFireSettings.h"

/* In the format of the settings file, with the routes alone. */
static NSString *PairKey(int p) { return [NSString stringWithFormat:@"outputRoutingPair%d", p]; }
static NSMutableDictionary *General(MXDeviceModel *d) { return [d.persistent.content valueForKey:@"generalSettings"]; }
static NSArray *Strips(MXDeviceModel *d) { return [d.persistent.content valueForKey:@"channelPairs"]; }
static BOOL IsRoute(id v, int most) { return [v isKindOfClass:NSNumber.class] && ((([v intValue] >= 0) && [v intValue] <= most) || (most == PFMonoSources && [v intValue] == PFMonoNone)); }

NSDictionary *MXMatrixFrom(NSDictionary *s) {
    if (![s isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *g = [s[@"generalSettings"] isKindOfClass:NSDictionary.class] ? s[@"generalSettings"] : @{}; NSArray *strips = [s[@"channelPairs"] isKindOfClass:NSArray.class] ? s[@"channelPairs"] : @[];
    NSMutableDictionary *routes = [NSMutableDictionary dictionary]; NSMutableArray *mixer = [NSMutableArray array]; BOOL any = NO;
    for (int p = 1; p <= PFMonoOutputs / 2; p++) if (IsRoute(g[PairKey(p)], PFMonoSources / 2)) routes[PairKey(p)] = g[PairKey(p)];
    for (NSString *k in PFMonoDefaults()) if (IsRoute(g[k], PFMonoSources)) routes[k] = g[k];
    for (NSDictionary *c in strips) { NSMutableDictionary *m = [NSMutableDictionary dictionary]; if ([c isKindOfClass:NSDictionary.class]) for (NSString *k in @[@"mixerSourceL", @"mixerSourceR"]) if (IsRoute(c[k], 54)) { m[k] = c[k]; any = YES; } [mixer addObject:m]; }
    return routes.count || any ? @{@"generalSettings": routes, @"channelPairs": mixer} : nil;
}
/* A DAW input on its usual source is written with that source's number: the same file means the same routes under another channel order. */
NSDictionary *MXMatrixOf(MXDeviceModel *d) {
    NSMutableDictionary *m = [MXMatrixFrom(d.persistent.content) mutableCopy], *g = [PFMergeSettings(PFMonoDefaults(), m[@"generalSettings"]) mutableCopy];
    for (int c = 1, n = d.inputCount; c <= n; c++) g[PFInputKey(c)] = @([d sourceIn:MXRouteInputs channel:c] ?: PFMonoNone);
    m[@"generalSettings"] = g; return m;
}
static void Put(id into, NSString *k, id v) { if (v && ![[into valueForKey:k] isEqual:v]) [into setValue:v forKey:k]; }
void MXLoadMatrix(NSDictionary *m, MXDeviceModel *d) {
    NSMutableDictionary *g = General(d); NSDictionary *from = m[@"generalSettings"]; int inputs = d.inputCount; BOOL outputs = from[PairKey(1)] != nil;
    for (int p = 1; p <= PFMonoOutputs / 2; p++) Put(g, PairKey(p), from[PairKey(p)]);
    for (int c = 1; c <= PFMonoOutputs; c++) Put(g, PFOutputKey(c), from[PFOutputKey(c)] ?: (outputs ? @0 : nil));      /* M-Audio's own files know pairs only */
    for (int c = 1; c <= PFMonoInputs; c++) { NSNumber *v = from[PFInputKey(c)]; if (!v) continue; if (c <= inputs && v.intValue) [d setSource:v.intValue == PFMonoNone ? 0 : v.intValue in:MXRouteInputs channel:c]; else Put(g, PFInputKey(c), v); }
    NSArray *to = Strips(d), *strips = m[@"channelPairs"]; for (NSUInteger i = 0; i < to.count && i < strips.count; i++) for (NSString *k in @[@"mixerSourceL", @"mixerSourceR"]) Put(to[i], k, strips[i][k]);
}
void MXResetMatrix(MXDeviceModel *d, MXRouteView view) {
    NSDictionary *factory = [d valueForKey:@"factorySettings"], *g = factory[@"generalSettings"]; NSArray *to = Strips(d), *strips = factory[@"channelPairs"];
    if (view == MXRouteOutputs) for (int p = 1; p <= PFMonoOutputs / 2; p++) if (g[PairKey(p)]) [d setSourcePair:[g[PairKey(p)] intValue] ofOutputPair:p];
    if (view == MXRouteInputs) for (int c = 1; c <= PFMonoInputs; c++) Put(General(d), PFInputKey(c), @0);
    if (view == MXRouteMixer) for (NSUInteger i = 0; i < to.count && i < strips.count; i++) for (NSString *k in @[@"mixerSourceL", @"mixerSourceR"]) Put(to[i], k, strips[i][k]);
}
/* A loopback the matrix brings and that is not there yet. */
static BOOL BringsLoopback(NSDictionary *m, MXDeviceModel *d) {
    for (int c = 1; c <= PFMonoInputs; c++) { int s = [m[@"generalSettings"][PFInputKey(c)] intValue]; if (s > 28 && s <= 54 && [d sourceIn:MXRouteInputs channel:c] != s) return YES; } return NO;
}

static NSString *Folder(void) { NSString *f = PFSupportFile(@"Matrices"); [NSFileManager.defaultManager createDirectoryAtPath:f withIntermediateDirectories:YES attributes:nil error:NULL]; return f; }
static NSString *File(NSString *name) { return [Folder() stringByAppendingFormat:@"/%@.plist", name]; }
static void Tell(NSString *what) { NSAlert *a = [NSAlert new]; a.messageText = what; [a runModal]; }

@implementation MXMatrixMenu { __weak MXDeviceModel *_device; MXRouteView (^_view)(void); }
- (instancetype)initWithDevice:(MXDeviceModel *)d view:(MXRouteView (^)(void))v { if ((self = [super init])) { _device = d; _view = [v copy]; _menu = [[NSMenu alloc] initWithTitle:@"Matrix"]; _menu.delegate = self; _menu.autoenablesItems = NO; [self menuNeedsUpdate:_menu]; } return self; }      /* a pop-up button does not open an empty menu */
- (NSMenuItem *)add:(NSString *)t action:(SEL)a what:(id)w { NSMenuItem *i = [_menu addItemWithTitle:t action:a keyEquivalent:@""]; i.target = self; i.representedObject = w; return i; }
- (void)menuNeedsUpdate:(NSMenu *)m {
    [m removeAllItems]; [m addItemWithTitle:@"" action:NULL keyEquivalent:@""].hidden = YES;      /* a pull-down keeps its first item for itself */
    NSDictionary *now = MXMatrixOf(_device); NSArray *own = MXFilesIn(Folder());
    for (NSString *name in own) { NSDictionary *x = MXMatrixFrom(PFReadSettings(File(name))); NSMenuItem *i = [self add:name action:@selector(load:) what:x]; i.enabled = x != nil; i.state = [x isEqual:now]; }
    if (own.count) [m addItem:NSMenuItem.separatorItem];
    [self add:@"Save Matrix\u2026" action:@selector(save:) what:nil]; [self add:@"Load Matrix from File\u2026" action:@selector(open:) what:nil]; if (own.count) [self add:@"Show My Matrices in Finder" action:@selector(show:) what:nil];
    [m addItem:NSMenuItem.separatorItem]; [self add:[@"Reset " stringByAppendingString:@[@"Outputs", @"DAW Inputs", @"Mixer Inputs"][_view()]] action:@selector(reset:) what:@[@(_view())]]; [self add:@"Reset All Three" action:@selector(reset:) what:@[@(MXRouteOutputs), @(MXRouteInputs), @(MXRouteMixer)]];
}
- (void)load:(NSMenuItem *)i { NSDictionary *m = i.representedObject; if (!m || (BringsLoopback(m, _device) && !MXAgreeToLoopback())) return; MXLoadMatrix(m, _device); }
- (void)reset:(NSMenuItem *)i { for (NSNumber *v in i.representedObject) MXResetMatrix(_device, (MXRouteView)v.intValue); }
- (void)save:(NSMenuItem *)i {
    NSString *name = MXAskForName(@"Save the matrix", @"It keeps the routes of the outputs, the DAW inputs and the mixer inputs. Levels, ports and clock are not in it.", @"A matrix", Folder());
    if (name && ![MXMatrixOf(_device) writeToFile:File(name) atomically:YES]) Tell(@"The matrix was not saved.");
}
- (void)open:(NSMenuItem *)i {
    NSOpenPanel *o = [NSOpenPanel openPanel]; o.allowedFileTypes = @[@"plist"]; o.directoryURL = [NSURL fileURLWithPath:Folder()]; o.message = @"Choose a matrix, or a preset to take only its routes"; [NSApp activateIgnoringOtherApps:YES]; if ([o runModal] != NSModalResponseOK) return;
    NSDictionary *m = MXMatrixFrom(PFReadSettings(o.URL.path)); if (!m) { Tell(@"This file holds no ProFire routes."); return; }
    NSMenuItem *x = [NSMenuItem new]; x.representedObject = m; [self load:x];
}
- (void)show:(NSMenuItem *)i { [NSWorkspace.sharedWorkspace openURL:[NSURL fileURLWithPath:Folder()]]; }
@end
