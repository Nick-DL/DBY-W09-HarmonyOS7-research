/*
 * h7trace_helper.c (v3) - diagnostic LD_PRELOAD library for the donor H7 init.
 *
 * Records the donor init's device activity into /cache/h7hook.log (cache is
 * bind-mounted into the new root by the initrd). Every line is timestamped
 * (CLOCK_MONOTONIC), tagged with pid/tid, and fsynced immediately so that it
 * survives a hard reset.
 *
 * Logged:
 *   OPEN/OPENAT   - device-ish paths (/dev, /sys, /proc, /misc)
 *   WRITE         - writes to /dev/* and watchdog/bootfail/power-ish paths
 *   IOCTL         - all ioctls (fd mapped to its open path when known)
 *   SYSCALL       - libc syscall() for a small watch list
 *   TICK          - every 2 s heartbeat from a PID1 thread
 *   REBOOT        - intercepted reboot()/syscall(SYS_reboot)
 */
typedef long i64;
typedef unsigned long u64;

#define AT_FDCWD (-100)
#define O_WRONLY 1
#define O_CREAT 0100
#define O_APPEND 02000
#define O_RDONLY 0

#define SYS_write 64
#define SYS_read 63
#define SYS_openat 56
#define SYS_close 57
#define SYS_nanosleep 101
#define SYS_getpid 172
#define SYS_gettid 178
#define SYS_clone 220
#define SYS_mmap 222
#define SYS_exit 93
#define SYS_ioctl 29
#define SYS_reboot 142
#define SYS_fsync 82
#define SYS_clock_gettime 113

#define CLONE_VM 0x00000100
#define CLONE_FS 0x00000200
#define CLONE_FILES 0x00000400
#define CLONE_SIGHAND 0x00000800
#define CLONE_THREAD 0x00010000
#define CLONE_SYSVSEM 0x00040000

#define MAXMAP 512
#define PATHLEN 112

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
static inline i64 sys1(long n, i64 a) { return sys6(n, a, 0, 0, 0, 0, 0); }
static inline i64 sys3(long n, i64 a, i64 b, i64 c) { return sys6(n, a, b, c, 0, 0, 0); }
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d) { return sys6(n, a, b, c, d, 0, 0); }

static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }
static int is_num(char c) { return c >= '0' && c <= '9'; }
static int is_alpha(char c) { return (c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z'); }

/* ---- fd -> path map ---- */
static char fdpath[MAXMAP][PATHLEN];
static unsigned char fdused[MAXMAP];

static void map_fd(int fd, const char *path) {
    if (fd < 0 || fd >= MAXMAP || !path) return;
    int i = 0;
    while (path[i] && i < PATHLEN - 1) { fdpath[fd][i] = path[i]; i++; }
    fdpath[fd][i] = 0;
    fdused[fd] = 1;
}
static const char *get_fdpath(int fd) {
    if (fd < 0 || fd >= MAXMAP || !fdused[fd]) return 0;
    return fdpath[fd];
}

/* ---- persistent log ---- */
static int logfd = -1;

static void append_num(char *b, int *i, i64 v) {
    char t[24]; int n = 0;
    if (v < 0) v = -v;
    if (v == 0) t[n++] = '0';
    while (v > 0 && n < 20) { t[n++] = '0' + (v % 10); v /= 10; }
    while (n > 0) b[(*i)++] = t[--n];
}

static void log_open(void) {
    if (logfd >= 0) return;
    logfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/cache/h7hook.log",
                      O_WRONLY | O_CREAT | O_APPEND, 0644, 0, 0);
    if (logfd < 0) {
        logfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_WRONLY, 0, 0, 0);
    }
}

/* one line: [mono_sec.ms pid=tid] text */
static void log_line(const char *text, i64 extra1) {
    log_open();
    if (logfd < 0) return;
    char b[256]; int i = 0;
    i64 ts[2]; ts[0] = 0; ts[1] = 0;
    sys4(SYS_clock_gettime, 1 /*MONOTONIC*/, (i64)ts, 0, 0);
    b[i++] = '['; append_num(b, &i, ts[0]); b[i++] = '.';
    i64 ms = ts[1] / 1000000;
    if (ms < 100) b[i++] = '0';
    if (ms < 10) b[i++] = '0';
    append_num(b, &i, ms); b[i++] = ' ';
    b[i++] = 'p'; append_num(b, &i, sys1(SYS_getpid, 0));
    b[i++] = ' '; b[i++] = 't'; append_num(b, &i, sys1(SYS_gettid, 0));
    b[i++] = ']'; b[i++] = ' ';
    while (*text && i < 220) b[i++] = *text++;
    if (extra1 != -999) {
        b[i++] = ' '; append_num(b, &i, extra1);
    }
    b[i++] = '\n';
    sys3(SYS_write, logfd, (i64)b, i);
    sys1(SYS_fsync, logfd);
}

static void log_path(const char *pfx, const char *path) {
    log_open();
    if (logfd < 0) return;
    char b[256]; int i = 0;
    i64 ts[2]; ts[0] = 0; ts[1] = 0;
    sys4(SYS_clock_gettime, 1, (i64)ts, 0, 0);
    b[i++] = '['; append_num(b, &i, ts[0]); b[i++] = '.';
    i64 ms = ts[1] / 1000000;
    if (ms < 100) b[i++] = '0';
    if (ms < 10) b[i++] = '0';
    append_num(b, &i, ms); b[i++] = ' ';
    b[i++] = 'p'; append_num(b, &i, sys1(SYS_getpid, 0));
    b[i++] = ' '; b[i++] = 't'; append_num(b, &i, sys1(SYS_gettid, 0));
    b[i++] = ']'; b[i++] = ' ';
    while (*pfx && i < 60) b[i++] = *pfx++;
    b[i++] = ' ';
    if (path) { int k = 0; while (path[k] && i < 250) { b[i++] = path[k++]; } }
    b[i++] = '\n';
    sys3(SYS_write, logfd, (i64)b, i);
    sys1(SYS_fsync, logfd);
}

static void log_hex4(const char *pfx, i64 v1, i64 v2) {
    char tmp[96]; int i = 0;
    const char *hex = "0123456789abcdef";
    while (*pfx && i < 40) tmp[i++] = *pfx++;
    tmp[i++] = ' ';
    i64 x = v1;
    char t[24]; int n = 0;
    if (x == 0) t[n++] = '0';
    while (x > 0 && n < 20) { t[n++] = hex[x & 15]; x >>= 4; }
    while (n > 0) tmp[i++] = t[--n];
    tmp[i++] = ' ';
    x = v2; n = 0;
    if (x == 0) t[n++] = '0';
    while (x > 0 && n < 20) { t[n++] = hex[x & 15]; x >>= 4; }
    while (n > 0) tmp[i++] = t[--n];
    tmp[i] = 0;
    log_line(tmp, -999);
}

/* ---- filters ---- */
static int is_devish(const char *p) {
    if (!p || p[0] != '/') return 0;
    if (p[1] == 'd' && p[2] == 'e' && p[3] == 'v') return 1;
    if (p[1] == 's' && p[2] == 'y' && p[3] == 's') return 1;
    if (p[1] == 'p' && p[2] == 'r' && p[3] == 'o') return 1;
    if (p[1] == 'm' && p[2] == 'i' && p[3] == 's') return 1;
    return 0;
}

static int is_interesting_write_path(const char *p) {
    if (!p) return 0;
    if (p[0] == '/' && p[1] == 'd' && p[2] == 'e' && p[3] == 'v') {
        /* only a subset of /dev writes to keep volume low */
        const char *keys[] = {"watchdog", "wdt", "bootfail", "power", "hungtask",
                              "kmsg", "console", "init_watchdog", "bbox", "misc"};
        for (int k = 0; k < 10; k++) {
            const char *q = keys[k];
            while (*q) {
                const char *r = p; int found = 0;
                while (*r) {
                    const char *a = r; const char *b = q;
                    while (*a && *b && *a == *b) { a++; b++; }
                    if (!*b) { found = 1; break; }
                    r++;
                }
                if (found) return 1;
                q = keys[k]; /* unreachable but keeps simple */
                break;
            }
        }
    }
    return 0;
}

/* ---- hooks ---- */
int open(const char *path, int flags, ...) {
    __builtin_va_list ap;
    int mode = 0;
    if (flags & O_CREAT) {
        __builtin_va_start(ap, flags);
        mode = (int)__builtin_va_arg(ap, i64);
        __builtin_va_end(ap);
    }
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, flags, mode, 0, 0);
    if (fd >= 0) map_fd(fd, path);
    if (is_devish(path)) log_path(fd >= 0 ? "OPEN_OK" : "OPEN_FAIL", path);
    return fd;
}

int openat(int dirfd, const char *path, int flags, ...) {
    __builtin_va_list ap;
    int mode = 0;
    if (flags & O_CREAT) {
        __builtin_va_start(ap, flags);
        mode = (int)__builtin_va_arg(ap, i64);
        __builtin_va_end(ap);
    }
    int fd = (int)sys6(SYS_openat, dirfd, (i64)path, flags, mode, 0, 0);
    if (fd >= 0) map_fd(fd, path);
    if (is_devish(path)) log_path(fd >= 0 ? "OPENAT_OK" : "OPENAT_FAIL", path);
    return fd;
}

i64 write(int fd, const void *buf, u64 n) {
    const char *path = get_fdpath(fd);
    i64 r = sys3(SYS_write, fd, (i64)buf, (i64)n);
    if (is_interesting_write_path(path)) {
        char txt[200]; int i = 0;
        const char *pre = "WRITE ";
        while (*pre) txt[i++] = *pre++;
        int k = 0;
        if (path) { while (path[k] && i < 80) { txt[i++] = path[k++]; } }
        txt[i++] = ' '; txt[i++] = '='; txt[i++] = ' ';
        if (n > 0 && buf) {
            const unsigned char *p = (const unsigned char *)buf;
            i64 lim = (n < 48) ? n : 48;
            for (i64 j = 0; j < lim; j++) {
                unsigned char c = p[j];
                if (c >= 32 && c < 127) txt[i++] = (char)c;
                else if (c == '\n') txt[i++] = '|';
                else txt[i++] = '.';
            }
        }
        txt[i] = 0;
        log_line(txt, -999);
    }
    return r;
}

int ioctl(int fd, unsigned long req, ...) {
    __builtin_va_list ap;
    __builtin_va_start(ap, req);
    i64 arg = __builtin_va_arg(ap, i64);
    __builtin_va_end(ap);
    const char *path = get_fdpath(fd);
    char txt[160]; int i = 0;
    const char *pre = "IOCTL ";
    while (*pre) txt[i++] = *pre++;
    if (path) { int k = 0; while (path[k] && i < 100) { txt[i++] = path[k++]; } }
    txt[i] = 0;
    i64 r = sys4(SYS_ioctl, fd, (i64)req, arg, (i64)0);
    log_line(txt, -999);          /* line with path */
    log_hex4("  req", (i64)req, arg);
    log_hex4("  ret", r, 0);
    return (int)r;
}

int reboot(int cmd) {
    log_hex4("REBOOT(cmd)", (i64)cmd, 0);
    return 0;
}

long syscall(long n, ...) {
    __builtin_va_list ap;
    __builtin_va_start(ap, n);
    i64 a1 = __builtin_va_arg(ap, i64);
    i64 a2 = __builtin_va_arg(ap, i64);
    i64 a3 = __builtin_va_arg(ap, i64);
    i64 a4 = __builtin_va_arg(ap, i64);
    i64 a5 = __builtin_va_arg(ap, i64);
    i64 a6 = __builtin_va_arg(ap, i64);
    __builtin_va_end(ap);
    if (n == SYS_reboot) {
        log_hex4("SYSCALL(reboot) cmd", a3, 0);
        return 0;
    }
    if (n == SYS_ioctl || n == 40 /*mount*/ || n == 33 /*mknodat*/ || n == 142 || n == 129 /*kill*/) {
        char tmp[64]; int i = 0;
        const char *pre = "SYSCALL ";
        while (*pre) tmp[i++] = *pre++;
        append_num(tmp, &i, n);
        tmp[i] = 0;
        log_hex4(tmp, a1, a2);
    }
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a1;
    register i64 x1 asm("x1") = a2;
    register i64 x2 asm("x2") = a3;
    register i64 x3 asm("x3") = a4;
    register i64 x4 asm("x4") = a5;
    register i64 x5 asm("x5") = a6;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory");
    return x0;
}

/* ---- PID1 watchdog kick + heartbeat thread ---- */
static void kick_once(void) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/hungtask/userlist", O_WRONLY, 0, 0, 0);
    if (fd < 0) return;
    sys6(SYS_write, fd, (i64)"kick", 4, 0, 0, 0);
    sys6(SYS_close, fd, 0, 0, 0, 0, 0);
}

static void kick_loop(void) {
    for (;;) {
        kick_once();
        log_line("TICK", -999);
        i64 ts[2]; ts[0] = 2; ts[1] = 0;
        sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0);
    }
}

__attribute__((constructor)) static void h7trace_start(void) {
    log_line("=== H7TRACE v3 loaded ===", -999);
    if (sys1(SYS_getpid, 0) != 1) return;  /* trace only PID1 process */
    i64 st = sys6(SYS_mmap, 0, 65536, 3, 0x22, -1, 0);
    if (st <= 0) return;
    i64 flags = CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | CLONE_SYSVSEM;
    i64 r = sys6(SYS_clone, flags, st + 65536, 0, 0, 0, 0);
    if (r == 0) { kick_loop(); sys1(SYS_exit, 0); }
    kick_once();
}
