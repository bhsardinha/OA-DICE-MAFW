/* Runs the real bytes of a --wait-clock driver outside the kernel, against a unit that answers as told. usage: test_waitclock DRIVER_EXECUTABLE
   Only the function at 0x500 runs; ReadQuads, ResetTransferParameters, IOSleep and IOLog are ours. */
#include <libkern/OSByteOrder.h>
#include <stdarg.h>
#include <stdint.h>
#include <stdio.h>
#include <string.h>
#include <sys/mman.h>
static int now, slept, lockAt, oldRate, newRate, errorsUntil, resets, wrong, reads; static uint32_t bad; static char line[200]; static unsigned char device[0x1000];
static void nap(unsigned ms) { slept += ms; now += ms; }
static int readQuads(void *me, uint32_t off, uint32_t n, uint32_t *q) {
    reads++; if (me != device || off != 0x28 + 0x4c || n != 3) bad++;
    if (now < errorsUntil) return 0xe00002c0;
    q[0] = OSSwapHostToBigInt32(newRate << 8 | 0xc); q[1] = 0; q[2] = OSSwapHostToBigInt32(now >= lockAt ? newRate << 8 | 1 : oldRate << 8 | (oldRate ? 1 : 0)); return 0;
}
static int reset(void *me) { resets++; if (me != device) bad++; return 0x1234; }
static int say(const char *f, ...) { va_list a; va_start(a, f); vsnprintf(line, sizeof line, f, a); va_end(a); return 0; }
static unsigned char *m;
static void jump(int at, void *to) { m[at] = 0x48; m[at + 1] = 0xb8; memcpy(m + at + 2, &to, 8); m[at + 10] = 0xff; m[at + 11] = 0xe0; }       /* mov rax, to; jmp rax */
static void run(const char *what, int lock, int old, int new, int errors, int least, int most) {
    now = slept = resets = reads = 0; bad = 0; line[0] = 0; lockAt = lock; oldRate = old; newRate = new; errorsUntil = errors;
    int r = ((int (*)(void *))(m + 0x500))(device); int ok = r == 0x1234 && resets == 1 && !bad && slept >= least && slept <= most && strstr(line, "OADICE"); wrong += !ok;
    printf("%s %-42s %4d ms  %s", ok ? "ok   " : "WRONG", what, slept, line);
}
int main(int c, char **v) {
    FILE *f = c > 1 ? fopen(v[1], "rb") : NULL; if (!f) return 2;
    m = mmap(0, 0x40000, PROT_READ | PROT_WRITE, MAP_ANON | MAP_PRIVATE, -1, 0); fread(m, 1, 0x20000, f);
    *(uint32_t *)(device + 0x3e8) = 0x28 / 4; jump(0x145a2, readQuads); jump(0x14f60, reset); jump(0x30000, nap); jump(0x30100, say);
    int sites = 0; for (int i = 0x500; i < 0x880; i++) if (m[i] == 0xe8 && !*(int *)(m + i + 1)) { *(int *)(m + i + 1) = (sites++ ? 0x30100 : 0x30000) - (i + 5); }
    if (sites != 2 || mprotect(m, 0x40000, PROT_READ | PROT_EXEC)) { puts("cannot run it"); return 2; }
    run("locked at once", 0, 1, 2, 0, 100, 100); run("locks after 300 ms, old rate until then", 300, 1, 2, 0, 350, 400); run("no clock for 600 ms", 600, 0, 2, 0, 650, 700);
    run("never locks (external clock missing)", 1 << 30, 0, 1, 0, 1000, 1000); run("stays at the old rate", 1 << 30, 1, 2, 0, 1000, 1000); run("cannot be read for 200 ms", 0, 1, 2, 200, 250, 300); run("96 kHz", 150, 2, 4, 0, 200, 250); run("never readable", 0, 1, 2, 1 << 30, 1000, 1000);
    printf("wait for the clock: 8 cases, %d wrong\n", wrong); return wrong != 0;
}
