/* render syscall tracer (LD_PRELOAD into H7 render_service on DBY).
 * Logs open/openat/ioctl/mmap with fd->path mapping to
 * /cache/h7-bringup/render-trace.log (visible in recovery chroot as
 * /cache/h7-bringup/... because /usr/cache is bind-mounted to the real cache).
 * Freestanding raw-syscall implementation: no libc dependency, no recursion.
 */
typedef long i64;
typedef unsigned long u64;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_APPEND 02000
#define O_CLOEXEC 02000000

#define SYS_openat 56
#define SYS_close 57
#define SYS_write 64
#define SYS_ioctl 29
#define SYS_gettid 178
#define SYS_mmap 222
#define SYS_fsync 82

#define LOG_PATH "/cache/h7-bringup/render-trace.log"
#define FDMAX 1024

static i64 g_logfd = -1;
static i64 g_kmsgfd = -1;
static char g_fdpath[FDMAX][128];
static char g_line[256];

static inline i64 sys1(long n, i64 a)
{
    register i64 x8 asm("x8") = n; register i64 x0 asm("x0") = a;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory"); return x0;
}
static inline i64 sys2(long n, i64 a, i64 b)
{
    register i64 x8 asm("x8") = n; register i64 x0 asm("x0") = a; register i64 x1 asm("x1") = b;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1) : "memory"); return x0;
}
static inline i64 sys3(long n, i64 a, i64 b, i64 c)
{
    register i64 x8 asm("x8") = n; register i64 x0 asm("x0") = a; register i64 x1 asm("x1") = b; register i64 x2 asm("x2") = c;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory"); return x0;
}
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d)
{
    register i64 x8 asm("x8") = n; register i64 x0 asm("x0") = a; register i64 x1 asm("x1") = b; register i64 x2 asm("x2") = c; register i64 x3 asm("x3") = d;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory"); return x0;
}
static inline i64 sys6(long n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f)
{
    register i64 x8 asm("x8") = n; register i64 x0 asm("x0") = a; register i64 x1 asm("x1") = b; register i64 x2 asm("x2") = c;
    register i64 x3 asm("x3") = d; register i64 x4 asm("x4") = e; register i64 x5 asm("x5") = f;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5) : "memory"); return x0;
}

static int slen(const char *s) { int n = 0; while (s[n]) n++; return n; }
static void scpy(char *d, const char *s, int cap)
{
    int i = 0;
    while (s[i] && i < cap - 1) { d[i] = s[i]; i++; }
    d[i] = 0;
}
static int u2s(char *b, u64 v)
{
    char t[24]; int n = 0;
    if (v == 0) { b[0] = '0'; return 1; }
    while (v > 0 && n < 23) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) b[i] = t[n - 1 - i];
    return n;
}
static int i2s(char *b, i64 v)
{
    if (v < 0) { b[0] = '-'; return 1 + u2s(b + 1, (u64)(-v)); }
    return u2s(b, (u64)v);
}
static int h2s(char *b, u64 v)
{
    const char *hx = "0123456789abcdef";
    char t[24]; int n = 0;
    if (v == 0) { b[0] = '0'; return 1; }
    while (v > 0 && n < 23) { t[n++] = hx[v & 0xf]; v >>= 4; }
    for (int i = 0; i < n; i++) b[i] = t[n - 1 - i];
    return n;
}

static void put(char **p, const char *s, int max)
{
    int n = slen(s);
    if (n > max) n = max;
    for (int i = 0; i < n; i++) *(*p)++ = s[i];
}
static void puti(char **p, i64 v, int max)
{
    char t[24]; int n = i2s(t, v);
    if (n > max) n = max;
    for (int i = 0; i < n; i++) *(*p)++ = t[i];
}
static void puth(char **p, u64 v, int max)
{
    char t[24]; int n = h2s(t, v);
    if (n > max) n = max;
    for (int i = 0; i < n; i++) *(*p)++ = t[i];
}

static void emit(char *buf, int n)
{
    if (g_logfd < 0) {
        g_logfd = sys4(SYS_openat, AT_FDCWD, (i64)LOG_PATH, O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0644);
        if (g_logfd < 0) return;
    }
    sys3(SYS_write, g_logfd, (i64)buf, n);
    sys1(82 /*fsync*/, g_logfd);
    if (g_kmsgfd < 0) {
        g_kmsgfd = sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY | O_CLOEXEC, 0);
    }
    if (g_kmsgfd >= 0) {
        char kb[300];
        int i = 0;
        const char *tag = "RT: ";
        while (tag[i]) { kb[i] = tag[i]; i++; }
        int j = 0;
        while (j < n && i < (int)sizeof(kb) - 2) { kb[i++] = buf[j++]; }
        kb[i++] = '\n';
        sys3(SYS_write, g_kmsgfd, (i64)kb, i);
    }
}

static void tlog_open(const char *tag, const char *path, i64 ret, i64 tid)
{
    char *p = g_line;
    char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8);
    put(&p, tag, 4);
    if (path) {
        put(&p, " ", 1);
        /* copy path but cap to avoid overflow of g_line */
        int room = (int)(end - p) - 40;
        put(&p, path, room > 0 ? room : 0);
    }
    put(&p, " ret=", 5);
    puti(&p, ret, 12);
    put(&p, "\n", 1);
    emit(g_line, (int)(p - g_line));
}

__attribute__((constructor)) static void trace_init(void)
{
    i64 pid = 0;
    char *q = g_line;
    put(&q, "TRACE-LOADED pid=", 17);
    puti(&q, pid, 8);
    put(&q, "\n", 1);
    emit(g_line, (int)(q - g_line));
}

i64 openat(i64 dirfd, const char *path, i64 flags, i64 mode)
{
    i64 r = sys4(SYS_openat, dirfd, (i64)path, flags, mode);
    i64 tid = sys1(SYS_gettid, 0);
    if (r >= 0 && r < FDMAX) scpy(g_fdpath[r], path, 128);
    if (r < 0) tlog_open("O-", path, r, tid);
    else {
        tlog_open("O+", path, r, tid);
    }
    return r;
}

i64 open(const char *path, i64 flags, i64 mode)
{
    return openat(AT_FDCWD, path, flags, mode);
}

i64 ioctl(i64 fd, u64 req, i64 arg)
{
    i64 r = sys3(SYS_ioctl, fd, (i64)req, arg);
    i64 tid = sys1(SYS_gettid, 0);
    char *p = g_line;
    char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8);
    put(&p, " I fd=", 7);
    puti(&p, fd, 6);
    put(&p, " req=", 5);
    puth(&p, req, 10);
    if (fd >= 0 && fd < FDMAX && g_fdpath[fd][0]) {
        put(&p, " ", 1);
        int room = (int)(end - p) - 40;
        put(&p, g_fdpath[fd], room > 0 ? room : 0);
    }
    put(&p, " ret=", 5);
    puti(&p, r, 12);
    put(&p, "\n", 1);
    emit(g_line, (int)(p - g_line));
    return r;
}

i64 mmap(void *addr, i64 len, i64 prot, i64 flags, i64 fd, i64 off)
{
    i64 r = sys6(SYS_mmap, (i64)addr, len, prot, flags, fd, off);
    i64 tid = sys1(SYS_gettid, 0);
    char *p = g_line;
    char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8);
    put(&p, " M fd=", 6);
    puti(&p, fd, 6);
    put(&p, " len=", 5);
    puti(&p, len, 12);
    if (fd >= 0 && fd < FDMAX && g_fdpath[fd][0]) {
        put(&p, " ", 1);
        int room = (int)(end - p) - 40;
        put(&p, g_fdpath[fd], room > 0 ? room : 0);
    }
    put(&p, " ret=", 5);
    puth(&p, (u64)r, 18);
    put(&p, "\n", 1);
    emit(g_line, (int)(p - g_line));
    return r;
}
i64 open64(const char *path, i64 flags, i64 mode)
{
    return openat(AT_FDCWD, path, flags, mode);
}

i64 newfstatat(i64 dirfd, const char *path, i64 buf, i64 flags)
{
    i64 r = sys4(79 /*newfstatat*/, dirfd, (i64)path, buf, flags);
    i64 tid = sys1(SYS_gettid, 0);
    char *p = g_line; char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8); put(&p, " S ", 3);
    int room = (int)(end - p) - 40;
    put(&p, path, room > 0 ? room : 0);
    put(&p, " ret=", 5); puti(&p, r, 12); put(&p, "\n", 1);
    emit(g_line, (int)(p - g_line));
    return r;
}

i64 faccessat(i64 dirfd, const char *path, i64 mode, i64 flags)
{
    i64 r = sys4(269 /*faccessat*/, dirfd, (i64)path, mode, flags);
    i64 tid = sys1(SYS_gettid, 0);
    char *p = g_line; char *end = g_line + sizeof(g_line) - 2;
    puti(&p, tid, 8); put(&p, " A ", 3);
    int room = (int)(end - p) - 40;
    put(&p, path, room > 0 ? room : 0);
    put(&p, " ret=", 5); puti(&p, r, 12); put(&p, "\n", 1);
    emit(g_line, (int)(p - g_line));
    return r;
}
