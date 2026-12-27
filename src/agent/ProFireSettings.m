#import "ProFireSettings.h"
#import "ProFireModel.h"
#include <fcntl.h>
#include <notify.h>
#include <sys/mman.h>
#include <sys/stat.h>

/* Test builds talk among themselves: nothing they say reaches the Agent and the panel of the user. */
#if defined(PF_TESTS) || defined(MX_TESTS)
#define Space "com.openaudio.dice.test."
#define Memory "/oadice.test.%u"
#else
#define Space "com.openaudio.dice."
#define Memory "/oadice.meters.%u"
#endif

NSString *const PFSettingsChanged = @Space "settings-changed", *const PFStateChanged = @Space "state-changed", *const PFMetersWanted = @Space "meters-wanted";

static NSString *support(NSString *file) {
    NSString *d = [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Application Support/OpenAudio DICE MAFW"];
    [NSFileManager.defaultManager createDirectoryAtPath:d withIntermediateDirectories:YES attributes:nil error:NULL]; return [d stringByAppendingPathComponent:file];
}
NSString *PFSupportFile(NSString *name) { return support(name); }
static void tell(NSString *name, NSString *object) {
    [NSDistributedNotificationCenter.defaultCenter postNotificationName:name object:object userInfo:nil deliverImmediately:YES];
}
void PFTell(NSString *name, NSString *object) { tell(name, object); }

typedef struct { uint64_t guid, time; uint16_t peak[PFMeters]; } Peaks;       /* new ones only at the end: an older Agent or panel may be running; a reading caught half written shows one wrong meter until the next */
static BOOL ownPeaks;
void PFUseOwnPeaks(void) { ownPeaks = YES; }
static volatile Peaks *shared(void) {
    static Peaks *p; if (p) return p;
    if (ownPeaks) return p = calloc(1, sizeof *p);
    char name[32]; snprintf(name, sizeof name, Memory, getuid()); int f = shm_open(name, O_RDWR | O_CREAT, 0600); if (f < 0) return NULL;
    struct stat s; if (!fstat(f, &s) && s.st_size < (off_t)sizeof *p) ftruncate(f, sizeof *p);
    void *m = mmap(NULL, sizeof *p, PROT_READ | PROT_WRITE, MAP_SHARED, f, 0); close(f); return m == MAP_FAILED ? NULL : (p = m);
}
static const char *peaksNews(void) { static char n[48]; if (!*n) snprintf(n, sizeof n, Space "peaks.%u", getuid()); return n; }
void PFPublishPeaks(uint64_t guid, const uint16_t peak[PFMeters]) {
    volatile Peaks *p = shared(); if (!p) return;
    for (int i = 0; i < PFMeters; i++) p->peak[i] = peak[i];
    p->guid = guid; p->time = clock_gettime_nsec_np(CLOCK_UPTIME_RAW); if (!ownPeaks) notify_post(peaksNews());
}
void PFOnPeaks(void (^news)(void)) { static int token; notify_register_dispatch(peaksNews(), &token, dispatch_get_main_queue(), ^(int t) { (void)t; news(); }); }
BOOL PFReadPeaks(uint64_t guid, uint16_t peak[PFMeters]) {
    volatile Peaks *p = shared(); if (!p || p->guid != guid || clock_gettime_nsec_np(CLOCK_UPTIME_RAW) - p->time > 500000000) return NO;
    for (int i = 0; i < PFMeters; i++) peak[i] = p->peak[i];
    return YES;
}
void PFObserve(NSString *name, id observer, SEL selector) {
    [NSDistributedNotificationCenter.defaultCenter addObserver:observer selector:selector name:name object:nil suspensionBehavior:NSNotificationSuspensionBehaviorDeliverImmediately];
}

NSString *PFSettingsPath(NSString *name, uint64_t guid) {
    return [NSHomeDirectory() stringByAppendingFormat:@"/Library/Preferences/com.m-audio.%@.%llX.plist", [name stringByReplacingOccurrencesOfString:@" " withString:@""].lowercaseString, guid];
}
NSDictionary *PFReadSettings(NSString *path) {
    NSData *d = path ? [NSData dataWithContentsOfFile:path] : nil; if (!d) return nil;
    NSError *e; id p = [NSPropertyListSerialization propertyListWithData:d options:0 format:NULL error:&e];
    if (![p isKindOfClass:NSDictionary.class]) { NSLog(@"%@: not a settings file (%@)", path, e.localizedDescription); return nil; }
    return p;
}
NSString *PFFileStamp(NSString *path) {
    struct stat s; if (!path || stat(path.fileSystemRepresentation, &s)) return nil;
    return [NSString stringWithFormat:@"%llu %ld.%ld %lld", (unsigned long long)s.st_ino, s.st_mtimespec.tv_sec, s.st_mtimespec.tv_nsec, (long long)s.st_size];
}

static id difference(id old, id now) {                                  /* nil: the same */
    if ([old isKindOfClass:NSDictionary.class] && [now isKindOfClass:NSDictionary.class]) {
        NSMutableDictionary *d = [NSMutableDictionary dictionary];
        for (id k in now) { id x = old[k] ? difference(old[k], now[k]) : now[k]; if (x) d[k] = x; }
        return d.count ? d : nil;
    }
    if ([old isKindOfClass:NSArray.class] && [now isKindOfClass:NSArray.class] && [old count] == [now count] && [[old firstObject] isKindOfClass:NSDictionary.class]) {
        NSMutableArray *a = [NSMutableArray array]; BOOL any = NO;       /* by place, as PFMergeSettings reads it: an empty dictionary changes nothing */
        for (NSUInteger i = 0; i < [now count]; i++) { id x = difference(old[i], now[i]); if (x) any = YES; [a addObject:x ?: @{}]; }
        return any ? a : nil;
    }
    return [old isEqual:now] ? nil : now;
}
NSDictionary *PFDifference(NSDictionary *old, NSDictionary *now) { return difference(old ?: @{}, now ?: @{}); }

BOOL PFChangeSettings(NSString *path, NSDictionary *changes, NSError **error) {
    if (!changes.count) return YES;
    int lock = open(support(@"settings.lock").fileSystemRepresentation, O_CREAT | O_RDWR | O_EXLOCK | O_CLOEXEC, 0644);
    if (lock < 0) { if (error) *error = [NSError errorWithDomain:NSPOSIXErrorDomain code:errno userInfo:nil]; return NO; }
    NSFileManager *files = NSFileManager.defaultManager; NSDictionary *old = PFReadSettings(path);
    if (!old && [files fileExistsAtPath:path]) {                         /* damaged: keep it for the user, start again */
        NSString *aside = [path stringByAppendingString:@".damaged"]; [files removeItemAtPath:aside error:NULL]; [files moveItemAtPath:path toPath:aside error:NULL];
    }
    NSData *d = [NSPropertyListSerialization dataWithPropertyList:PFMergeSettings(old ?: @{}, changes) format:NSPropertyListXMLFormat_v1_0 options:0 error:error];
    BOOL ok = d && [d writeToFile:path options:NSDataWritingAtomic error:error]; close(lock);
    if (ok) tell(PFSettingsChanged, path);
    return ok;
}

static NSString *mixerPort(uint64_t guid) { return [NSString stringWithFormat:@Space "mixer.%llX", guid]; }
@interface PFMixerListener : NSObject { @public CFMessagePortRef port; void (^take)(const uint32_t *); } @end
@implementation PFMixerListener
- (void)dealloc { if (port) { CFMessagePortInvalidate(port); CFRelease(port); } }
@end
static CFDataRef mixerCame(CFMessagePortRef port, SInt32 what, CFDataRef data, void *me) {
    (void)port; (void)what; uint32_t q[PFMixerSize]; if (!data || CFDataGetLength(data) != sizeof q) return NULL;
    CFDataGetBytes(data, CFRangeMake(0, sizeof q), (UInt8 *)q); for (int i = 0; i < PFMixerSize; i++) if (q[i] > 0x4000) return NULL;       /* more than 0 dB: not from our panel */
    ((__bridge PFMixerListener *)me)->take(q); return NULL;
}
id PFListenForMixer(uint64_t guid, void (^take)(const uint32_t *)) {
    PFMixerListener *l = [PFMixerListener new]; l->take = [take copy]; CFMessagePortContext c = {0, (__bridge void *)l, NULL, NULL, NULL};
    l->port = CFMessagePortCreateLocal(NULL, (__bridge CFStringRef)mixerPort(guid), mixerCame, &c, NULL); if (!l->port) return nil;
    CFRunLoopSourceRef s = CFMessagePortCreateRunLoopSource(NULL, l->port, 0); CFRunLoopAddSource(CFRunLoopGetMain(), s, kCFRunLoopCommonModes); CFRelease(s); return l;
}
BOOL PFSendMixer(uint64_t guid, const uint32_t *q) {
    static CFMessagePortRef port; static uint64_t to;
    if (port && (to != guid || !CFMessagePortIsValid(port))) { CFRelease(port); port = NULL; }
    if (!port) { port = CFMessagePortCreateRemote(NULL, (__bridge CFStringRef)mixerPort(guid)); to = guid; } if (!port) return NO;
    CFDataRef d = CFDataCreate(NULL, (const UInt8 *)q, PFMixerSize * 4); SInt32 r = CFMessagePortSendRequest(port, 1, d, 0.02, 0, NULL, NULL); CFRelease(d);
    return r == kCFMessagePortSuccess;
}

static NSString *stateFile(void) { return support(@"State.plist"); }
void PFNoteState(uint64_t guid, BOOL loaded, BOOL locked) {
    NSString *k = [NSString stringWithFormat:@"%llX", guid]; NSMutableDictionary *all = [NSMutableDictionary dictionaryWithContentsOfFile:stateFile()] ?: [NSMutableDictionary dictionary];
    NSDictionary *now = @{@"loaded": @(loaded), @"locked": @(locked)}; if ([all[k] isEqual:now]) return;
    all[k] = now; [all writeToFile:stateFile() atomically:YES]; tell(PFStateChanged, k);
}
NSDictionary *PFState(uint64_t guid) {
    id s = [NSDictionary dictionaryWithContentsOfFile:stateFile()][[NSString stringWithFormat:@"%llX", guid]]; return [s isKindOfClass:NSDictionary.class] ? s : nil;
}
