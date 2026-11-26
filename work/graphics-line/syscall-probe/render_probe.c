/*
 * render_probe.c — freestanding LD_PRELOAD syscall probe for H7 render_service on DBY-W09.
 *
 * 目标：render_service 启动后 2~6s 设备复位（AP_S_PANIC，pstore/loglevel 限制导致抓不到
 * panic 文本）。本探针 hook open/openat/ioctl/access/stat/mmap/mprotect/close/dup 等，
 * 把每次调用追加写入 /cache/h7-bringup/render-syscall.log（chroot 内路径；宿主是
 * /mnt/cache/h7-bringup/render-syscall.log），用于定位“复位前最后的设备/ioctl 操作”。
 *
 * 设计约束：
 *  - 完全 freestanding：不依赖 libc/musl，全部 raw aarch64 syscall（svc #0）；
 *  - 不可重入：hook 内部只调 raw syscall 与本地格式化函数，绝不回调 libc；
 *  - 单行单次 write(O_APPEND)，硬复位后 cache 分区仍可保留大部分内容；
 *  - 默认只对目标进程生效（comm/cmdline 命中 RTRACE_TARGET），其它服务只承担一次构造检查；
 *  - 限速：默认每类调用每秒最多 200 行；总行数上限默认 300000；
 *  - 可选周期 fsync（默认 300ms），提高硬复位前落盘概率。
 *
 * 构建：见 build_probe.sh（clang --target=aarch64-linux-gnu -nostdlib -shared -fuse-ld=lld）
 * 产物：librtrace.so（无 DT_NEEDED、无 UND 符号、aarch64）。
 *
 * 环境变量（进程启动时读取，用于注入侧微调）：
 *  RTRACE_ENABLE=0        关闭探针（默认 1）
 *  RTRACE_TARGET=a,b      目标匹配子串（comm 或 cmdline），默认 "render_service"
 *  RTRACE_LOG=/path       覆盖日志路径
 *  RTRACE_RATE=200        每类每秒最大行数
 *  RTRACE_MAX_LINES=300000 总行数上限
 *  RTRACE_FSYNC_MS=300    周期 fsync 间隔（0 关闭）
 *  RTRACE_DEBUG=1         即使未命中目标也写一条 L 行（用于验证注入是否生效，慎用）
 */

typedef long long i64;
typedef unsigned long long u64;
typedef unsigned int u32;
typedef int i32;
typedef unsigned char u8;
typedef unsigned long usize;

#define EXPORT __attribute__((visibility("default")))
#define HIDDEN __attribute__((visibility("hidden")))

/* ---- aarch64 syscall numbers (asm-generic, 与 DBY 4.19 内核一致) ---- */
#define SYS_getcwd 17
#define SYS_dup 23
#define SYS_dup3 24
#define SYS_fcntl 25
#define SYS_ioctl 29
#define SYS_faccessat 48
#define SYS_openat 56
#define SYS_close 57
#define SYS_read 63
#define SYS_write 64
#define SYS_newfstatat 79
#define SYS_fsync 82
#define SYS_clock_gettime 113
#define SYS_getpid 172
#define SYS_gettid 178
#define SYS_prctl 167
#define SYS_mmap 222
#define SYS_mprotect 226
#define SYS_statx 291
#define SYS_faccessat2 439

#define AT_FDCWD (-100)
#define AT_EMPTY_PATH 0x1000
#define CLOCK_MONOTONIC 1

#define O_RDONLY 00000000
#define O_WRONLY 00000001
#define O_RDWR 00000002
#define O_CREAT 00000100
#define O_APPEND 00002000
#define O_CLOEXEC 02000000

#define PROT_READ 0x1
#define PROT_WRITE 0x2
#define PROT_EXEC 0x4
#define PROT_SEM 0x8
#define PROT_GROWSDOWN 0x01000000
#define PROT_GROWSUP 0x02000000

#define MAP_SHARED 0x01
#define MAP_PRIVATE 0x02
#define MAP_FIXED 0x10
#define MAP_ANONYMOUS 0x20

#define FDMAX 2048
#define PATHMAX 160
#define LINEMAX 512
#define MAX_TARGETS 4
#define ENV_MAX 4096
#define ENV_TARGET_LEN 192

/* ---- raw syscall wrappers ---- */
static inline i64 sys1(i64 n, i64 a)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8) : "memory");
    return x0;
}
static inline i64 sys2(i64 n, i64 a, i64 b)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1) : "memory");
    return x0;
}
static inline i64 sys3(i64 n, i64 a, i64 b, i64 c)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2) : "memory");
    return x0;
}
static inline i64 sys4(i64 n, i64 a, i64 b, i64 c, i64 d)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    register i64 x3 asm("x3") = d;
    asm volatile("svc #0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    return x0;
}
static inline i64 sys6(i64 n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f)
{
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

/* ---- 编译器可能内联产生的外部引用，提供本地 hidden 实现（不当成交织符号） ---- */
HIDDEN void *memcpy(void *dst, const void *src, usize n)
{
    u8 *d = (u8 *)dst;
    const u8 *s = (const u8 *)src;
    while (n--) *d++ = *s++;
    return dst;
}
HIDDEN void *memset(void *dst, int c, usize n)
{
    u8 *d = (u8 *)dst;
    while (n--) *d++ = (u8)c;
    return dst;
}
HIDDEN void *memmove(void *dst, const void *src, usize n)
{
    u8 *d = (u8 *)dst;
    const u8 *s = (const u8 *)src;
    if (d < s) { while (n--) *d++ = *s++; }
    else { d += n; s += n; while (n--) *--d = *--s; }
    return dst;
}
HIDDEN int memcmp(const void *a, const void *b, usize n)
{
    const u8 *x = (const u8 *)a, *y = (const u8 *)b;
    while (n--) { if (*x != *y) return (int)*x - (int)*y; x++; y++; }
    return 0;
}
HIDDEN usize strlen(const char *s)
{
    usize n = 0;
    while (s[n]) n++;
    return n;
}

/* ---- 小工具 ---- */
static int slen(const char *s)
{
    int n = 0;
    while (s[n]) n++;
    return n;
}
static void scpy(char *d, const char *s, int cap)
{
    int i = 0;
    if (cap <= 0) return;
    while (s[i] && i < cap - 1) { d[i] = s[i]; i++; }
    d[i] = 0;
}
static int u2s(char *b, u64 v)
{
    char t[24];
    int n = 0;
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
    char t[24];
    int n = 0;
    if (v == 0) { b[0] = '0'; return 1; }
    while (v > 0 && n < 23) { t[n++] = hx[v & 0xf]; v >>= 4; }
    for (int i = 0; i < n; i++) b[i] = t[n - 1 - i];
    return n;
}

typedef struct { char *p; char *end; } outbuf;
static void out_ch(outbuf *o, char c)
{
    if (o->p < o->end) *o->p++ = c;
}
static void out_s(outbuf *o, const char *s)
{
    while (*s && o->p < o->end) *o->p++ = *s++;
}
static void out_i(outbuf *o, i64 v)
{
    char t[24];
    int n = i2s(t, v);
    for (int i = 0; i < n; i++) out_ch(o, t[i]);
}
static void out_h(outbuf *o, u64 v)
{
    char t[24];
    int n = h2s(t, v);
    for (int i = 0; i < n; i++) out_ch(o, t[i]);
}

/* ---- 全局状态 ---- */
static volatile i64 g_logfd = -1;
static volatile int g_enabled = 0;
static volatile int g_inited = 0;
static volatile int g_lines = 0;
static volatile int g_dropped = 0;
static char g_comm[32];
static char g_cmdline[192];
static char g_logpath[PATHMAX];
static char g_targets[ENV_TARGET_LEN];
static u32 g_rate = 200;              /* RTRACE_RATE：覆盖所有分类每秒上限 */
static u32 g_rates[8] = {200, 200, 150, 60, 60, 60, 100, 60};
static int g_log_fstat = 0;           /* RTRACE_LOG_FSTAT=1 时才记录 fstat（噪音大） */
static int g_max_lines = 300000;
static int g_fsync_ms = 300;
static volatile i64 g_last_fsync = 0;
static volatile i64 g_pid = 0;
static volatile int g_ready = 0; /* 只有 ctor 完成、命中目标后才开始记录 */

struct rlstat { volatile u32 sec; volatile u32 cnt; };
static struct rlstat g_rl[8];

struct fdent { volatile i64 fd; char path[PATHMAX]; };
static struct fdent g_fds[FDMAX];
static volatile int g_fdlock = 0;

static i64 now_ms(void)
{
    i64 ts[2];
    i64 r = sys2(SYS_clock_gettime, CLOCK_MONOTONIC, (i64)ts);
    if (r < 0) return 0;
    return ts[0] * 1000 + ts[1] / 1000000;
}

/* 只尝试加锁，失败就跳过 fd 表更新（避免死锁/阻塞） */
static int fd_trylock(void)
{
    return !__atomic_test_and_set(&g_fdlock, __ATOMIC_ACQUIRE);
}
static void fd_unlock(void)
{
    __atomic_store_n(&g_fdlock, 0, __ATOMIC_RELEASE);
}

static void fd_set(i64 fd, const char *path)
{
    if (fd < 0 || fd >= FDMAX || !path || !path[0]) return;
    if (!fd_trylock()) return;
    scpy(g_fds[fd].path, path, PATHMAX);
    __atomic_store_n(&g_fds[fd].fd, fd, __ATOMIC_RELEASE);
    fd_unlock();
}
static void fd_clear(i64 fd)
{
    if (fd < 0 || fd >= FDMAX) return;
    if (!fd_trylock()) return;
    g_fds[fd].path[0] = 0;
    __atomic_store_n(&g_fds[fd].fd, 0, __ATOMIC_RELEASE);
    fd_unlock();
}
static void fd_copy(i64 from, i64 to)
{
    if (from < 0 || from >= FDMAX || to < 0 || to >= FDMAX) return;
    if (!fd_trylock()) return;
    scpy(g_fds[to].path, g_fds[from].path, PATHMAX);
    __atomic_store_n(&g_fds[to].fd, to, __ATOMIC_RELEASE);
    fd_unlock();
}
/* 返回 fd 对应路径；否则输出 "<fd=N>" */
static const char *fd_path(i64 fd, char *tmp)
{
    if (fd >= 0 && fd < FDMAX) {
        if (fd_trylock()) {
            if (g_fds[fd].path[0]) {
                scpy(tmp, g_fds[fd].path, PATHMAX);
                fd_unlock();
                return tmp;
            }
            fd_unlock();
        }
    }
    {
        char num[24];
        int n = i2s(num, fd);
        int i = 0;
        const char *pre = "<fd=";
        while (pre[i]) { tmp[i] = pre[i]; i++; }
        for (int k = 0; k < n && i < PATHMAX - 2; k++) tmp[i++] = num[k];
        tmp[i++] = '>';
        tmp[i] = 0;
    }
    return tmp;
}

static i64 open_log_once(void)
{
    if (g_logpath[0]) {
        i64 fd = sys4(SYS_openat, AT_FDCWD, (i64)g_logpath,
                      O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0644);
        if (fd >= 0) return fd;
    }
    {
        static const char *paths[3] = {
            "/cache/h7-bringup/render-syscall.log",
            "/cache/render-syscall.log",
            "/tmp/render-syscall.log",
        };
        for (int i = 0; i < 3; i++) {
            i64 fd = sys4(SYS_openat, AT_FDCWD, (i64)paths[i],
                          O_WRONLY | O_APPEND | O_CREAT | O_CLOEXEC, 0644);
            if (fd >= 0) return fd;
        }
    }
    return -1;
}

static void emit_raw(const char *line, int n)
{
    i64 fd = __atomic_load_n(&g_logfd, __ATOMIC_RELAXED);
    if (fd < 0) {
        fd = open_log_once();
        if (fd < 0) return;
        __atomic_store_n(&g_logfd, fd, __ATOMIC_RELAXED);
    }
    if (n <= 0) return;
    i64 r = sys3(SYS_write, fd, (i64)line, n);
    if (r < 0) {
        /* 写失败（例如 fd 被关）：下一条重开 */
        __atomic_store_n(&g_logfd, (i64)-1, __ATOMIC_RELAXED);
        return;
    }
    if (g_fsync_ms > 0) {
        i64 t = now_ms();
        if (t - g_last_fsync >= g_fsync_ms) {
            g_last_fsync = t;
            sys1(SYS_fsync, fd);
        }
    }
}

static int rl_ok(int cat)
{
    if (cat < 0 || cat >= 8) return 1;
    u32 sec = (u32)(now_ms() / 1000);
    struct rlstat *r = &g_rl[cat];
    u32 limit = g_rates[cat];
    u32 w = __atomic_load_n(&r->sec, __ATOMIC_RELAXED);
    if (w != sec) {
        __atomic_store_n(&r->sec, sec, __ATOMIC_RELAXED);
        __atomic_store_n(&r->cnt, 0, __ATOMIC_RELAXED);
    }
    u32 c = __atomic_fetch_add(&r->cnt, 1, __ATOMIC_RELAXED);
    return c < limit;
}

/*
 * 统一行头: t=<ms> p=<pid> T=<tid> C=<comm> F=<func> ...
 * 返回 outbuf，调用者补完后调 flush_line()。
 */
static void line_begin(char *buf, outbuf *o, const char *func, i64 tid)
{
    o->p = buf;
    o->end = buf + LINEMAX - 2;
    out_s(o, "t=");
    out_i(o, now_ms());
    out_s(o, " p=");
    out_i(o, (i64)g_pid);
    out_s(o, " T=");
    out_i(o, tid);
    out_s(o, " C=");
    out_s(o, g_comm[0] ? g_comm : "?");
    out_s(o, " F=");
    out_s(o, func);
}
static void flush_line(char *buf, outbuf *o)
{
    out_ch(o, '\n');
    int n = (int)(o->p - buf);
    if (n >= 2) emit_raw(buf, n);
}

/* 日志分类：0=open 1=ioctl 2=mmap 3=stat 4=access 5=misc 6=mprotect 7=dup */
static void log_open(const char *func, const char *path, i64 flags, i64 mode, i64 ret, i64 tid)
{
    if (!rl_ok(0)) { g_dropped++; return; }
    char buf[LINEMAX];
    outbuf o;
    line_begin(buf, &o, func, tid);
    out_s(&o, " P=");
    out_s(&o, path ? path : "(null)");
    out_s(&o, " fl=0x");
    out_h(&o, (u64)flags);
    if (flags & O_CREAT) {
        out_s(&o, " md=0x");
        out_h(&o, (u64)mode);
    }
    out_s(&o, " r=");
    out_i(&o, ret);
    if (ret < 0) {
        out_s(&o, " e=");
        out_i(&o, -ret);
    }
    flush_line(buf, &o);
}

static void log_ioctl(i64 fd, u64 req, i64 arg, i64 ret, i64 tid)
{
    if (!rl_ok(1)) { g_dropped++; return; }
    char buf[LINEMAX];
    char pt[PATHMAX];
    outbuf o;
    line_begin(buf, &o, "ioctl", tid);
    out_s(&o, " fd=");
    out_i(&o, fd);
    out_s(&o, " req=0x");
    out_h(&o, req);
    /* asm-generic _IOC 解码: dir>>30, size>>16&0x3fff, type>>8, nr */
    out_s(&o, " dir=");
    out_i(&o, (i64)((req >> 30) & 3));
    out_s(&o, " ty=0x");
    out_h(&o, (req >> 8) & 0xff);
    out_s(&o, " nr=");
    out_i(&o, (i64)(req & 0xff));
    out_s(&o, " sz=");
    out_i(&o, (i64)((req >> 16) & 0x3fff));
    out_s(&o, " arg=0x");
    out_h(&o, (u64)arg);
    out_s(&o, " P=");
    out_s(&o, fd_path(fd, pt));
    out_s(&o, " r=");
    out_i(&o, ret);
    if (ret < 0) {
        out_s(&o, " e=");
        out_i(&o, -ret);
    }
    flush_line(buf, &o);
}

static void log_mmap(i64 len, i64 prot, i64 flags, i64 fd, i64 off, i64 ret, i64 tid)
{
    if (!rl_ok(2)) { g_dropped++; return; }
    char buf[LINEMAX];
    char pt[PATHMAX];
    outbuf o;
    line_begin(buf, &o, "mmap", tid);
    out_s(&o, " len=0x");
    out_h(&o, (u64)len);
    out_s(&o, " prot=0x");
    out_h(&o, (u64)prot);
    out_s(&o, " fl=0x");
    out_h(&o, (u64)flags);
    out_s(&o, " fd=");
    out_i(&o, fd);
    out_s(&o, " off=0x");
    out_h(&o, (u64)off);
    out_s(&o, " P=");
    out_s(&o, fd_path(fd, pt));
    if (ret < 0) {
        out_s(&o, " r=");
        out_i(&o, ret);
        out_s(&o, " e=");
        out_i(&o, -ret);
    } else {
        out_s(&o, " r=0x");
        out_h(&o, (u64)ret);
    }
    flush_line(buf, &o);
}

static void log_mprotect(i64 addr, i64 len, i64 prot, i64 ret, i64 tid)
{
    if (!rl_ok(6)) { g_dropped++; return; }
    char buf[LINEMAX];
    outbuf o;
    line_begin(buf, &o, "mprotect", tid);
    out_s(&o, " addr=0x");
    out_h(&o, (u64)addr);
    out_s(&o, " len=0x");
    out_h(&o, (u64)len);
    out_s(&o, " prot=0x");
    out_h(&o, (u64)prot);
    out_s(&o, " r=");
    out_i(&o, ret);
    if (ret < 0) {
        out_s(&o, " e=");
        out_i(&o, -ret);
    }
    flush_line(buf, &o);
}

static void log_stat(const char *func, i64 dirfd, const char *path, i64 flags, i64 ret, i64 tid)
{
    if (!rl_ok(3)) { g_dropped++; return; }
    char buf[LINEMAX];
    char pt[PATHMAX];
    outbuf o;
    line_begin(buf, &o, func, tid);
    if (path) {
        if (dirfd != AT_FDCWD) {
            out_s(&o, " dfd=");
            out_i(&o, dirfd);
        }
        out_s(&o, " P=");
        out_s(&o, path);
    } else {
        out_s(&o, " fd=");
        out_i(&o, dirfd);
        out_s(&o, " P=");
        out_s(&o, fd_path(dirfd, pt));
    }
    out_s(&o, " fl=0x");
    out_h(&o, (u64)flags);
    out_s(&o, " r=");
    out_i(&o, ret);
    if (ret < 0) {
        out_s(&o, " e=");
        out_i(&o, -ret);
    }
    flush_line(buf, &o);
}

static void log_access(const char *func, i64 dirfd, const char *path, i64 mode, i64 flags, i64 ret, i64 tid)
{
    if (!rl_ok(4)) { g_dropped++; return; }
    char buf[LINEMAX];
    outbuf o;
    line_begin(buf, &o, func, tid);
    (void)dirfd;
    out_s(&o, " P=");
    out_s(&o, path ? path : "(null)");
    out_s(&o, " mode=0x");
    out_h(&o, (u64)mode);
    if (flags) {
        out_s(&o, " fl=0x");
        out_h(&o, (u64)flags);
    }
    out_s(&o, " r=");
    out_i(&o, ret);
    if (ret < 0) {
        out_s(&o, " e=");
        out_i(&o, -ret);
    }
    flush_line(buf, &o);
}

static void log_misc(const char *func, i64 a, i64 b, i64 ret, i64 tid)
{
    if (!rl_ok(5)) { g_dropped++; return; }
    char buf[LINEMAX];
    outbuf o;
    line_begin(buf, &o, func, tid);
    out_s(&o, " a=");
    out_i(&o, a);
    out_s(&o, " b=");
    out_i(&o, b);
    out_s(&o, " r=");
    out_i(&o, ret);
    if (ret < 0) {
        out_s(&o, " e=");
        out_i(&o, -ret);
    }
    flush_line(buf, &o);
}

/* ---- 进程/环境初始化（构造器内只用 raw syscall） ---- */
static void read_file(const char *path, char *buf, int cap)
{
    int i = 0;
    if (cap <= 0) return;
    buf[0] = 0;
    i64 fd = sys4(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY | O_CLOEXEC, 0);
    if (fd < 0) return;
    while (i < cap - 1) {
        i64 n = sys3(SYS_read, fd, (i64)(buf + i), cap - 1 - i);
        if (n <= 0) break;
        i += (int)n;
    }
    buf[i] = 0;
    sys1(SYS_close, fd);
    /* 去掉尾部换行 */
    while (i > 0 && (buf[i - 1] == '\n' || buf[i - 1] == '\r')) buf[--i] = 0;
}

static int contains(const char *hay, const char *needle)
{
    if (!needle || !needle[0]) return 0;
    int nl = slen(needle);
    for (int i = 0; hay[i]; i++) {
        int k = 0;
        while (k < nl && hay[i + k] && hay[i + k] == needle[k]) k++;
        if (k == nl) return 1;
    }
    return 0;
}

/* 从 /proc/self/environ 找 KEY=VALUE；返回 1 命中（值写入 out） */
static int env_lookup(const char *name, char *out, int cap)
{
    static char env[ENV_MAX];
    int nl = slen(name);
    read_file("/proc/self/environ", env, ENV_MAX);
    int i = 0;
    if (cap > 0) out[0] = 0;
    while (i < ENV_MAX) {
        if (!env[i]) break;
        int start = i;
        while (i < ENV_MAX && env[i]) i++;
        int len = i - start;
        int eq = 0, k = 0;
        for (k = 0; k < len; k++) {
            if (env[start + k] == '=') { eq = k; break; }
        }
        if (eq > 0 && eq == nl) {
            int hit = 1;
            for (k = 0; k < nl; k++) {
                if (env[start + k] != name[k]) { hit = 0; break; }
            }
            if (hit) {
                int vlen = len - eq - 1;
                if (vlen > cap - 1) vlen = cap - 1;
                for (k = 0; k < vlen; k++) out[k] = env[start + eq + 1 + k];
                out[vlen] = 0;
                return 1;
            }
        }
        i++; /* skip NUL */
    }
    return 0;
}

static int match_targets(void)
{
    if (!g_targets[0]) return 1;
    /* targets 逗号分隔 */
    static char t[ENV_TARGET_LEN];
    scpy(t, g_targets, ENV_TARGET_LEN);
    int i = 0;
    while (t[i]) {
        int start = i;
        while (t[i] && t[i] != ',') i++;
        t[i] = 0;
        const char *tok = t + start;
        if (tok[0] && (contains(g_comm, tok) || contains(g_cmdline, tok))) return 1;
        if (!t[i]) break;
        i++;
    }
    return 0;
}

static void set_defaults(void)
{
    scpy(g_targets, "render_service", ENV_TARGET_LEN);
    scpy(g_logpath, "", PATHMAX);
    g_rate = 200;
    g_rates[0] = 200; /* open  */
    g_rates[1] = 200; /* ioctl （最关键，保持较高上限） */
    g_rates[2] = 150; /* mmap  */
    g_rates[3] = 60;  /* stat  */
    g_rates[4] = 60;  /* access */
    g_rates[5] = 60;  /* misc  */
    g_rates[6] = 100; /* mprotect */
    g_rates[7] = 60;  /* dup   */
    g_log_fstat = 0;
    g_max_lines = 300000;
    g_fsync_ms = 300;
}

__attribute__((constructor(101))) static void probe_ctor(void)
{
    if (__atomic_load_n(&g_inited, __ATOMIC_RELAXED)) return;
    __atomic_store_n(&g_inited, 1, __ATOMIC_RELAXED);
    set_defaults();
    g_pid = sys1(SYS_getpid, 0);
    /* comm: 优先 prctl(PR_GET_NAME=16)，失败再读 /proc/self/comm */
    {
        char cbuf[32];
        i64 r = sys4(SYS_prctl, 16, (i64)cbuf, 24, 0);
        if (r < 0) {
            read_file("/proc/self/comm", cbuf, 32);
        } else {
            cbuf[24] = 0;
        }
        scpy(g_comm, cbuf, 32);
    }
    read_file("/proc/self/cmdline", g_cmdline, 192);
    {
        char v[ENV_TARGET_LEN];
        if (env_lookup("RTRACE_TARGET", v, ENV_TARGET_LEN) && v[0]) scpy(g_targets, v, ENV_TARGET_LEN);
        if (env_lookup("RTRACE_LOG", v, ENV_TARGET_LEN) && v[0]) scpy(g_logpath, v, PATHMAX);
        if (env_lookup("RTRACE_RATE", v, 24) && v[0]) {
            int n = 0;
            for (int i = 0; v[i] && n < 1000000; i++) {
                if (v[i] < '0' || v[i] > '9') break;
                n = n * 10 + (v[i] - '0');
            }
            if (n > 0) {
                g_rate = (u32)n;
                for (int i = 0; i < 8; i++) g_rates[i] = (u32)n;
            }
        }
        if (env_lookup("RTRACE_LOG_FSTAT", v, 8) && v[0] == '1') g_log_fstat = 1;
        if (env_lookup("RTRACE_MAX_LINES", v, 24) && v[0]) {
            int n = 0;
            for (int i = 0; v[i] && n < 100000000; i++) {
                if (v[i] < '0' || v[i] > '9') break;
                n = n * 10 + (v[i] - '0');
            }
            if (n > 0) g_max_lines = n;
        }
        if (env_lookup("RTRACE_FSYNC_MS", v, 24) && v[0]) {
            int n = 0, any = 0;
            for (int i = 0; v[i]; i++) {
                if (v[i] < '0' || v[i] > '9') break;
                n = n * 10 + (v[i] - '0');
                any = 1;
            }
            if (any) g_fsync_ms = n;
        }
        if (env_lookup("RTRACE_ENABLE", v, 8) && v[0] == '0') {
            __atomic_store_n(&g_enabled, 0, __ATOMIC_RELEASE);
            __atomic_store_n(&g_ready, 0, __ATOMIC_RELEASE);
            return;
        }
    }
    if (!match_targets()) {
        char dbg[8];
        if (env_lookup("RTRACE_DEBUG", dbg, 8) && dbg[0] == '1') {
            char buf[LINEMAX];
            outbuf o;
            line_begin(buf, &o, "L", (i64)sys1(SYS_gettid, 0));
            out_s(&o, " comm=");
            out_s(&o, g_comm);
            out_s(&o, " cmd=");
            out_s(&o, g_cmdline);
            out_s(&o, " enabled=0");
            flush_line(buf, &o);
        }
        return;
    }
    __atomic_store_n(&g_enabled, 1, __ATOMIC_RELEASE);
    {
        char buf[LINEMAX];
        outbuf o;
        line_begin(buf, &o, "L", (i64)sys1(SYS_gettid, 0));
        out_s(&o, " comm=");
        out_s(&o, g_comm);
        out_s(&o, " cmd=");
        out_s(&o, g_cmdline);
        out_s(&o, " enabled=1");
        out_s(&o, " rate=");
        out_i(&o, (i64)g_rate);
        out_s(&o, " fsync_ms=");
        out_i(&o, (i64)g_fsync_ms);
        out_s(&o, " fp=");
        out_s(&o, "@0x");
        out_h(&o, (u64)(usize)&probe_ctor);
        flush_line(buf, &o);
    }
    __atomic_store_n(&g_ready, 1, __ATOMIC_RELEASE);
}

/* 每次 hook 的入口判断 */
static inline int active(void)
{
    if (!__atomic_load_n(&g_ready, __ATOMIC_RELAXED)) return 0;
    int n = __atomic_add_fetch(&g_lines, 1, __ATOMIC_RELAXED);
    if (n > g_max_lines) {
        __atomic_store_n(&g_ready, 0, __ATOMIC_RELAXED);
        return 0;
    }
    return 1;
}

/* ============================ hooks ============================ */

EXPORT i64 openat(i32 dirfd, const char *path, i32 flags, ...)
{
    i64 mode = 0;
    {
        __builtin_va_list ap;
        __builtin_va_start(ap, flags);
        mode = (i64)__builtin_va_arg(ap, i32);
        __builtin_va_end(ap);
    }
    i64 r = sys4(SYS_openat, (i64)dirfd, (i64)path, (i64)flags, mode);
    if (active()) log_open("openat", path, flags, mode, r, sys1(SYS_gettid, 0));
    if (r >= 0) fd_set(r, path);
    return r;
}

EXPORT i64 openat64(i32 dirfd, const char *path, i32 flags, ...)
{
    i64 mode = 0;
    {
        __builtin_va_list ap;
        __builtin_va_start(ap, flags);
        mode = (i64)__builtin_va_arg(ap, i32);
        __builtin_va_end(ap);
    }
    i64 r = sys4(SYS_openat, (i64)dirfd, (i64)path, (i64)flags, mode);
    if (active()) log_open("openat64", path, flags, mode, r, sys1(SYS_gettid, 0));
    if (r >= 0) fd_set(r, path);
    return r;
}

EXPORT i64 open(const char *path, i32 flags, ...)
{
    i64 mode = 0;
    {
        __builtin_va_list ap;
        __builtin_va_start(ap, flags);
        mode = (i64)__builtin_va_arg(ap, i32);
        __builtin_va_end(ap);
    }
    i64 r = sys4(SYS_openat, AT_FDCWD, (i64)path, (i64)flags, mode);
    if (active()) log_open("open", path, flags, mode, r, sys1(SYS_gettid, 0));
    if (r >= 0) fd_set(r, path);
    return r;
}

EXPORT i64 open64(const char *path, i32 flags, ...)
{
    i64 mode = 0;
    {
        __builtin_va_list ap;
        __builtin_va_start(ap, flags);
        mode = (i64)__builtin_va_arg(ap, i32);
        __builtin_va_end(ap);
    }
    i64 r = sys4(SYS_openat, AT_FDCWD, (i64)path, (i64)flags, (i64)mode);
    if (active()) log_open("open64", path, flags, mode, r, sys1(SYS_gettid, 0));
    if (r >= 0) fd_set(r, path);
    return r;
}

/* 部分 libc 的 fortify 变体 */
EXPORT i64 __open_2(const char *path, i32 flags)
{
    i64 r = sys4(SYS_openat, AT_FDCWD, (i64)path, (i64)flags, 0);
    if (active()) log_open("__open_2", path, flags, 0, r, sys1(SYS_gettid, 0));
    if (r >= 0) fd_set(r, path);
    return r;
}
EXPORT i64 __openat_2(i32 dirfd, const char *path, i32 flags)
{
    i64 r = sys4(SYS_openat, (i64)dirfd, (i64)path, (i64)flags, 0);
    if (active()) log_open("__openat_2", path, flags, 0, r, sys1(SYS_gettid, 0));
    if (r >= 0) fd_set(r, path);
    return r;
}

EXPORT i64 ioctl(i32 fd, u64 req, ...)
{
    i64 arg = 0;
    {
        __builtin_va_list ap;
        __builtin_va_start(ap, req);
        arg = (i64)__builtin_va_arg(ap, u64);
        __builtin_va_end(ap);
    }
    i64 r = sys3(SYS_ioctl, (i64)fd, (i64)req, arg);
    if (active()) log_ioctl((i64)fd, (u64)req, arg, r, sys1(SYS_gettid, 0));
    return r;
}

EXPORT i64 access(const char *path, i32 mode)
{
    i64 r = sys3(SYS_faccessat, AT_FDCWD, (i64)path, (i64)mode);
    if (active()) log_access("access", AT_FDCWD, path, mode, 0, r, sys1(SYS_gettid, 0));
    return r;
}

EXPORT i64 faccessat(i32 dirfd, const char *path, i32 mode, i32 flags)
{
    i64 r;
    if (flags == 0) {
        r = sys3(SYS_faccessat, (i64)dirfd, (i64)path, (i64)mode);
    } else {
        r = sys4(SYS_faccessat2, (i64)dirfd, (i64)path, (i64)mode, (i64)flags);
        if (r == -38 /* ENOSYS */) r = sys3(SYS_faccessat, (i64)dirfd, (i64)path, (i64)mode);
    }
    if (active()) log_access("faccessat", dirfd, path, mode, flags, r, sys1(SYS_gettid, 0));
    return r;
}

EXPORT i64 faccessat2(i32 dirfd, const char *path, i32 mode, i32 flags)
{
    return faccessat(dirfd, path, mode, flags);
}

/* stat 家族：aarch64 没有 SYS_stat/lstat，统一走 newfstatat */
static i64 do_newfstatat(i32 dirfd, const char *path, void *buf, i32 flags)
{
    return sys4(SYS_newfstatat, (i64)dirfd, (i64)path, (i64)buf, (i64)flags);
}

EXPORT i64 stat(const char *path, void *buf)
{
    i64 r = do_newfstatat(AT_FDCWD, path, buf, 0);
    if (active()) log_stat("stat", AT_FDCWD, path, 0, r, sys1(SYS_gettid, 0));
    return r;
}
EXPORT i64 lstat(const char *path, void *buf)
{
    i64 r = do_newfstatat(AT_FDCWD, path, buf, 0x100 /* AT_SYMLINK_NOFOLLOW */);
    if (active()) log_stat("lstat", AT_FDCWD, path, 0x100, r, sys1(SYS_gettid, 0));
    return r;
}
EXPORT i64 fstat(i32 fd, void *buf)
{
    i64 r = do_newfstatat(fd, "", buf, AT_EMPTY_PATH);
    if (g_log_fstat && active()) log_stat("fstat", fd, 0, AT_EMPTY_PATH, r, sys1(SYS_gettid, 0));
    return r;
}
EXPORT i64 fstatat(i32 dirfd, const char *path, void *buf, i32 flags)
{
    i64 r = do_newfstatat(dirfd, path, buf, flags);
    if (active()) log_stat("fstatat", dirfd, path, flags, r, sys1(SYS_gettid, 0));
    return r;
}
EXPORT i64 newfstatat(i32 dirfd, const char *path, void *buf, i32 flags)
{
    return fstatat(dirfd, path, buf, flags);
}
EXPORT i64 stat64(const char *path, void *buf) { return stat(path, buf); }
EXPORT i64 lstat64(const char *path, void *buf) { return lstat(path, buf); }
EXPORT i64 fstat64(i32 fd, void *buf) { return fstat(fd, buf); }
EXPORT i64 fstatat64(i32 dirfd, const char *path, void *buf, i32 flags) { return fstatat(dirfd, path, buf, flags); }

EXPORT i64 statx(i32 dirfd, const char *path, i32 flags, u32 mask, void *buf)
{
    /* 5 参数：statx(int dfd, const char *filename, int flags, unsigned mask, struct statx *buf) */
    i64 r = sys6(SYS_statx, (i64)dirfd, (i64)path, (i64)flags, (i64)mask, (i64)buf, 0);
    if (active()) log_stat("statx", dirfd, path, flags, r, sys1(SYS_gettid, 0));
    return r;
}

EXPORT void *mmap(void *addr, usize len, i32 prot, i32 flags, i32 fd, i64 off)
{
    i64 r = sys6(SYS_mmap, (i64)addr, (i64)len, (i64)prot, (i64)flags, (i64)fd, off);
    if (active()) log_mmap((i64)len, (i64)prot, (i64)flags, (i64)fd, off, r, sys1(SYS_gettid, 0));
    return (void *)r;
}

EXPORT i64 mprotect(void *addr, usize len, i32 prot)
{
    i64 r = sys3(SYS_mprotect, (i64)addr, (i64)len, (i64)prot);
    if (active()) log_mprotect((i64)addr, (i64)len, (i64)prot, r, sys1(SYS_gettid, 0));
    return r;
}

EXPORT i64 close(i32 fd)
{
    i64 r = sys1(SYS_close, (i64)fd);
    fd_clear(fd);
    return r;
}

EXPORT i64 dup(i32 fd)
{
    i64 r = sys1(SYS_dup, (i64)fd);
    if (r >= 0) {
        fd_copy(fd, r);
        if (active()) log_misc("dup", fd, r, r, sys1(SYS_gettid, 0));
    }
    return r;
}

EXPORT i64 dup3(i32 oldfd, i32 newfd, i32 flags)
{
    i64 r = sys3(SYS_dup3, (i64)oldfd, (i64)newfd, (i64)flags);
    if (r >= 0) {
        fd_copy(oldfd, r);
        if (active()) log_misc("dup3", oldfd, r, r, sys1(SYS_gettid, 0));
    }
    return r;
}

/*
 * libc 的 syscall(long n, ...) 直调包装：OHOS 部分库会用 syscall(SYS_ioctl, ...)
 * 绕过 libc 的 ioctl 符号，这里一并拦截（只对 ioctl/openat/mmap/mprotect 记录）。
 */
EXPORT i64 syscall(i64 n, ...)
{
    i64 a0, a1, a2, a3, a4, a5;
    {
        __builtin_va_list ap;
        __builtin_va_start(ap, n);
        a0 = (i64)__builtin_va_arg(ap, u64);
        a1 = (i64)__builtin_va_arg(ap, u64);
        a2 = (i64)__builtin_va_arg(ap, u64);
        a3 = (i64)__builtin_va_arg(ap, u64);
        a4 = (i64)__builtin_va_arg(ap, u64);
        a5 = (i64)__builtin_va_arg(ap, u64);
        __builtin_va_end(ap);
    }
    if (n == SYS_ioctl) {
        i64 r = sys3(SYS_ioctl, a0, a1, a2);
        if (active()) log_ioctl(a0, (u64)a1, a2, r, sys1(SYS_gettid, 0));
        return r;
    }
    if (n == SYS_openat) {
        i64 r = sys4(SYS_openat, a0, a1, a2, a3);
        if (active()) log_open("syscall-openat", (const char *)a1, a2, a3, r, sys1(SYS_gettid, 0));
        if (r >= 0) fd_set(r, (const char *)a1);
        return r;
    }
    if (n == SYS_mmap) {
        i64 r = sys6(SYS_mmap, a0, a1, a2, a3, a4, a5);
        if (active()) log_mmap(a1, a2, a3, a4, a5, r, sys1(SYS_gettid, 0));
        return r;
    }
    if (n == SYS_mprotect) {
        i64 r = sys3(SYS_mprotect, a0, a1, a2);
        if (active()) log_mprotect(a0, a1, a2, r, sys1(SYS_gettid, 0));
        return r;
    }
    return sys6(n, a0, a1, a2, a3, a4, a5);
}

