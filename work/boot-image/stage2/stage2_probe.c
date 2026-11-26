/*
 * H7 bringup-0 stage2: early-boot read-only diagnostics.
 * Runs as a child of the /init shim, inside the initramfs mount namespace,
 * with /data already mounted at /mnt/data (rw) and a persistent log path at
 * /mnt/data/h7-port-test-store/lead/stage2-result.txt.
 *
 * IMPORTANT: this stage must stay read-only and must not create/destroy
 * binderfs (the stock 4.19 kernel panics on binderfs unmount, proven
 * 2026-11-07). It only gathers evidence.
 */
typedef unsigned long u64;
typedef long i64;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000

#define MS_RDONLY 1
#define MS_NOATIME 1024
#define MS_RELATIME (1 << 21)

static inline i64 sys6(long n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f) {
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    register i64 x3 asm("x3") = d;
    register i64 x4 asm("x4") = e;
    register i64 x5 asm("x5") = f;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}
static inline i64 sys3(long n, i64 a, i64 b, i64 c) { return sys6(n, a, b, c, 0, 0, 0); }
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d) { return sys6(n, a, b, c, d, 0, 0); }
static inline i64 sys1(long n, i64 a) { return sys6(n, a, 0, 0, 0, 0, 0); }

#define SYS_read 63
#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_mkdirat 34
#define SYS_mount 40
#define SYS_umount2 39
#define SYS_exit 93

static int outfd = -1;
static char buf[65536];
static int blen = 0;

static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static void out_file(const char *path) { outfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0); }

static void out(const char *s) {
    int l = (int)slen(s);
    if (outfd >= 0) sys3(SYS_write, outfd, (i64)s, l);
    if (blen + l < (int)sizeof(buf) - 1) { for (int i = 0; i < l; i++) buf[blen++] = s[i]; buf[blen] = 0; }
}

static void out_hex(const char *pfx, i64 v) {
    char b[64]; int i = 0;
    for (int j = 0; pfx[j]; j++) b[i++] = pfx[j];
    char t[18]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { int d = v & 0xf; t[n++] = d < 10 ? '0' + d : 'a' + d - 10; v >>= 4; }
    b[i++] = '0'; b[i++] = 'x';
    char q[18]; int k = 0; while (n) q[k++] = t[--n];
    for (int j = 0; j < k; j++) b[i++] = q[j];
    b[i++] = '\n'; b[i] = 0;
    out(b);
}

static void out_dec(const char *pfx, i64 v) {
    out(pfx);
    char b[24]; int n = 0;
    if (v < 0) { out("-"); v = -v; }
    if (v == 0) b[n++] = '0';
    while (v > 0) { b[n++] = '0' + (v % 10); v /= 10; }
    char o[24]; int k = 0; while (n) o[k++] = b[--n];
    o[k] = 0;
    out(o);
    out("\n");
}

static void cat_file(const char *path, int maxlen) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY, 0, 0, 0);
    if (fd < 0) { out("  open failed: "); out(path); out("\n"); return; }
    char tmp[513];
    int total = 0;
    for (;;) {
        i64 n = sys3(SYS_read, fd, (i64)tmp, 512);
        if (n <= 0) break;
        tmp[n] = 0;
        /* strip newlines for compactness */
        for (int i = 0; i < n; i++) {
            char c = tmp[i];
            if (c == '\n') { if (blen < (int)sizeof(buf) - 2) { buf[blen++] = '|'; } }
            else if (c != '\r') { if (blen < (int)sizeof(buf) - 2) { buf[blen++] = c; } }
        }
        total += (int)n;
        if (total > maxlen) break;
    }
    sys1(SYS_close, fd);
    out("\n");
}

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data/h7-port-test-store/lead", 0755);
    out_file("/mnt/data/h7-port-test-store/lead/stage2-result.txt");
    out("H7BRINGUP stage2: started as PID1 child\n");

    /* kernel identity */
    out("== /proc/version ==\n  ");
    {
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/version", O_RDONLY, 0, 0, 0);
        if (fd < 0) {
            out("(proc not mounted yet, mounting at /mnt/proc)\n");
            sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/proc", 0755);
            int r = (int)sys6(SYS_mount, (i64)"proc", (i64)"/mnt/proc", (i64)"proc", 0, (i64)"", 0);
            out_hex("  mount proc ret=", r);
            fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/proc/version", O_RDONLY, 0, 0, 0);
        }
        if (fd >= 0) {
            char tmp[513];
            i64 n = sys3(SYS_read, fd, (i64)tmp, 512);
            if (n > 0) { tmp[n] = 0; out("  "); out(tmp); }
            sys1(SYS_close, fd);
        } else {
            out("  /proc/version unavailable\n");
        }
    }

    /* filesystems / loop / block device exposure */
    out("== /proc/filesystems ==\n");
    cat_file("/proc/filesystems", 4096);
    out("== /proc/devices (block) ==\n");
    cat_file("/proc/devices", 4096);

    /* the staged donor image must be readable from early boot */
    out("== H7 system.img readable? ==\n");
    {
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/data/h7-port-test-store/system.img", O_RDONLY, 0, 0, 0);
        if (fd < 0) {
            out("  open system.img FAILED\n");
        } else {
            unsigned char magic[4096];
            i64 n = sys3(SYS_read, fd, (i64)magic, 4096);
            out_dec("  read bytes=", n);
            if (n >= 1024) {
                /* EROFS superblock: magic 0xE0F5E1E2 at offset 1024 */
                unsigned int m = (unsigned int)magic[1024] | ((unsigned int)magic[1025] << 8) |
                                 ((unsigned int)magic[1026] << 16) | ((unsigned int)magic[1027] << 24);
                out_hex("  erofs magic@1024=", (i64)m);
            }
            sys1(SYS_close, fd);
        }
    }

    /* can we create a loop device node and open it? (read-only probe) */
    out("== loop device node probe ==\n");
    {
        i64 r = sys4(33 /* mknodat */, AT_FDCWD, (i64)"/dev/loop0", 0020000 | 0600, (7 << 8));
        out_hex("  mknod /dev/loop0 ret=", r);
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/loop0", O_RDWR, 0, 0, 0);
        out_dec("  open /dev/loop0 fd=", fd);
        if (fd >= 0) sys1(SYS_close, fd);
    }

    /* early-boot device node inventory expectations */
    out("== /dev listing ==\n");
    {
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev", O_RDONLY | 040000 /* O_DIRECTORY */, 0, 0, 0);
        if (fd < 0) { out("  /dev open failed\n"); }
        else {
            char dbuf[4096];
            i64 n;
            while ((n = sys3(61 /* getdents64 */, fd, (i64)dbuf, 4096)) > 0) {
                i64 off = 0;
                while (off < n) {
                    unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
                    char *name = dbuf + off + 19;
                    out("  "); out(name); out("\n");
                    off += reclen;
                }
            }
            sys1(SYS_close, fd);
        }
    }

    out("H7BRINGUP stage2: done, exit 0\n");
    sys1(93 /* exit */, 0);
    for (;;) {}
}
