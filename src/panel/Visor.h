/* Enhanced: what a mixer channel gets, on a small black LCD in place of the original's round button. The letters are dots of our own, no font file. */
#import "Theme.h"

NSArray<NSString *> *MXVisorLines(int source);                       /* two, of five letters at most; sources as in ProFireModel.h */
NSSize MXVisorSize(void);
void MXDrawVisor(NSRect r, int source, BOOL dim);                    /* dim: switched off by the rate or its port */
