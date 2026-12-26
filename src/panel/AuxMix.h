/* An aux row as a mix of its own: the send of every channel, left and right, and the row's mute. */
#import <Foundation/Foundation.h>

NSDictionary *MXCopyMix(NSDictionary *settings, int row);            /* rows from 1; a copy, later changes do not reach it */
void MXClearMix(NSDictionary *settings, int row);                      /* every send to the bottom of its knob; the mute stays */
void MXPasteMix(NSDictionary *mix, NSDictionary *settings, int row); /* writes only what differs */
