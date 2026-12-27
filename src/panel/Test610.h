#import <Foundation/Foundation.h>
/* The 610's tabs and what they write, without an interface. With `memory`, the file the test Agent leaves the emulated unit's registers in
   (src/agent/main.m, --emulate 610), also the whole way: the panel writes `settings`, the Agent loads them, the registers are compared. 0 = all as expected. */
int MXTest610(id windowController, NSString *settings, NSString *memory);
