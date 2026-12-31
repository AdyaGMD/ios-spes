/*
 * rootblk: the phone's side of tools/spes-root-sync.py. Runs in OrangeFox (static, no libc) and, for
 * tests and for the local image, on the Mac (-DHOST). Blocks are 1 MiB.
 *
 *   rootblk sum DEV COUNT            one line per block: its XXH64
 *   rootblk get DEV N...             the blocks' bytes to stdout
 *   rootblk check DEV PAYLOAD        payload intact and every block still has its old content; writes nothing
 *   rootblk write DEV PAYLOAD        check, then write each block, flush, read it back from the medium
 *
 * PAYLOAD: records of { u64 block, u64 XXH64 before, u64 XXH64 after, 1 MiB after }.
 */
typedef unsigned long long u64;
typedef unsigned char u8;
#define MIB 1048576L

#ifdef HOST
#include <fcntl.h>
#include <stdlib.h>
#include <unistd.h>
#define DIRECT 0
static long rd(int fd, void *p, long n, long o) { return pread(fd, p, (size_t)n, o); }
static long wr(int fd, const void *p, long n, long o) { return pwrite(fd, p, (size_t)n, o); }
static long out(int fd, const void *p, long n) { return write(fd, p, (size_t)n); }
static int op(const char *p, int f) { return open(p, f); }
static int flush(int fd) { return fsync(fd); }
static void quit(int c) { exit(c); }
#define RDONLY O_RDONLY
#define RDWR O_RDWR
#else
static long
sc(long n, long a, long b, long c, long d)
{
	register long x8 __asm__("x8") = n, x0 __asm__("x0") = a, x1 __asm__("x1") = b;
	register long x2 __asm__("x2") = c, x3 __asm__("x3") = d;
	__asm__ volatile ("svc 0" : "+r" (x0) : "r" (x8), "r" (x1), "r" (x2), "r" (x3) : "memory", "cc");
	return x0;
}
#define RDONLY 0
#define RDWR 2
#define DIRECT 0x10000          /* O_DIRECT on arm64: from the medium, not the page cache */
static long rd(int fd, void *p, long n, long o) { return sc(67, fd, (long)p, n, o); }
static long wr(int fd, const void *p, long n, long o) { return sc(68, fd, (long)p, n, o); }
static long out(int fd, const void *p, long n) { return sc(64, fd, (long)p, n, 0); }
static int op(const char *p, int f) { return (int)sc(56, -100, (long)p, f, 0); }
static int flush(int fd) { return (int)sc(82, fd, 0, 0, 0); }
static void quit(int c) { for (;;) sc(94, c, 0, 0, 0); }
void *memcpy(void *d, const void *s, unsigned long n) { u8 *a = d; const u8 *b = s; while (n--) *a++ = *b++; return d; }
void *memset(void *d, int c, unsigned long n) { u8 *a = d; while (n--) *a++ = (u8)c; return d; }
#endif

static u8 block[MIB] __attribute__((aligned(4096)));
static u8 back[MIB] __attribute__((aligned(4096)));

static void
say(const char *s)
{
	long n = 0;
	while (s[n]) n++;
	out(2, s, n);
}

static void
die(const char *s, u64 n)
{
	char d[24];
	int i = 23;
	d[i] = 0;
	do d[--i] = (char)('0' + n % 10); while (n /= 10);
	say("rootblk: "); say(s); say(" "); say(d + i); say("\n");
	quit(1);
}

static void
all(int fd, void *p, long n, long o, u64 b)
{
	for (long k = 0; k < n; ) {
		long r = rd(fd, (u8 *)p + k, n - k, o + k);
		if (r <= 0) die("read failed at block", b);
		k += r;
	}
}

static void
emit(const void *p, long n)
{
	for (long k = 0; k < n; ) {
		long r = out(1, (const u8 *)p + k, n - k);
		if (r <= 0) quit(1);
		k += r;
	}
}

#define P1 11400714785074694791ull
#define P2 14029467366897019727ull
#define P3 1609587929392839161ull
#define P4 9650029242287828579ull
#define ROL(x, r) (((x) << (r)) | ((x) >> (64 - (r))))
static u64 lane(u64 a, u64 v) { a += v * P2; a = ROL(a, 31); return a * P1; }

static u64
xxh64(const u8 *p)              /* XXH64, seed 0, of exactly 1 MiB */
{
	u64 a = P1 + P2, b = P2, c = 0, d = 0 - P1, h;
	const u64 *w = (const u64 *)(const void *)p, *end = w + MIB / 8;
	for (; w < end; w += 4) {
		a = lane(a, w[0]); b = lane(b, w[1]); c = lane(c, w[2]); d = lane(d, w[3]);
	}
	h = ROL(a, 1) + ROL(b, 7) + ROL(c, 12) + ROL(d, 18);
	h = (h ^ lane(0, a)) * P1 + P4;
	h = (h ^ lane(0, b)) * P1 + P4;
	h = (h ^ lane(0, c)) * P1 + P4;
	h = (h ^ lane(0, d)) * P1 + P4;
	h += MIB;
	h ^= h >> 33; h *= P2; h ^= h >> 29; h *= P3; h ^= h >> 32;
	return h;
}

static u64
num(const char *s)
{
	u64 n = 0;
	if (!*s) die("bad number", 0);
	for (; *s; s++) {
		if (*s < '0' || *s > '9') die("bad number", 0);
		n = n * 10 + (u64)(*s - '0');
	}
	return n;
}

static int is(const char *a, const char *b) { while (*a && *a == *b) a++, b++; return *a == *b; }

int
run(int argc, char **argv)
{
	if (argc < 4) die("usage: sum|get|check|write DEV ...", 0);
	int write_it = is(argv[1], "write");
	int fd = op(argv[2], RDONLY | DIRECT);
	if (fd < 0) die("cannot open the device", 0);
	if (is(argv[1], "sum")) {
		u64 n = num(argv[3]);
		for (u64 i = 0; i < n; i++) {
			char line[17];
			all(fd, block, MIB, (long)i * MIB, i);
			u64 h = xxh64(block);
			for (int k = 0; k < 16; k++) line[k] = "0123456789abcdef"[(h >> (60 - 4 * k)) & 15];
			line[16] = '\n';
			emit(line, 17);
		}
		return 0;
	}
	if (is(argv[1], "get")) {
		for (int i = 3; i < argc; i++) {
			u64 n = num(argv[i]);
			all(fd, block, MIB, (long)n * MIB, n);
			emit(block, MIB);
		}
		return 0;
	}
	if (!write_it && !is(argv[1], "check")) die("unknown command", 0);
	int in = op(argv[3], RDONLY);
	if (in < 0) die("cannot open the payload", 0);
	u64 head[3], count = 0;
	for (long o = 0; ; o += 24 + MIB, count++) {    /* everything is checked before the first write */
		long r = rd(in, head, 24, o);
		if (r == 0) break;
		if (r != 24) die("truncated payload at record", count);
		all(in, block, MIB, o + 24, head[0]);
		if (xxh64(block) != head[2]) die("payload damaged at block", head[0]);
		all(fd, back, MIB, (long)head[0] * MIB, head[0]);
		if (xxh64(back) != head[1]) die("device differs, nothing written, at block", head[0]);
	}
	if (!write_it) return 0;
	int to = op(argv[2], RDWR);
	if (to < 0) die("cannot open the device for writing", 0);
	for (u64 i = 0; i < count; i++) {
		long o = (long)i * (24 + MIB);
		all(in, head, 24, o, i);
		all(in, block, MIB, o + 24, head[0]);
		if (xxh64(block) != head[2]) die("payload changed at block", head[0]);
		for (long k = 0; k < MIB; ) {
			long r = wr(to, block + k, MIB - k, (long)head[0] * MIB + k);
			if (r <= 0) die("write failed at block", head[0]);
			k += r;
		}
	}
	if (flush(to) != 0) die("flush failed", 0);
	for (u64 i = 0; i < count; i++) {
		all(in, head, 24, (long)i * (24 + MIB), i);
		all(fd, back, MIB, (long)head[0] * MIB, head[0]);
		if (xxh64(back) != head[2]) die("READBACK MISMATCH at block", head[0]);
	}
	return 0;
}

#ifdef HOST
int main(int argc, char **argv) { return run(argc, argv); }
#else
__attribute__((used)) static void
start(long *sp)
{
	quit(run((int)sp[0], (char **)(sp + 1)));
}
__asm__(".globl _start\n_start:\n mov x29, xzr\n mov x0, sp\n b start\n");
#endif
