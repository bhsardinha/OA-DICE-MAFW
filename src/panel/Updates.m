#import "Updates.h"
#import "Links.h"

NSString *MXOurVersion(void) { return [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0"; }

static NSArray<NSString *> *Numbers(NSString *v) {
    if ([v.lowercaseString hasPrefix:@"v"]) v = [v substringFromIndex:1];
    v = [v componentsSeparatedByCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"-+ "]].firstObject; return [v componentsSeparatedByString:@"."];
}
BOOL MXVersionIsNewer(NSString *a, NSString *b) {
    NSArray *x = Numbers(a), *y = Numbers(b);
    for (NSUInteger i = 0; i < MAX(x.count, y.count); i++) {
        int p = i < x.count ? [x[i] intValue] : 0, q = i < y.count ? [y[i] intValue] : 0; if (p != q) return p > q;
    }
    return NO;
}
/* The default UpdateRepository ("owner/name") replaces ours, for tests. */
static NSString *Repository(void) { return [NSUserDefaults.standardUserDefaults stringForKey:@"UpdateRepository"] ?: MXRepository; }

void MXFindUpdate(void (^done)(MXUpdateResult, NSString *, NSURL *)) {
    NSString *repo = Repository(); if (!repo) { done(MXUpdateNotPublished, nil, nil); return; }
    NSURL *u = [NSURL URLWithString:[NSString stringWithFormat:@"https://api.github.com/repos/%@/releases/latest", repo]];
    NSMutableURLRequest *q = [NSMutableURLRequest requestWithURL:u cachePolicy:NSURLRequestReloadIgnoringLocalCacheData timeoutInterval:10];
    [q setValue:@"application/vnd.github+json" forHTTPHeaderField:@"Accept"]; [q setValue:@"OpenAudio-DICE-MAFW" forHTTPHeaderField:@"User-Agent"];
    [[NSURLSession.sharedSession dataTaskWithRequest:q completionHandler:^(NSData *data, NSURLResponse *r, NSError *e) {
        MXUpdateResult result = MXUpdateFailed; NSString *tag = nil; NSURL *page = nil; NSInteger code = [r isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)r).statusCode : 0;
        if (code == 404) result = MXUpdateNotPublished;              /* no repository, or no release in it */
        else if (code == 200 && data) {
            NSDictionary *d = [NSJSONSerialization JSONObjectWithData:data options:0 error:NULL];
            id t = [d isKindOfClass:NSDictionary.class] ? d[@"tag_name"] : nil;
            if ([t isKindOfClass:NSString.class] && [t length]) {
                tag = t; result = MXVersionIsNewer(tag, MXOurVersion()) ? MXUpdateNewer : MXUpdateNone;
                page = [NSURL URLWithString:[NSString stringWithFormat:@"https://github.com/%@/releases/latest", repo]];   /* built here, not taken from the answer */
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{ done(result, tag, page); });
    }] resume];
}

void MXCheckForUpdates(void) {
    static BOOL busy; if (busy) return; busy = YES;
    MXFindUpdate(^(MXUpdateResult r, NSString *v, NSURL *page) {
        busy = NO; NSAlert *a = [NSAlert new]; NSURL *open = nil;
        switch (r) {
            case MXUpdateNewer: a.messageText = [NSString stringWithFormat:@"Version %@ is available", v]; a.informativeText = [NSString stringWithFormat:@"You have %@. The download page opens in your browser.", MXOurVersion()]; open = page; break;
            case MXUpdateNone: a.messageText = @"You have the latest version"; a.informativeText = [NSString stringWithFormat:@"OpenAudio DICE MAFW %@.", MXOurVersion()]; break;
            case MXUpdateNotPublished: a.messageText = @"There is no public release yet"; a.informativeText = @"OpenAudio DICE MAFW is still in development. News will be on the OpenAudio page."; open = [NSURL URLWithString:MXPageURL]; break;
            case MXUpdateFailed: a.messageText = @"Could not check for updates"; a.informativeText = @"GitHub did not answer. Check the internet connection and try again."; break;
        }
        if (open) { [a addButtonWithTitle:r == MXUpdateNewer ? @"Open Download Page" : @"Open OpenAudio Page"]; [a addButtonWithTitle:@"Later"]; }
        if ([a runModal] == NSAlertFirstButtonReturn && open) [NSWorkspace.sharedWorkspace openURL:open];
    });
}
void MXCheckForUpdatesDaily(void (^newer)(NSString *)) {
    NSUserDefaults *u = NSUserDefaults.standardUserDefaults; NSDate *last = [u objectForKey:@"LastUpdateCheck"]; if (!Repository()) return;
    if ([last isKindOfClass:NSDate.class] && fabs(last.timeIntervalSinceNow) < 86400) { NSString *v = [u stringForKey:@"NewerVersion"]; if (v && MXVersionIsNewer(v, MXOurVersion())) newer(v); return; }
    MXFindUpdate(^(MXUpdateResult r, NSString *v, NSURL *page) {
        if (r == MXUpdateFailed) return;
        [u setObject:[NSDate date] forKey:@"LastUpdateCheck"];
        if (r == MXUpdateNewer) { [u setObject:v forKey:@"NewerVersion"]; newer(v); } else [u removeObjectForKey:@"NewerVersion"];
    });
}
