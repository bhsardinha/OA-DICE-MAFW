/* A ProFire made of memory: it answers ProFireUnit's reads and writes, so the Agent and the panel can be tried without the interface. Only in test builds.
   Where each value comes from:
     READ      seen in a real unit. 610: the general sections, clock, name and version (Linux commit f8ff65bc, 48 kHz). 2626: everything (ASFireWire issue 271).
     CODE      M-Audio's own Agent, ALSA or FFADO say so for the 610; nobody showed it on a real one.
     DEDUCED   the 610's extended sections stand where the 2626's do: same chip, same version, same general sections.
   It proves what the Agent sends and when. It says nothing about the sound, the driver or the real timing. */
#import "ProFireUnit.h"
#import "ProFireModel.h"

enum { EmuQuads = 0x4000 };
@interface EmulatedUnit : ProFireUnit {
@public
    uint32_t low[EmuQuads], ext[EmuQuads];
    uint32_t command, mixer, peak, newRouting, current, standalone, application;       /* where the sections begin, in quadlets */
    uint32_t global, external;
    UInt32 generation; int routers, streams, mixerWrites, mixerQuads, stray, dead, busy; BOOL open; uint32_t biggestStep;
    BOOL listening; uint16_t level[256];         /* listening: the meters follow `level`, by source number, through the routes and the mixer in use */
    BOOL secondStream;                           /* the 610 as ALSA describes it: from 176.4 kHz on a second playback stream, whatever the driver asks */
}
- (instancetype)initWithModel:(int)model moved:(uint32_t)quads;    /* moved: puts the extended sections elsewhere, as the Agent has to follow the offsets it reads */
- (void)standAlone;                              /* what a unit does when it loses the computer */
- (void)setRate:(int)rate;                       /* the unit changes over by itself, to the table it has for that rate */
- (uint32_t)sourceOf:(uint32_t)destination;      /* in the routing in use; 0xfff: none */
@end
