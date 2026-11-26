/*
 * ftrace_probe_section.h  --  task-24 / R1 kernel-side forensic tracer
 * ---------------------------------------------------------------------
 * Self-contained, freestanding aarch64 C section (NO libc, raw syscalls).
 * Paste/include this file into h7_preinit_v8x.c after the existing
 * sys1/sys3/sys4/sys6 + mlog helpers (it does not depend on them and uses
 * its own ft_* names to avoid collisions).
 *
 * WHAT IT DOES
 *   1. mounts tracefs (debugfs /sys/kernel/debug + "tracing", or
 *      tracefs /sys/kernel/tracing) and configures it;
 *   2. registers **uprobe events** on H7 musl libc syscall wrappers
 *      (ioctl/open/openat/mmap/write/syscall) and on libEGL/libmaleoon
 *      entry points -- this is the only kernel-level syscall tracing
 *      available on DBY 4.19 (CONFIG_FTRACE_SYSCALLS=n, CONFIG_KPROBES=n);
 *   3. optionally registers a few tracepoint events (sched exec/exit,
 *      signal_generate, raw_syscalls if present) for kill-vs-panic evidence;
 *   4. starts dumper children: trace_pipe -> /cache/h7-bringup/ftrace-last.txt
 *      (rotated, fsync'd) and /dev/kmsg -> /cache/h7-bringup/kmsg-tail.txt;
 *   5. attaches the event filter to a given PID (the directly fork()ed
 *      render_service launcher child) and turns tracing on.
 *
 * INTEGRATION (see patch/INTEGRATION-v88.md for exact places):
 *   a) after cache mount + /mnt/cache/h7-bringup mkdir:
 *          ftrace_probe_init();
 *   b) after "i64 pid = sys6(SYS_clone, SIGCHLD, ...)" of the render launcher
 *      and its mlog("render probe pid", pid):
 *          ftrace_probe_attach(pid);
 *   c) (optional) inside the render child just before execve:
 *          ftrace_probe_mark("RENDER-EXEC");
 *
 * LIMITS / NOTES
 *   - uprobe fetchargs only read *registers/pointers*; openat path strings are
 *     left as user pointers (4.19 trace_probe has no 'ustring' fetch type),
 *     so the analysis script decodes syscall/ioctl numbers, not path strings.
 *   - no kprobes (CONFIG_KPROBES absent), no syscall tracepoints
 *     (CONFIG_FTRACE_SYSCALLS=n), no function tracer (CONFIG_FUNCTION_TRACER=n),
 *     no pstore/ramoops -> evidence retention is the fsync'd rotation file.
 *   - everything is best-effort: every step's return value is logged to
 *     /mnt/cache/h7-bringup/ftrace-probe-status.txt for post-mortem.
 */

#ifndef FT_TRACE_PROBE_SECTION_H
#define FT_TRACE_PROBE_SECTION_H

/* ------------------------------------------------------------------ */
/* raw syscalls (own copies; names prefixed to avoid preinit collisions) */
/* ------------------------------------------------------------------ */
typedef long ft_i64;
typedef unsigned long ft_u64;

#define FT_AT_FDCWD    (-100)
#define FT_O_RDONLY    0
#define FT_O_WRONLY    1
#define FT_O_RDWR      2
#define FT_O_CREAT     0100
#define FT_O_TRUNC     01000
#define FT_O_APPEND    02000
#define FT_O_NONBLOCK  04000
#define FT_O_DIRECTORY 040000

#define FT_SYS_read      63
#define FT_SYS_write     64
#define FT_SYS_openat    56
#define FT_SYS_close     57
#define FT_SYS_fsync     82
#define FT_SYS_mkdirat   34
#define FT_SYS_mount     40
#define FT_SYS_nanosleep 101
#define FT_SYS_clone     220
#define FT_SYS_exit      93
#define FT_SYS_renameat  38
#define FT_SYS_getpid    172

#define FT_SIGCHLD       17
#define FT_EAGAIN        11

static inline ft_i64 ft_sys6(long n, ft_i64 a, ft_i64 b, ft_i64 c,
                             ft_i64 d, ft_i64 e, ft_i64 f)
{
    register ft_i64 x8 asm("x8") = n;
    register ft_i64 x0 asm("x0") = a;
    register ft_i64 x1 asm("x1") = b;
    register ft_i64 x2 asm("x2") = c;
    register ft_i64 x3 asm("x3") = d;
    register ft_i64 x4 asm("x4") = e;
    register ft_i64 x5 asm("x5") = f;
    asm volatile("svc #0" : "+r"(x0)
                 : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5)
                 : "memory");
    return x0;
}
static inline ft_i64 ft_s1(long n, ft_i64 a) { return ft_sys6(n, a, 0, 0, 0, 0, 0); }
static inline ft_i64 ft_s3(long n, ft_i64 a, ft_i64 b, ft_i64 c)
{ return ft_sys6(n, a, b, c, 0, 0, 0); }
static inline ft_i64 ft_s4(long n, ft_i64 a, ft_i64 b, ft_i64 c, ft_i64 d)
{ return ft_sys6(n, a, b, c, d, 0, 0); }

/* ------------------------------------------------------------------ */
/* tiny string/buffer helpers                                          */
/* ------------------------------------------------------------------ */
static ft_i64 ft_strlen(const char *s) { ft_i64 n = 0; while (s[n]) n++; return n; }

static void ft_strcpy_n(char *d, const char *s, ft_i64 cap)
{
    ft_i64 i = 0;
    if (cap <= 0) return;
    while (s[i] && i < cap - 1) { d[i] = s[i]; i++; }
    d[i] = 0;
}
static void ft_strcat_n(char *d, const char *s, ft_i64 cap)
{
    ft_i64 dl = ft_strlen(d), i = 0;
    while (s[i] && dl + i < cap - 1) { d[dl + i] = s[i]; i++; }
    d[dl + i] = 0;
}
static void ft_hex(char *d, ft_u64 v, int min_digits)
{
    const char *hx = "0123456789abcdef";
    char t[24]; int n = 0, i;
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = hx[v & 0xf]; v >>= 4; }
    for (i = 0; i < min_digits - n; i++) *d++ = '0';
    while (n > 0) *d++ = t[--n];
    *d = 0;
}
static void ft_i2s(char *d, ft_i64 v)
{
    char t[24]; int n = 0; int neg = v < 0;
    ft_u64 u = neg ? (ft_u64)(-v) : (ft_u64)v;
    if (u == 0) t[n++] = '0';
    while (u > 0) { t[n++] = '0' + (u % 10); u /= 10; }
    if (neg) *d++ = '-';
    while (n > 0) *d++ = t[--n];
    *d = 0;
}

/* ------------------------------------------------------------------ */
/* file helpers                                                        */
/* ------------------------------------------------------------------ */
static int ft_open_rd(const char *p)
{
    return (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)p, FT_O_RDONLY, 0);
}
static int ft_open_wr(const char *p)
{
    return (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)p,
                      FT_O_WRONLY | FT_O_CREAT | FT_O_TRUNC, 0644);
}
static int ft_open_ap(const char *p)
{
    return (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)p,
                      FT_O_WRONLY | FT_O_CREAT | FT_O_APPEND, 0644);
}
static int ft_open_dir(const char *p)
{
    return (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)p,
                      FT_O_RDONLY | FT_O_DIRECTORY, 0);
}
static void ft_close(int fd) { if (fd >= 0) ft_s1(FT_SYS_close, fd); }
static ft_i64 ft_wr(int fd, const void *buf, ft_i64 len)
{
    ft_i64 off = 0;
    while (off < len) {
        ft_i64 n = ft_s3(FT_SYS_write, fd, (ft_i64)((const char *)buf + off), len - off);
        if (n <= 0) break;
        off += n;
    }
    return off;
}
static int ft_exists(const char *p)
{
    int fd = ft_open_dir(p);
    if (fd < 0) fd = ft_open_rd(p);
    if (fd < 0) return 0;
    ft_close(fd);
    return 1;
}
static int ft_write_file(const char *path, const char *val)
{
    int fd = ft_open_wr(path);
    if (fd < 0) return -1;
    ft_i64 r = ft_wr(fd, val, ft_strlen(val));
    ft_close(fd);
    return (int)r;
}

/* ------------------------------------------------------------------ */
/* tracefs mount/detect                                                */
/* ------------------------------------------------------------------ */
#define FT_BASE_DEBUG  "/sys/kernel/debug/tracing"
#define FT_BASE_TRACE  "/sys/kernel/tracing"
static char ft_base[64];
static int  ft_ready;          /* tracefs mounted + probes registered */
static int  ft_mark_fd = -1;   /* trace_marker fd (kept open across chroot) */
static int  ft_status_fd = -1; /* /mnt/cache/h7-bringup/ftrace-probe-status.txt */

static void ft_dir(const char *p) { ft_s3(FT_SYS_mkdirat, FT_AT_FDCWD, (ft_i64)p, 0755); }

static int ft_mount_tracefs(void)
{
    /* 1) already mounted? */
    if (ft_exists(FT_BASE_DEBUG "/events")) { ft_strcpy_n(ft_base, FT_BASE_DEBUG, sizeof(ft_base)); return 0; }
    if (ft_exists(FT_BASE_TRACE "/events")) { ft_strcpy_n(ft_base, FT_BASE_TRACE, sizeof(ft_base)); return 0; }
    /* 2) mount debugfs, tracing lives below it */
    ft_dir("/sys/kernel");
    ft_dir("/sys/kernel/debug");
    ft_sys6(FT_SYS_mount, (ft_i64)"debugfs", (ft_i64)"/sys/kernel/debug", (ft_i64)"debugfs", 0, 0, 0);
    if (ft_exists(FT_BASE_DEBUG "/events")) { ft_strcpy_n(ft_base, FT_BASE_DEBUG, sizeof(ft_base)); return 0; }
    /* 3) dedicated tracefs mount */
    ft_dir("/sys/kernel/tracing");
    ft_sys6(FT_SYS_mount, (ft_i64)"tracefs", (ft_i64)"/sys/kernel/tracing", (ft_i64)"tracefs", 0, 0, 0);
    if (ft_exists(FT_BASE_TRACE "/events")) { ft_strcpy_n(ft_base, FT_BASE_TRACE, sizeof(ft_base)); return 0; }
    ft_base[0] = 0;
    return -1;
}

/* build "<base>/<suffix>" into a caller buffer */
static void ft_path(char *dst, const char *suffix, ft_i64 cap)
{
    dst[0] = 0;
    ft_strcat_n(dst, ft_base, cap);
    ft_strcat_n(dst, "/", cap);
    ft_strcat_n(dst, suffix, cap);
}

/* ------------------------------------------------------------------ */
/* status log (always written; tells us whether setup worked)          */
/* ------------------------------------------------------------------ */
static void ft_status_open(void)
{
    if (ft_status_fd < 0)
        ft_status_fd = ft_open_ap("/mnt/cache/h7-bringup/ftrace-probe-status.txt");
}
static void ft_status(const char *tag, ft_i64 val)
{
    char b[256]; int i = 0;
    ft_status_open();
    if (ft_status_fd < 0) return;
    while (*tag && i < 120) b[i++] = *tag++;
    b[i++] = '=';
    b[i++] = ' ';
    { char n[24]; ft_i2s(n, val); int j = 0; while (n[j] && i < 240) b[i++] = n[j++]; }
    b[i++] = '\n';
    ft_wr(ft_status_fd, b, i);
    ft_s1(FT_SYS_fsync, ft_status_fd);
}

/* ------------------------------------------------------------------ */
/* trace_pipe marker                                                   */
/* ------------------------------------------------------------------ */
static void ft_mark(const char *text)
{
    if (ft_mark_fd < 0) {
        char p[128];
        ft_path(p, "trace_marker", sizeof(p));
        ft_mark_fd = ft_open_ap(p);
    }
    if (ft_mark_fd >= 0) {
        ft_wr(ft_mark_fd, "FT: ", 4);
        ft_wr(ft_mark_fd, text, ft_strlen(text));
        ft_wr(ft_mark_fd, "\n", 1);
    }
}

/* ------------------------------------------------------------------ */
/* uprobe event registration                                           */
/* ------------------------------------------------------------------ */
struct ft_up {
    const char *name;
    const char *path;
    unsigned long off;
    const char *fields;
};
/* offsets were computed offline from the donor ELFs (see evidence/01) */
static const struct ft_up ft_ups[] = {
    /* H7 musl libc (real file: /system/lib/ld-musl-aarch64.so.1) */
    { "ft_ioctl",   "/usr/system/lib/ld-musl-aarch64.so.1", 0x19a710UL,
      "fd=%x0 req=%x1 arg=%x2" },
    { "ft_openat",  "/usr/system/lib/ld-musl-aarch64.so.1", 0x16d320UL,
      "dirfd=%x0 path=%x1 flags=%x2 mode=%x3" },
    { "ft_open",    "/usr/system/lib/ld-musl-aarch64.so.1", 0x16d1b0UL,
      "path=%x0 flags=%x1 mode=%x2" },
    { "ft_mmap",    "/usr/system/lib/ld-musl-aarch64.so.1", 0x1fdbf8UL,
      "addr=%x0 len=%x1 prot=%x2 flags=%x3 fd=%x4 off=%x5" },
    { "ft_write",   "/usr/system/lib/ld-musl-aarch64.so.1", 0x1f1040UL,
      "fd=%x0 buf=%x1 count=%x2" },
    { "ft_syscall", "/usr/system/lib/ld-musl-aarch64.so.1", 0x0b7d1cUL,
      "nr=%x0 a0=%x1 a1=%x2 a2=%x3 a3=%x4 a4=%x5" },
    /* H7 EGL front-end (wrapper): vendor-vs-mesa decision points */
    { "ft_egl_init",    "/usr/system/lib64/libEGL.so", 0x2706cUL,
      "dpy=%x0 major=%x1 minor=%x2" },
    { "ft_egl_create",  "/usr/system/lib64/libEGL.so", 0x25ebcUL,
      "dpy=%x0 cfg=%x1 share=%x2 attrs=%x3" },
    { "ft_egl_makecur", "/usr/system/lib64/libEGL.so", 0x271d0UL,
      "dpy=%x0 draw=%x1 read=%x2 ctx=%x3" },
    { "ft_egl_swap",    "/usr/system/lib64/libEGL.so", 0x2779cUL,
      "dpy=%x0 surf=%x1" },
    /* H7 Maleoon (SONAME libhvgr.so) EGL/Vulkan entry points */
    { "ft_mal_egl_init",   "/usr/vendor/lib64/passthrough/libmaleoon_v300.so", 0x3f3474UL,
      "dpy=%x0 major=%x1 minor=%x2" },
    { "ft_mal_egl_create", "/usr/vendor/lib64/passthrough/libmaleoon_v300.so", 0x3ae278UL,
      "dpy=%x0 cfg=%x1 share=%x2 attrs=%x3" },
    { "ft_mal_vk_neg",     "/usr/vendor/lib64/passthrough/libmaleoon_v300.so", 0x45a7b4UL,
      "version=%x0" },
    { 0, 0, 0, 0 }
};

static int ft_add_uprobe(const struct ft_up *u)
{
    char line[512]; char num[24]; char path[160]; int i = 0;
    ft_path(path, "uprobe_events", sizeof(path));
    line[i++] = 'p'; line[i++] = ':';
    { ft_i64 k = 0; while (u->name[k] && i < 64) line[i++] = u->name[k++]; }
    line[i++] = ' ';
    { const char *p = u->path; while (*p && i < 300) line[i++] = *p++; }
    line[i++] = ':';
    ft_hex(num, (ft_u64)u->off, 0);
    { ft_i64 k = 0; while (num[k] && i < 340) line[i++] = num[k++]; }
    line[i++] = ' ';
    { const char *p = u->fields; while (*p && i < 500) line[i++] = *p++; }
    line[i++] = '\n';
    {
        int fd = ft_open_ap(path);
        ft_i64 r;
        if (fd < 0) return -1;
        r = ft_wr(fd, line, i);
        ft_close(fd);
        return (int)r;
    }
}

/* best-effort removal of a previously registered event (fresh boot usually
 * has none; this keeps repeated runs / re-init idempotent) */
static void ft_del_uprobe(const char *name)
{
    char line[96]; char path[160]; int i = 0;
    ft_path(path, "uprobe_events", sizeof(path));
    line[i++] = '-'; line[i++] = ':';
    line[i++] = 'u'; line[i++] = 'p'; line[i++] = 'r'; line[i++] = 'o';
    line[i++] = 'b'; line[i++] = 'e'; line[i++] = 's'; line[i++] = '/';
    { const char *p = name; while (*p && i < 90) line[i++] = *p++; }
    line[i++] = '\n';
    { int fd = ft_open_ap(path); if (fd >= 0) { ft_wr(fd, line, i); ft_close(fd); } }
}

static int ft_event_enable(const char *group, const char *event, const char *val)
{
    char p[160];
    p[0] = 0;
    ft_strcat_n(p, ft_base, sizeof(p));
    ft_strcat_n(p, "/events/", sizeof(p));
    ft_strcat_n(p, group, sizeof(p));
    ft_strcat_n(p, "/", sizeof(p));
    ft_strcat_n(p, event, sizeof(p));
    ft_strcat_n(p, "/enable", sizeof(p));
    return ft_write_file(p, val);
}
static int ft_event_filter(const char *group, const char *event, const char *expr)
{
    char p[160];
    p[0] = 0;
    ft_strcat_n(p, ft_base, sizeof(p));
    ft_strcat_n(p, "/events/", sizeof(p));
    ft_strcat_n(p, group, sizeof(p));
    ft_strcat_n(p, "/", sizeof(p));
    ft_strcat_n(p, event, sizeof(p));
    ft_strcat_n(p, "/filter", sizeof(p));
    return ft_write_file(p, expr);
}

/* tracepoint events (optional; enabled only if the event file exists) */
static const struct { const char *grp; const char *ev; int filter_pid; } ft_tps[] = {
    { "sched",  "sched_process_exec", 1 },
    { "sched",  "sched_process_exit", 1 },
    { "signal", "signal_generate",    1 },
    { "raw_syscalls", "sys_enter",    1 },   /* usually absent when FTRACE_SYSCALLS=n */
    { 0, 0, 0 }
};

/* ------------------------------------------------------------------ */
/* dumper children                                                     */
/* ------------------------------------------------------------------ */
#define FT_LOG_DIR       "/mnt/cache/h7-bringup"
#define FT_LOG_TRACE     FT_LOG_DIR "/ftrace-last.txt"
#define FT_LOG_TRACE_OLD FT_LOG_DIR "/ftrace-last.txt.1"
#define FT_LOG_KMSG      FT_LOG_DIR "/kmsg-tail.txt"
#define FT_LOG_KMSG_OLD  FT_LOG_DIR "/kmsg-tail.txt.1"
#define FT_CHUNK         65536
#define FT_ROLL_BYTES    2500000L
#define FT_ROLL_LINES    25000

static char ft_iobuf[FT_CHUNK];

static void ft_sleep_ms(ft_i64 ms)
{
    /* nanosleep({ms/1000, (ms%1000)*1e6}, NULL) */
    struct ft_ts { ft_i64 sec; ft_i64 nsec; } ts;
    ts.sec = ms / 1000;
    ts.nsec = (ms % 1000) * 1000000;
    ft_s3(FT_SYS_nanosleep, (ft_i64)&ts, 0, 0);
}

static void ft_rotate(const char *cur, const char *old)
{
    int fd;
    /* renameat(AT_FDCWD, cur, AT_FDCWD, old) */
    {
        register ft_i64 x8 asm("x8") = FT_SYS_renameat;
        register ft_i64 x0 asm("x0") = FT_AT_FDCWD;
        register ft_i64 x1 asm("x1") = (ft_i64)cur;
        register ft_i64 x2 asm("x2") = FT_AT_FDCWD;
        register ft_i64 x3 asm("x3") = (ft_i64)old;
        asm volatile("svc #0" : "+r"(x0)
                     : "r"(x8), "r"(x1), "r"(x2), "r"(x3) : "memory");
    }
    fd = ft_open_dir(FT_LOG_DIR);
    if (fd >= 0) { ft_s1(FT_SYS_fsync, fd); ft_close(fd); }
}

/* reads a tracefs streaming file and appends to a rotating, fsync'd log */
static void ft_stream_loop(const char *src, const char *log, const char *log_old,
                           int nonblock, int max_seconds_hint)
{
    int sfd, lfd;
    ft_i64 total = 0; int lines = 0;
    ft_i64 loops = 0;
    (void)max_seconds_hint;
    sfd = (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)src,
                     FT_O_RDONLY | (nonblock ? FT_O_NONBLOCK : 0), 0);
    if (sfd < 0) { ft_status("dumper_open_fail", sfd); return; }
    lfd = ft_open_ap(log);
    if (lfd < 0) { ft_close(sfd); ft_status("dumper_log_fail", lfd); return; }
    ft_s1(FT_SYS_fsync, lfd);
    for (;;) {
        ft_i64 n = ft_s3(FT_SYS_read, sfd, (ft_i64)ft_iobuf, FT_CHUNK);
        if (n > 0) {
            ft_i64 k;
            ft_wr(lfd, ft_iobuf, n);
            total += n;
            for (k = 0; k < n; k++) if (ft_iobuf[k] == '\n') lines++;
            if (total > FT_ROLL_BYTES || lines > FT_ROLL_LINES) {
                ft_s1(FT_SYS_fsync, lfd);
                ft_close(lfd);
                ft_rotate(log, log_old);
                lfd = ft_open_ap(log);
                if (lfd < 0) { ft_close(sfd); return; }
                total = 0; lines = 0;
            }
            /* fsync at least every ~200 KB / every batch to survive a reset */
            ft_s1(FT_SYS_fsync, lfd);
        } else if (n == -FT_EAGAIN) {
            ft_s1(FT_SYS_fsync, lfd);
            ft_sleep_ms(120);
            if (++loops > 3000) break;   /* ~6 min safety stop */
        } else if (n == 0) {
            ft_s1(FT_SYS_fsync, lfd);
            ft_sleep_ms(120);
            if (++loops > 3000) break;
        } else {
            /* EINTR / EIO: retry a few times then give up */
            ft_s1(FT_SYS_fsync, lfd);
            ft_sleep_ms(60);
            if (++loops > 3000) break;
        }
    }
    ft_s1(FT_SYS_fsync, lfd);
    ft_close(lfd);
    ft_close(sfd);
}

static void ft_trace_dumper_child(void)
{
    char src[160];
    ft_path(src, "trace_pipe", sizeof(src));
    ft_stream_loop(src, FT_LOG_TRACE, FT_LOG_TRACE_OLD, 1, 0);
    ft_s1(FT_SYS_exit, 0);
}
static void ft_kmsg_dumper_child(void)
{
    ft_stream_loop("/dev/kmsg", FT_LOG_KMSG, FT_LOG_KMSG_OLD, 1, 0);
    ft_s1(FT_SYS_exit, 0);
}

static ft_i64 ft_clone_child(void)
{
    return ft_sys6(FT_SYS_clone, FT_SIGCHLD, 0, 0, 0, 0, 0);
}

/* ------------------------------------------------------------------ */
/* public entry points                                                 */
/* ------------------------------------------------------------------ */
static void ftrace_probe_init(void)
{
    char p[160];
    ft_i64 rc;
    ft_status_open();
    ft_status("init_start", 1);

    rc = ft_mount_tracefs();
    ft_status("mount_tracefs", rc);
    if (rc != 0) return;

    /* stop tracing, set buffer/clock/options, clear buffer */
    ft_path(p, "tracing_on", sizeof(p));  ft_write_file(p, "0\n");
    ft_path(p, "buffer_size_kb", sizeof(p)); ft_write_file(p, "8192\n");
    ft_path(p, "trace_clock", sizeof(p)); ft_write_file(p, "mono\n");
    ft_path(p, "trace", sizeof(p));
    { int fd = (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)p,
                          FT_O_WRONLY | FT_O_TRUNC, 0);
      if (fd >= 0) ft_close(fd); }
    ft_status("buffer_clock_clear", 1);

    /* clear any stale uprobe events, then register ours */
    ft_path(p, "uprobe_events", sizeof(p));
    { int fd = ft_open_wr(p); if (fd >= 0) ft_close(fd); }

    rc = 0;
    {
        int i;
        for (i = 0; ft_ups[i].name; i++) {
            int r;
            ft_del_uprobe(ft_ups[i].name);
            r = ft_add_uprobe(&ft_ups[i]);
            ft_status(ft_ups[i].name, r);
            if (r <= 0) rc = -1;
        }
    }
    ft_status("uprobes_added", rc);

    /* tracepoints: enable (they stay unfiltered until attach) */
    {
        int i;
        for (i = 0; ft_tps[i].grp; i++)
            ft_event_enable(ft_tps[i].grp, ft_tps[i].ev, "0\n");
    }

    /* keep panic-adjacent kernel evidence: ftrace_dump_on_oops (console may be
       muted by loglevel=0, but harmless) */
    ft_write_file("/proc/sys/kernel/ftrace_dump_on_oops", "1\n");

    /* start the two dumper children now (they inherit our root namespace) */
    {
        ft_i64 pid = ft_clone_child();
        if (pid == 0) ft_trace_dumper_child();
        ft_status("trace_dumper_pid", pid);
        pid = ft_clone_child();
        if (pid == 0) ft_kmsg_dumper_child();
        ft_status("kmsg_dumper_pid", pid);
    }
    ft_ready = 1;
    ft_status("init_done", 1);
}

/* attach a PID: per-event common_pid filter + enable + tracing_on */
static void ftrace_probe_attach(ft_i64 pid)
{
    char expr[64]; char n[24]; char p[160];
    int i;
    ft_status("attach_pid", pid);
    if (!ft_ready) return;
    ft_i2s(n, pid);
    expr[0] = 0;
    ft_strcat_n(expr, "common_pid == ", sizeof(expr));
    ft_strcat_n(expr, n, sizeof(expr));

    /* uprobes: filter then enable */
    for (i = 0; ft_ups[i].name; i++) {
        ft_event_filter("uprobes", ft_ups[i].name, expr);
        ft_event_enable("uprobes", ft_ups[i].name, "1\n");
    }
    /* tracepoints with pid filter */
    for (i = 0; ft_tps[i].grp; i++) {
        if (!ft_tps[i].filter_pid) continue;
        /* skip if the event doesn't exist (write returns -1 silently) */
        if (ft_event_filter(ft_tps[i].grp, ft_tps[i].ev, expr) > 0)
            ft_event_enable(ft_tps[i].grp, ft_tps[i].ev, "1\n");
    }

    /* clear buffer after filters are in place, then arm */
    ft_path(p, "trace", sizeof(p));
    { int fd = (int)ft_s4(FT_SYS_openat, FT_AT_FDCWD, (ft_i64)p,
                          FT_O_WRONLY | FT_O_TRUNC, 0);
      if (fd >= 0) ft_close(fd); }
    { char b[64]; int k = 0; b[k++] = 'F'; b[k++] = 'T'; b[k++] = ':';
      b[k++] = 'A'; b[k++] = 'T'; b[k++] = 'T'; b[k++] = 'A'; b[k++] = 'C';
      b[k++] = 'H'; b[k++] = ' ';
      b[k++] = 'p'; b[k++] = 'i'; b[k++] = 'd'; b[k++] = '=';
      { char t[24]; ft_i2s(t, pid); int j = 0; while (t[j]) b[k++] = t[j++]; }
      b[k++] = '\n';
      if (ft_mark_fd < 0) { char mp[160]; ft_path(mp, "trace_marker", sizeof(mp)); ft_mark_fd = ft_open_ap(mp); }
      if (ft_mark_fd >= 0) ft_wr(ft_mark_fd, b, k); }
    ft_path(p, "tracing_on", sizeof(p));
    ft_write_file(p, "1\n");
    ft_status("tracing_on", 1);
}

/* mark from the traced child (fds are inherited across clone) */
static void ftrace_probe_mark(const char *text)
{
    ft_mark(text);
}

#endif /* FT_TRACE_PROBE_SECTION_H */
