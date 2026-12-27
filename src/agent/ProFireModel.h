/* What a saved ProFire settings file means in the unit's registers. No hardware access here, so all of it can be tested offline.
   Rebuilt from M-Audio's ProFire Agent 2.4.4 (i386); each function names the original it follows. Values are in host byte order. */
#import <Foundation/Foundation.h>

enum { PF2626 = 16, PF610 = 17 };                                    /* Model_ID */
enum { PFMaxRoutes = 128, PFMixerInputs = 18, PFMixerOutputs = 16, PFMixerSize = PFMixerInputs * PFMixerOutputs };

typedef struct { uint32_t count, route[PFMaxRoutes], in[2], out[2]; } PFRouting;    /* route: src << 8 | dst; in, out: channels of each stream */

/* Ours, not in the original: this general setting feeds "Not Assigned" to every output, whatever the router says. The Agent clears it when a unit appears. */
#define PFMuteKey @"openAudioMuteOutputs"

/* Mono routes of the 2626, ours: general settings of their own, 0 as long as M-Audio's say enough. Sources: 1-8 analog, 9-24 ADAT, 25-26 coax, 27-28 optical S/PDIF,
   29-54 computer, 55-68 aux 1 to 7, 69-70 Mixer Out. Outputs: 1-8 analog, 9-24 ADAT, 25-26 coax, 27-28 optical S/PDIF. Inputs: the computer's 1 to 26. */
enum { PFMonoSources = 70, PFMonoOutputs = 28, PFMonoInputs = 26, PFMonoNone = 99 };
NSString *PFOutputKey(int channel);
NSString *PFInputKey(int channel);
NSDictionary *PFMonoDefaults(void);                                     /* all of them, 0 */
int PFOutputSource(NSDictionary *general, int channel);                 /* 0: none */
int PFInputOrder(NSDictionary *general, int rate, int source[26]);      /* what the computer's inputs get without our settings; how many there are */
BOOL PFSourceIsValid(NSDictionary *general, int source, int rate);
NSString *PFSourceName(int source);

PFRouting PFMakeRouting(NSDictionary *settings, int model, int rate);
void PFMakeMixer(NSDictionary *settings, int model, int rate, uint32_t coefficient[PFMixerSize]);
void PFMakeApplication(NSDictionary *settings, uint32_t q[4]);
void PFMakeStandalone(NSDictionary *settings, uint32_t q[5]);
/* The three name tables CoreAudio shows, by the property that takes each. */
NSDictionary<NSString *, NSDictionary *> *PFMakeChannelNames(NSDictionary *settings, int model, int rate);
/* The 610 has five mixers of 16 inputs, one for each output pair; the 2626 has one, with aux sends. What a mixer is made of ("channelPairs",
   "masterMixPair") is in the settings themselves for the 2626, and under the mixer's name for the 610. */
enum { PF610Mixers = 5 };
NSString *PFMixerName(int mixer);                                       /* the 610's: mixer12, mixer34, mixer56, mixer78, mixer910 */
int PFMixerCount(int model);
int PFMixerSlot(NSDictionary *general, int model, int mixer, int rate);   /* which of the unit's output pairs it takes; -1: off, as only two work above 96 kHz */
enum { PFMeters = 28, PFShownMeters = 20 };                              /* 18 mixer channels, then left and right of each mixer's output. Shown: the channels and one output */
/* The unit's peak section to the mixer's meters: each entry is level << 16 | route, so they are found by the destination they measure. */
void PFFindPeaks(const uint32_t *section, uint32_t count, uint16_t peak[PFMeters]);
/* In whole dB, -64 to 0; "metersPostFader" adds the fader and the pan, and silences what is muted or not soloed. */
void PFMeterLevels(const uint16_t peak[PFMeters], NSDictionary *settings, int model, int mixer, int dB[PFShownMeters]);
/* The rate an external clock runs at, from the unit's four external sync registers; 0 if it is not a rate the unit has. */
int PFExternalRate(const uint32_t q[4], int smuxMode, int currentRate);
/* The factory settings with the saved ones over them, as -[MXDeviceModel loadSettings:] does. */
NSDictionary *PFMergeSettings(NSDictionary *factory, NSDictionary *saved);

/* Firmware versions are only read and shown. What the Agent reads is noted in ~/Library/Application Support/OpenAudio DICE MAFW/Units.plist,
   by GUID in hexadecimal, so that the panel can show it without touching the unit. */
NSDictionary<NSString *, NSDictionary *> *PFKnownUnits(void);
BOOL PFNoteUnit(uint64_t guid, NSString *name, NSString *firmware);
NSString *PFLastFirmware(int model);                                    /* the one in M-Audio's last package, 2.4.4 */
NSString *PFFirmwareText(NSString *version, int model);                 /* "1.0.10 (latest)"; nil without a version */
