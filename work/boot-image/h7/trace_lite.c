/*
 * trace_lite.c - light LD_PRELOAD helper for the donor H7 init (v2-equivalent).
 *
 * Only logs device-path opens (path + timestamp + pid) into /cache/h7hook.log
 * and keeps a 2 s heartbeat thread that also writes "kick" to DBY's hungtask
 * userlist. No write()/ioctl()/syscall() interception (kept light: the heavier
 * v3 helper reproducibly slowed init enough to hit the ~31 s reset).
 */
typedef long i64;

#define AT_FDCWD (-100)
#define O_WRONLY 1
#define O_CREAT 0100
#define O_APPEND 02000
#define O_RDONLY 0

#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_nanosleep 101
#define SYS_getpid 172
#define SYS_gettid 178
#define SYS_clone 220
#define SYS_mmap 222
#define SYS_exit 93
#define SYS_fsync 82
#define SYS_clock_gettime 113

#define CLONE_VM 0x00000100
#define CLONE_FS 0x00000200
#define CLONE_FILES 0x00000400
#define CLONE_SIGHAND 0x00000800
#define CLONE_THREAD 0x00010000
#define CLONE_SYSVSEM 0x00040000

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

static int logfd = -1;
static void log_open(void) {
    if (logfd >= 0) return;
    logfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/cache/h7hook.log",
                      O_WRONLY | O_CREAT | O_APPEND, 0644, 0, 0);
    if (logfd < 0)
        logfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_WRONLY, 0, 0, 0);
}
static void append_num(char *b, int *i, i64 v) {
    char t[24]; int n = 0;
    if (v < 0) v = -v;
    if (v == 0) t[n++] = '0';
    while (v > 0 && n < 20) { t[n++] = '0' + (v % 10); v /= 10; }
    while (n > 0) b[(*i)++] = t[--n];
}
static void log_line(const char *text) {
    log_open();
    if (logfd < 0) return;
    char b[256]; int i = 0;
    i64 ts[2]; ts[0] = 0; ts[1] = 0;
    sys4(SYS_clock_gettime, 1, (i64)ts, 0, 0);
    b[i++] = '['; append_num(b, &i, ts[0]); b[i++] = '.';
    i64 ms = ts[1] / 1000000;
    if (ms < 100) b[i++] = '0';
    if (ms < 10) b[i++] = '0';
    append_num(b, &i, ms);
    b[i++] = ' '; b[i++] = 'p'; append_num(b, &i, sys1(SYS_getpid, 0));
    b[i++] = ' '; b[i++] = 't'; append_num(b, &i, sys1(SYS_gettid, 0));
    b[i++] = ']'; b[i++] = ' ';
    while (*text && i < 220) b[i++] = *text++;
    b[i++] = '\n';
    sys3(SYS_write, logfd, (i64)b, i);
    sys1(SYS_fsync, logfd);
}
static void log_open_path(const char *path, int ok) {
    log_open();
    if (logfd < 0) return;
    char b[256]; int i = 0;
    i64 ts[2]; ts[0] = 0; ts[1] = 0;
    sys4(SYS_clock_gettime, 1, (i64)ts, 0, 0);
    b[i++] = '['; append_num(b, &i, ts[0]); b[i++] = '.';
    i64 ms = ts[1] / 1000000;
    if (ms < 100) b[i++] = '0';
    if (ms < 10) b[i++] = '0';
    append_num(b, &i, ms);
    b[i++] = ' '; b[i++] = 'p'; append_num(b, &i, sys1(SYS_getpid, 0));
    b[i++] = ' '; b[i++] = 't'; append_num(b, &i, sys1(SYS_gettid, 0));
    b[i++] = ']';
    b[i++] = ' ';
    const char *pre = ok ? "OPEN_OK " : "OPEN_FAIL ";
    while (*pre) b[i++] = *pre++;
    if (path) { int k = 0; while (path[k] && i < 240) { b[i++] = path[k++]; } }
    b[i++] = '\n';
    sys3(SYS_write, logfd, (i64)b, i);
    sys1(SYS_fsync, logfd);
}
static int is_devish(const char *p) {
    if (!p || p[0] != '/') return 0;
    if (p[1] == 'd' && p[2] == 'e' && p[3] == 'v') return 1;
    if (p[1] == 's' && p[2] == 'y' && p[3] == 's') return 1;
    if (p[1] == 'p' && p[2] == 'r' && p[3] == 'o') return 1;
    if (p[1] == 'm' && p[2] == 'i' && p[3] == 's') return 1;
    return 0;
}

int open(const char *path, int flags, ...) {
    __builtin_va_list ap;
    int mode = 0;
    if (flags & O_CREAT) {
        __builtin_va_start(ap, flags);
        mode = (int)__builtin_va_arg(ap, i64);
        __builtin_va_end(ap);
    }
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, flags, mode, 0, 0);
    if (is_devish(path)) log_open_path(path, fd >= 0);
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
    if (is_devish(path)) log_open_path(path, fd >= 0);
    return fd;
}

static void kick_once(void) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/hungtask/userlist", O_WRONLY, 0, 0, 0);
    if (fd < 0) return;
    sys6(SYS_write, fd, (i64)"kick", 4, 0, 0, 0);
    sys6(SYS_close, fd, 0, 0, 0, 0, 0);
}
static void kick_loop(void) {
    for (;;) {
        kick_once();
        log_line("TICK");
        i64 ts[2]; ts[0] = 2; ts[1] = 0;
        sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0);
    }
}

__attribute__((constructor)) static void trace_start(void) {
    log_line("=== TRACE_LITE loaded ===");
    if (sys1(SYS_getpid, 0) != 1) return;
    i64 st = sys6(SYS_mmap, 0, 65536, 3, 0x22, -1, 0);
    if (st <= 0) return;
    i64 flags = CLONE_VM | CLONE_FS | CLONE_FILES | CLONE_SIGHAND | CLONE_THREAD | CLONE_SYSVSEM;
    i64 r = sys6(SYS_clone, flags, st + 65536, 0, 0, 0, 0);
    if (r == 0) { kick_loop(); sys1(SYS_exit, 0); }
    kick_once();
}
