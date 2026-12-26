#import "Links.h"
#import "Theme.h"
#import "Updates.h"

static NSString *const FAQ = @"openaudio:faq", *const Updates = @"openaudio:updates";
static __weak NSTextField *UpdateWords;

static NSString *Repo(NSString *path) { return MXRepository ? [NSString stringWithFormat:@"https://github.com/%@%@", MXRepository, path] : MXPageURL; }
/* the original's address -> button, words, target */
static NSArray<NSString *> *Row(NSString *original) {
    return @{@"http://www.m-audio.com/manuals": @[@"manuals", @"read the documentation", Repo(@"/tree/main/docs")],
             @"http://www.m-audio.com/drivers": @[@"updates", @"check for a new version", Updates],
             @"http://www.m-audio.com/faq": @[@"FAQ", @"questions and answers", FAQ],
             @"http://www.m-audio.com/support": @[@"support", @"report a problem", Repo(@"/issues")],
             @"http://www.m-audio.com/register": @[@"source", @"see the source code", Repo(@"")],
             @"http://www.m-audio.com/": @[@"web", @"OpenAudio project", MXPageURL]}[original ?: @""];
}
void MXReplaceLinks(NSView *root) {
    for (NSView *v in root.subviews) {
        MXReplaceLinks(v);
        NSArray *row = [v isKindOfClass:NSButton.class] ? Row(v.toolTip) : nil; if (!row) continue;
        NSButton *b = (NSButton *)v; NSTextField *words = nil; CGFloat gap = CGFLOAT_MAX;
        for (NSView *s in v.superview.subviews) {                    /* its words: the nearest text field to the right, on the same line */
            CGFloat d = NSMinX(s.frame) - NSMaxX(v.frame);
            if ([s isKindOfClass:NSTextField.class] && d >= 0 && d < gap && fabs(NSMidY(s.frame) - NSMidY(v.frame)) < 8) { words = (NSTextField *)s; gap = d; }
        }
        NSDictionary *old = b.attributedTitle.length ? [b.attributedTitle attributesAtIndex:0 effectiveRange:NULL] : @{NSFontAttributeName: b.font};
        b.image = nil; b.imagePosition = NSNoImage; b.attributedTitle = [[NSAttributedString alloc] initWithString:row[0] attributes:old];
        b.identifier = row[2]; b.toolTip = [row[2] hasPrefix:@"openaudio:"] ? row[1] : row[2];
        words.stringValue = row[1]; [words sizeToFit]; if (row[2] == Updates) UpdateWords = words;
    }
}
void MXOpenLink(NSView *b) {
    if ([b.identifier isEqual:Updates]) MXCheckForUpdates();
    else if ([b.identifier isEqual:FAQ]) { NSURL *u = [NSBundle.mainBundle URLForResource:@"FAQ" withExtension:@"html"]; if (u) [NSWorkspace.sharedWorkspace openURL:u]; }
    else if ([b.identifier hasPrefix:@"https://"]) [NSWorkspace.sharedWorkspace openURL:[NSURL URLWithString:b.identifier]];
}
void MXShowNewerVersion(NSString *v) { UpdateWords.stringValue = [NSString stringWithFormat:@"version %@ is available", v]; [UpdateWords sizeToFit]; }
