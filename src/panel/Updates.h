/* Looks for a newer release of OpenAudio DICE MAFW on GitHub. It downloads and installs nothing, and sends nothing about the user or the interface. */
#import <Cocoa/Cocoa.h>
typedef NS_ENUM(int, MXUpdateResult) { MXUpdateNotPublished, MXUpdateFailed, MXUpdateNone, MXUpdateNewer };
NSString *MXOurVersion(void);
BOOL MXVersionIsNewer(NSString *candidate, NSString *than);          /* "v0.10.0" is newer than "0.9.2" */
void MXFindUpdate(void (^done)(MXUpdateResult result, NSString *version, NSURL *page));   /* done runs on the main thread */
void MXCheckForUpdates(void);                                        /* the user asked: always answers with a message */
void MXCheckForUpdatesDaily(void (^newer)(NSString *version));       /* by itself, at most once a day: quiet unless there is a newer one */
