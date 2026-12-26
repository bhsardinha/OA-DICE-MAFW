#import "AuxMix.h"

static NSString *Send(int row, NSString *side) { return [NSString stringWithFormat:@"aux%d%@", row, side]; }
static NSString *Mute(int row) { return [NSString stringWithFormat:@"auxMute%d", row]; }

NSDictionary *MXCopyMix(NSDictionary *s, int row) {
    NSMutableArray *sends = [NSMutableArray array];
    for (NSDictionary *p in s[@"channelPairs"]) [sends addObject:@[p[Send(row, @"L")] ?: NSNull.null, p[Send(row, @"R")] ?: NSNull.null]];
    return @{@"sends": sends, @"mute": s[@"generalSettings"][Mute(row)] ?: @0};
}
static void Put(id into, NSString *k, id v) { if (v != NSNull.null && into[k] && ![into[k] isEqual:v]) [into setValue:v forKey:k]; }
void MXPasteMix(NSDictionary *mix, NSDictionary *s, int row) {
    NSArray *pairs = s[@"channelPairs"], *sends = mix[@"sends"];
    for (NSUInteger i = 0; i < pairs.count && i < sends.count; i++) { Put(pairs[i], Send(row, @"L"), sends[i][0]); Put(pairs[i], Send(row, @"R"), sends[i][1]); }
    Put(s[@"generalSettings"], Mute(row), mix[@"mute"]);
}
void MXClearMix(NSDictionary *s, int row) { for (id p in s[@"channelPairs"]) for (NSString *side in @[@"L", @"R"]) Put(p, Send(row, side), @-84); }
