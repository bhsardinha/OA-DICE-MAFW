/* The original's links go to M-Audio pages that no longer serve these interfaces. Every one of them is replaced here; no link leads to M-Audio. */
#import <Cocoa/Cocoa.h>

#define MXPageURL @"https://bhsardinha.github.io/openaudio/"
/* This project's public repository, "owner/name": manuals, support, source and the update check. */
#define MXRepository @"bhsardinha/OA-DICE-MAFW"

/* Gives the About tab's six buttons their new names, words and targets. The target is the button's identifier. */
void MXReplaceLinks(NSView *root);
void MXOpenLink(NSView *button);
void MXShowNewerVersion(NSString *version);                          /* beside the updates button */
