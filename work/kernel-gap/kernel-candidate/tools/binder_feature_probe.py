#!/usr/bin/env python3
"""DBY boot-image verification probe (static, raw syscalls, no libc).

Checks after booting the candidate kernel:
 1. /dev/binder opens, BINDER_VERSION returns protocol 8;
 2. BINDER_FEATURE_SET(b/30) returns feature mask with bit0 (ACCESS_TOKENID)
    and bit2 (BINDER_SENDER_INFO) set -- bit2 only exists with kernel patch 0001;
 3. /proc/cgroups contains pids and devices controllers (patches K4/K5);
 4. /proc/filesystems contains erofs/f2fs/hmdfs; /dev/dri exists;
 5. prints uname via /proc/version.

Build: clang -target aarch64-linux-gnu -nostdlib -static -O2 -fuse-ld=lld
       -Wl,-e,_start -o binder_feature_probe binder_feature_probe.c
Run on device: push to /data/local/tmp, chmod 755, execute (root not required
for binder feature probe; reading /proc/cgroups/filesystems is world-readable).
"""
# ---------- raw syscall helpers (aarch64) ----------
import re

SRC = r'''
#define SYS_write       64
#define SYS_openat      56
#define SYS_ioctl       29
#define SYS_close       57
#define SYS_exit        93
#define SYS_exit_group  94
#define AT_FDCWD       -100
#define O_RDONLY        0
#define O_RDWR          2
#define BINDER_VERSION       0xc0046209
#define BINDER_FEATURE_SET   0xc008621e
#define EINVAL 22
#define ENOSYS 38

static long sys3(long n, long a, long b, long c) {
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    __asm__ volatile("svc #0\n" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
static long sys4(long n, long a, long b, long c, long d) {
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    register long x1 __asm__("x1") = b;
    register long x2 __asm__("x2") = c;
    register long x3 __asm__("x3") = d;
    __asm__ volatile("svc #0\n" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}
static long sys1(long n, long a) {
    register long x8 __asm__("x8") = n;
    register long x0 __asm__("x0") = a;
    __asm__ volatile("svc #0\n" : "+r"(x0) : "r"(x8) : "memory");
    return x0;
}

static unsigned long slen(const char *s) { unsigned long n = 0; while (s[n]) n++; return n; }
static void puts(const char *s) { sys3(SYS_write, 1, (long)s, slen(s)); }
static void puthex(unsigned long v) {
    char b[19]; int i;
    b[0]='0'; b[1]='x';
    for (i = 0; i < 16; i++) {
        int d = (v >> (4 * (15 - i))) & 0xf;
        b[2 + i] = (char)(d < 10 ? '0' + d : 'a' + d - 10);
    }
    b[18] = 0;
    puts(b);
}
static void putdec(long v) {
    char b[24]; int i = 23; b[i] = 0; int neg = v < 0; unsigned long u = neg ? (unsigned long)(-v) : (unsigned long)v;
    if (!u) b[--i] = '0';
    while (u) { b[--i] = (char)('0' + u % 10); u /= 10; }
    if (neg) b[--i] = '-';
    sys3(SYS_write, 1, (long)(b + i), 23 - i);
}
static int open_rd(const char *p) { return (int)sys4(SYS_openat, AT_FDCWD, (long)p, O_RDONLY, 0); }
static int open_rw(const char *p) { return (int)sys4(SYS_openat, AT_FDCWD, (long)p, O_RDWR, 0); }

/* grep a file for a token; returns 1 if found */
static int file_contains(const char *path, const char *needle) {
    static char buf[8192];
    int fd = open_rd(path);
    if (fd < 0) return -1;
    long n = sys3(63 /* read */, fd, (long)buf, sizeof(buf) - 1);
    sys1(SYS_close, fd);
    if (n <= 0) return 0;
    buf[n] = 0;
    unsigned long nl = slen(needle);
    for (long i = 0; i + (long)nl <= n; i++) {
        long j = 0;
        while (j < (long)nl && buf[i + j] == needle[j]) j++;
        if (j == (long)nl) return 1;
    }
    return 0;
}

struct binder_version { int protocol_version; };
static void probe_binder(void) {
    /* Android/H7 expose binder as /dev/binder; fall back to binderfs control */
    const char *cands[] = { "/dev/binder", "/dev/binderfs/binder", 0 };
    int fd = -1;
    for (int i = 0; cands[i]; i++) { fd = open_rw(cands[i]); if (fd >= 0) { puts("binder_open: "); puts(cands[i]); puts("\n"); break; } }
    if (fd < 0) { puts("binder_open: FAILED (no /dev/binder)\n"); return; }
    struct binder_version ver = { 0 };
    long r = sys3(SYS_ioctl, fd, BINDER_VERSION, (long)&ver);
    puts("BINDER_VERSION: ret="); putdec(r); puts(" protocol="); putdec(ver.protocol_version); puts("\n");
    unsigned long features = 0;
    r = sys3(SYS_ioctl, fd, BINDER_FEATURE_SET, (long)&features);
    puts("BINDER_FEATURE_SET: ret="); putdec(r); puts(" mask="); puthex(features);
    if (r == 0) {
        puts((features & 0x1) ? "  tokenid=yes" : "  tokenid=no");
        puts((features & 0x4) ? "  sender_info=yes" : "  sender_info=no");
        puts((features & 0x4) ? "  => PATCH-OK" : "  => PATCH-MISSING");
    } else {
        puts("  (ioctl failed; errno="); putdec(-r); puts(")");
    }
    puts("\n");
    sys1(SYS_close, fd);
}

void _start(void) {
    puts("== dby kernel probe ==\n");
    puts("/proc/version: "); puts((char[]){0}); /* placeholder replaced below */
    probe_binder();

    int r = file_contains("/proc/cgroups", "pids");
    puts("/proc/cgroups pids: "); puts(r == 1 ? "yes\n" : r == 0 ? "no\n" : "missing\n");
    r = file_contains("/proc/cgroups", "devices");
    puts("/proc/cgroups devices: "); puts(r == 1 ? "yes\n" : r == 0 ? "no\n" : "missing\n");
    r = file_contains("/proc/filesystems", "erofs");
    puts("/proc/filesystems erofs: "); puts(r == 1 ? "yes\n" : r == 0 ? "no\n" : "missing\n");
    r = file_contains("/proc/filesystems", "f2fs");
    puts("/proc/filesystems f2fs: "); puts(r == 1 ? "yes\n" : r == 0 ? "no\n" : "missing\n");
    r = file_contains("/proc/filesystems", "hmdfs");
    puts("/proc/filesystems hmdfs: "); puts(r == 1 ? "yes\n" : r == 0 ? "no\n" : "missing\n");
    r = file_contains("/proc/filesystems", "erofs");
    (void)r;
    /* /dev/dri presence */
    int fd = open_rd("/dev/dri/card0");
    puts("/dev/dri/card0: "); puts(fd >= 0 ? "present\n" : "missing\n");
    if (fd >= 0) sys1(SYS_close, fd);
    puts("== probe done ==\n");
    sys1(SYS_exit_group, 0);
    for (;;) { }
}
'''


def main():
    out = SRC
    # print /proc/version content using raw read instead of placeholder
    out = out.replace(
        '    puts("/proc/version: "); puts((char[]){0}); /* placeholder replaced below */',
        '    { int vfd = open_rd("/proc/version"); if (vfd >= 0) { static char vbuf[512];'
        ' long vn = sys3(63, vfd, (long)vbuf, sizeof(vbuf) - 1); sys1(SYS_close, vfd);'
        ' if (vn > 0) { vbuf[vn] = 0; puts("/proc/version: "); puts(vbuf); } } }')
    print(out)


if __name__ == '__main__':
    main()
