/* The settings file, shared by the Agent and the panel. Both may change it, so nobody ever writes the whole of it: each lays its own changes over
   what the file says at that moment, under a lock, and tells the other. No hardware access here. */
#import <Foundation/Foundation.h>

extern NSString *const PFSettingsChanged;                               /* distributed notification; object: the file's path */
extern NSString *const PFStateChanged;                                  /* distributed notification; object: the GUID in hexadecimal */

NSString *PFSettingsPath(NSString *deviceName, uint64_t guid);          /* the same file as the original Agent and panel use */
NSDictionary *PFReadSettings(NSString *path);                           /* nil: none, or damaged */
NSString *PFFileStamp(NSString *path);                                  /* another one after every write; nil: no file */
NSString *PFSupportFile(NSString *name);                                 /* in our folder in Application Support */
/* What must be laid over `old` to get `now`; nil if nothing. Keys that only `old` has are not reported. */
NSDictionary *PFDifference(NSDictionary *old, NSDictionary *now);
BOOL PFChangeSettings(NSString *path, NSDictionary *changes, NSError **error);
void PFObserve(NSString *name, id observer, SEL selector);

/* Live meters, PFMeters of them. The panel asks again every second while they are on screen; the Agent reads the unit 60 times a second (the
   original: 15) and stops when nobody has asked for a while. The levels go through shared memory, so nothing is written to disk. Each reading is announced,
   and the panel draws it then: there is one clock, the Agent's. */
extern NSString *const PFMetersWanted;                                  /* distributed notification; object: the GUID in hexadecimal */
void PFTell(NSString *notification, NSString *object);
void PFPublishPeaks(uint64_t guid, const uint16_t peak[28]);
void PFOnPeaks(void (^news)(void));                                    /* called on the main queue after each reading */
void PFUseOwnPeaks(void);                                             /* for tests: memory that no running Agent writes to; call it first */
BOOL PFReadPeaks(uint64_t guid, uint16_t peak[28]);                     /* NO: none from this unit in the last half second */

/* A fader on the move: the mixer's coefficients go straight to the Agent, which listens as long as the unit is there. The file follows when the hand rests. */
id PFListenForMixer(uint64_t guid, void (^take)(const uint32_t *coefficients));      /* ends when the result is let go */
BOOL PFSendMixer(uint64_t guid, const uint32_t *coefficients);          /* NO: nobody listens; the file is the only way */

/* What the Agent sees in the unit, for the panel: "loaded" and "locked". Noted only when it changes. */
void PFNoteState(uint64_t guid, BOOL loaded, BOOL locked);
NSDictionary *PFState(uint64_t guid);                                   /* nil: never noted */
