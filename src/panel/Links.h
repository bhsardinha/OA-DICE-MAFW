/* The original's links go to M-Audio pages that no longer serve these interfaces. Every one of them is replaced here; no link leads to M-Audio. */
#import <Cocoa/Cocoa.h>

#define MXPageURL @"https://bhsardinha.github.io/openaudio/"
/* This project's public repository, "owner/name". It does not exist yet: while this is nil, manuals, support and source open our page instead, and
   the update check says there is no release. Set it when the repository is published. */
#define MXRepository ((NSString *)nil)

/* Gives the About tab's six buttons their new names, words and targets. The target is the button's identifier. */
void MXReplaceLinks(NSView *root);
void MXOpenLink(NSView *button);
void MXShowNewerVersion(NSString *version);                          /* beside the updates button */
