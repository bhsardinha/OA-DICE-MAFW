/* What a saved ProFire settings file means in the unit's registers. No hardware access here, so all of it can be tested offline.
   Rebuilt from M-Audio's ProFire Agent 2.4.4 (i386); each function names the original it follows. Values are in host byte order. */
#import <Foundation/Foundation.h>

enum { PF2626 = 16, PF610 = 17 };                                    /* Model_ID */
enum { PFMaxRoutes = 128, PFMixerInputs = 18, PFMixerOutputs = 16, PFMixerSize = PFMixerInputs * PFMixerOutputs };

typedef struct { uint32_t count, route[PFMaxRoutes], in[2], out[2]; } PFRouting;    /* route: src << 8 | dst; in, out: channels of each stream */

/* Ours, not in the original: this general setting feeds "Not Assigned" to every output, whatever the router says. The Agent clears it when a unit appears. */
#define PFMuteKey @"openAudioMuteOutputs"

PFRouting PFMakeRouting(NSDictionary *settings, int model, int rate);
void PFMakeMixer(NSDictionary *settings, int model, int rate, uint32_t coefficient[PFMixerSize]);
void PFMakeApplication(NSDictionary *settings, uint32_t q[4]);
void PFMakeStandalone(NSDictionary *settings, uint32_t q[5]);
/* The three name tables CoreAudio shows, by the property that takes each. */
NSDictionary<NSString *, NSDictionary *> *PFMakeChannelNames(NSDictionary *settings, int model, int rate);
enum { PFMeters = 20 };                                                  /* 18 mixer channels, Mixer Out left and right */
/* The unit's peak section to the mixer's meters: each entry is level << 16 | route, so they are found by the destination they measure. */
void PFFindPeaks(const uint32_t *section, uint32_t count, uint16_t peak[PFMeters]);
/* In whole dB, -64 to 0; "metersPostFader" adds the fader and the pan, and silences what is muted or not soloed. */
void PFMeterLevels(const uint16_t peak[PFMeters], NSDictionary *settings, int dB[PFMeters]);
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
