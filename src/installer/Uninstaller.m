/* Uninstall OA DICE MAFW: one window. It asks for the administrator's password with the system's own dialog and runs the uninstall.sh inside this application, so it
   works even if the installed copy is gone. --dry-run: shows every step and changes nothing. In Objective-C because macOS 10.13 has no Swift libraries. */
#import <Cocoa/Cocoa.h>
@interface Uninstaller : NSObject <NSApplicationDelegate> @end
@implementation Uninstaller { NSWindow *_w; NSButton *_go, *_cancel; NSProgressIndicator *_bar; NSTextField *_status; NSString *_file, *_last; NSTimer *_poll; BOOL _dry, _busy; }
static NSString *Quoted(NSString *s) { return [NSString stringWithFormat:@"'%@'", [s stringByReplacingOccurrencesOfString:@"'" withString:@"'\\''"]]; }
- (void)applicationDidFinishLaunching:(NSNotification *)n {
    _dry = [NSProcessInfo.processInfo.arguments containsObject:@"--dry-run"];
    _w = [[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 500, 300) styleMask:NSWindowStyleMaskTitled | NSWindowStyleMaskClosable backing:NSBackingStoreBuffered defer:NO];
    _w.title = _dry ? @"Uninstall OA DICE MAFW (dry run: nothing is removed)" : @"Uninstall OA DICE MAFW"; _w.releasedWhenClosed = NO; NSView *v = _w.contentView;
    NSTextField *title = [NSTextField labelWithString:@"Remove the ProFire driver and control panel?"]; title.font = [NSFont boldSystemFontOfSize:16]; title.frame = NSMakeRect(24, 254, 452, 24); [v addSubview:title];
    NSTextField *text = [NSTextField wrappingLabelWithString:@"Quit any audio or MIDI application that uses the interface first.\n\nThis removes the driver, the ProFire Agent, the OA DICE MAFW panel and the ProFire MIDI driver.\n\nThese stay: your settings and presets, and OA BeBoB MAFW if you have it."];
    text.frame = NSMakeRect(24, 112, 452, 132); [v addSubview:text];
    _status = [NSTextField labelWithString:@""]; _status.frame = NSMakeRect(24, 84, 452, 18); _status.textColor = NSColor.secondaryLabelColor; [v addSubview:_status];
    _bar = [[NSProgressIndicator alloc] initWithFrame:NSMakeRect(24, 60, 452, 20)]; _bar.indeterminate = NO; _bar.hidden = YES; [v addSubview:_bar];
    _go = [NSButton buttonWithTitle:_dry ? @"Dry Run" : @"Uninstall" target:self action:@selector(run:)]; _go.frame = NSMakeRect(372, 16, 108, 32); _go.keyEquivalent = @"\r"; [v addSubview:_go];
    _cancel = [NSButton buttonWithTitle:@"Cancel" target:NSApp action:@selector(terminate:)]; _cancel.frame = NSMakeRect(262, 16, 108, 32); _cancel.keyEquivalent = @"\033"; [v addSubview:_cancel];
    [_w center]; [_w makeKeyAndOrderFront:nil]; [NSApp activateIgnoringOtherApps:YES];
    if (_dry && [NSProcessInfo.processInfo.arguments containsObject:@"--start"]) [self performSelector:@selector(run:) withObject:nil afterDelay:0.5];
}
- (BOOL)applicationShouldTerminateAfterLastWindowClosed:(NSApplication *)a { return YES; }
- (NSApplicationTerminateReply)applicationShouldTerminate:(NSApplication *)a { return _busy ? NSTerminateCancel : NSTerminateNow; }
- (void)read {
    NSString *line = [[[NSString stringWithContentsOfFile:_file encoding:NSUTF8StringEncoding error:NULL] stringByTrimmingCharactersInSet:NSCharacterSet.newlineCharacterSet] componentsSeparatedByString:@"\n"].lastObject;
    NSRange bar = [line rangeOfString:@"|"]; if (!line || bar.location == NSNotFound) return;
    _bar.doubleValue = line.doubleValue; _last = [line substringFromIndex:NSMaxRange(bar)]; _status.stringValue = _last;
}
- (void)run:(id)sender {
    NSString *script = [NSBundle.mainBundle pathForResource:@"uninstall" ofType:@"sh"]; if (!script) { [self end:NO text:@"The uninstall script is missing from this application."]; return; }
    _busy = YES; _go.enabled = _cancel.enabled = NO; _bar.hidden = NO; _status.stringValue = _dry ? @"Dry run…" : @"Waiting for the administrator's password…";
    _file = [NSTemporaryDirectory() stringByAppendingPathComponent:[NSString stringWithFormat:@"oa-dice-uninstall-%d.txt", getpid()]]; [NSFileManager.defaultManager createFileAtPath:_file contents:nil attributes:nil];
    _poll = [NSTimer scheduledTimerWithTimeInterval:0.1 target:self selector:@selector(read) userInfo:nil repeats:YES];
    NSString *command = [NSString stringWithFormat:@"/bin/bash %@ --progress %@%@", Quoted(script), Quoted(_file), _dry ? @" --dry-run" : @""];
    NSTask *t = [NSTask new]; NSPipe *err = [NSPipe pipe]; t.standardError = err; t.standardOutput = _dry ? NSFileHandle.fileHandleWithStandardOutput : NSFileHandle.fileHandleWithNullDevice;
    if (_dry) { t.launchPath = @"/bin/bash"; t.arguments = @[@"-c", command]; }
    else {
        NSString *s = [[command stringByReplacingOccurrencesOfString:@"\\" withString:@"\\\\"] stringByReplacingOccurrencesOfString:@"\"" withString:@"\\\""];
        t.launchPath = @"/usr/bin/osascript"; t.arguments = @[@"-e", [NSString stringWithFormat:@"do shell script \"%@\" with administrator privileges", s]];
    }
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        [t launch]; NSString *m = [[NSString alloc] initWithData:[err.fileHandleForReading readDataToEndOfFile] encoding:NSUTF8StringEncoding]; [t waitUntilExit]; BOOL ok = t.terminationStatus == 0;
        dispatch_async(dispatch_get_main_queue(), ^{ [self read]; if (!ok && [m containsString:@"-128"]) { [self stop]; self->_bar.hidden = YES; self->_go.enabled = self->_cancel.enabled = YES; self->_status.stringValue = @"Cancelled. Nothing was removed."; } else [self end:ok text:m]; });
    });
}
- (void)stop { _busy = NO; [_poll invalidate]; _poll = nil; if (_file) [NSFileManager.defaultManager removeItemAtPath:_file error:NULL]; }
- (void)end:(BOOL)ok text:(NSString *)text {
    [self stop]; if (_dry && [NSProcessInfo.processInfo.arguments containsObject:@"--start"]) { printf("dry run %s, bar at %.0f: %s\n", ok ? "finished" : "FAILED", _bar.doubleValue, _last.UTF8String ?: ""); exit(!ok); }
    NSAlert *a = [NSAlert new]; a.messageText = _dry ? @"Dry run finished. Nothing was removed." : ok ? @"OA DICE MAFW was removed" : @"The uninstall did not finish";
    a.informativeText = ok ? (_dry ? @"" : @"Restart the Mac to take the driver out of memory.") : [NSString stringWithFormat:@"%@\n\n%@", _last ?: @"", text ?: @""]; [a addButtonWithTitle:@"Quit"]; [a runModal]; [NSApp terminate:nil];
}
@end
int main(void) { @autoreleasepool { NSApplication *a = NSApplication.sharedApplication; static Uninstaller *u; u = [Uninstaller new]; a.delegate = u; a.activationPolicy = NSApplicationActivationPolicyRegular; [a run]; } return 0; }
