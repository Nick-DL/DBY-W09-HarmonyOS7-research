/* DBY candidate-kernel verification probe (static, raw syscalls, no libc).
 *
 * Build (WSL):
 *   clang --target=aarch64-linux-gnu -nostdlib -static -O2 -fuse-ld=lld \
 *         -Wl,-e,_start -o binder_feature_probe binder_feature_probe.c
 * Run on device:
 *   adb push binder_feature_probe /data/local/tmp/ ; adb shell chmod 755 ... ; adb shell /data/local/tmp/binder_feature_probe
 *
 * Checks: /proc/version, BINDER_VERSION, BINDER_FEATURE_SET (bit0 tokenid,
 * bit2 sender-info = kernel patch 0001), /proc/cgroups pids+devices (K4/K5),
 * /proc/filesystems erofs/f2fs/hmdfs, /dev/dri/card0 presence.
 */
#define SYS_read        63
#define SYS_write       64
#define SYS_openat      56
#define SYS_ioctl       29
#define SYS_close       57
#define SYS_exit_group  94
#define AT_FDCWD      -100
#define O_RDONLY        0
#define O_RDWR          2
#define BINDER_VERSION      0xc0046209UL
#define BINDER_FEATURE_SET  0xc008621eUL

static long sc3(long n, long a, long b, long c)
{
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    __asm__ volatile("svc #0\n" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
static long sc4(long n, long a, long b, long c, long d)
{
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x3 __asm__("x3") = d;
    __asm__ volatile("svc #0\n" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}

static unsigned long slen(const char *s) { unsigned long n = 0; while (s[n]) n++; return n; }
static void puts(const char *s) { sc3(SYS_write, 1, (long)s, (long)slen(s)); }
static void putdec(long v)
{
    char b[24]; int i = 23; int neg = v < 0; unsigned long u = neg ? (unsigned long)-v : (unsigned long)v;
    b[i] = 0;
    if (!u) b[--i] = '0';
    while (u) { b[--i] = (char)('0' + u % 10); u /= 10; }
    if (neg) b[--i] = '-';
    sc3(SYS_write, 1, (long)(b + i), (long)(23 - i));
}
static void puthex(unsigned long v)
{
    char b[19]; int i; b[0] = '0'; b[1] = 'x';
    for (i = 0; i < 16; i++) { int d = (v >> (4 * (15 - i))) & 0xf; b[2 + i] = (char)(d < 10 ? '0' + d : 'a' + d - 10); }
    b[18] = 0; puts(b);
}
static int open_rd(const char *p) { return (int)sc4(SYS_openat, AT_FDCWD, (long)p, O_RDONLY, 0); }
static int open_rw(const char *p) { return (int)sc4(SYS_openat, AT_FDCWD, (long)p, O_RDWR, 0); }

static int file_contains(const char *path, const char *needle)
{
    static char buf[8192];
    int fd = open_rd(path); long n; unsigned long nl = slen(needle); long i;
    if (fd < 0) return -1;
    n = sc3(SYS_read, fd, (long)buf, sizeof(buf) - 1);
    sc3(SYS_close, fd, 0, 0);
    if (n <= 0) return 0;
    buf[n] = 0;
    for (i = 0; i + (long)nl <= n; i++) {
        long j = 0;
        while (j < (long)nl && buf[i + j] == needle[j]) j++;
        if (j == (long)nl) return 1;
    }
    return 0;
}

static void print_version(void)
{
    static char vbuf[512];
    int fd = open_rd("/proc/version"); long n;
    if (fd < 0) { puts("/proc/version: missing\n"); return; }
    n = sc3(SYS_read, fd, (long)vbuf, sizeof(vbuf) - 1);
    sc3(SYS_close, fd, 0, 0);
    if (n > 0) { vbuf[n] = 0; puts("/proc/version: "); puts(vbuf); }
}

static void probe_binder(void)
{
    const char *cands[] = { "/dev/binder", "/dev/binderfs/binder", "/dev/binderfs/binder0", 0 };
    int fd = -1, i;
    struct { int protocol_version; } ver = { 0 };
    unsigned long features = 0;
    long r;
    for (i = 0; cands[i]; i++) { fd = open_rw(cands[i]); if (fd >= 0) { puts("binder_open: "); puts(cands[i]); puts("\n"); break; } }
    if (fd < 0) { puts("binder_open: FAILED\n"); return; }
    r = sc3(SYS_ioctl, fd, BINDER_VERSION, (long)&ver);
    puts("BINDER_VERSION ret="); putdec(r); puts(" protocol="); putdec(ver.protocol_version); puts("\n");
    r = sc3(SYS_ioctl, fd, BINDER_FEATURE_SET, (long)&features);
    puts("BINDER_FEATURE_SET ret="); putdec(r); puts(" mask="); puthex(features);
    if (r == 0) {
        puts((features & 0x1) ? " tokenid=yes" : " tokenid=no");
        puts((features & 0x4) ? " sender_info=yes => PATCH-0001-OK" : " sender_info=no => PATCH-0001-MISSING");
    }
    puts("\n");
    sc3(SYS_close, fd, 0, 0);
}

static void check_token(const char *path, const char *token)
{
    int r = file_contains(path, token);
    puts(path); puts(" "); puts(token); puts(": ");
    puts(r == 1 ? "yes\n" : r == 0 ? "no\n" : "missing-file\n");
}

void _start(void)
{
    puts("== dby kernel candidate probe ==\n");
    print_version();
    probe_binder();
    check_token("/proc/cgroups", "pids");
    check_token("/proc/cgroups", "devices");
    check_token("/proc/filesystems", "erofs");
    check_token("/proc/filesystems", "f2fs");
    check_token("/proc/filesystems", "hmdfs");
    {
        int fd = open_rd("/dev/dri/card0");
        puts("/dev/dri/card0: "); puts(fd >= 0 ? "present\n" : "missing\n");
        if (fd >= 0) sc3(SYS_close, fd, 0, 0);
    }
    puts("== probe done ==\n");
    sc3(SYS_exit_group, 0, 0, 0);
    for (;;) { }
}
