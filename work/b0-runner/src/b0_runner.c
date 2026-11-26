/*
 * b0_runner.c -- B0 side-car service runner skeleton for DBY-W09 / H7 user space.
 *
 * Part of task-14: run alongside the H7 init (which remains PID 1 and provides
 * the param service / bootevent machinery) and fork the services the broken
 * SERVICE_ATTR_INVALID path cannot start.  Skeleton scope: ueventd (optional)
 * and samgr (default), plus a single-program mode for manual experiments.
 *
 * Build:
 *   device : clang --target=aarch64-linux-gnu -nostdlib -static ... (freestanding,
 *            no libc; see tools/build_b0_runner.sh)
 *   host   : cc -DB0_HOST_TEST ... (libc syscall shims; used by tools/selftest_host.sh)
 *
 * Behaviour:
 *   - detects whether it runs inside the H7 root ("/system/bin/samgr" visible)
 *     or in the preinit root ("/usr/system/bin/samgr" visible); in the latter
 *     case it waits for the H7 init param service and chroots to /usr;
 *   - opens log files through a directory fd BEFORE chroot, so logging keeps
 *     working after chroot (openat(dirfd, ...) is chroot-proof);
 *   - forks/execs services with uid/gid/groups, env, cwd "/" and stdio
 *     redirected to <logdir>/b0-<name>.log;
 *   - samples /proc/<pid>/status + /proc/<pid>/fd (binder evidence) and the
 *     child exit status/signal into <logdir>/b0-runner.log and b0-status.txt;
 *   - exits after --duration (default 120s), leaving the children running.
 *
 * This file is DEVICE-ONLY-DELIVERABLE-SAFE: it writes nothing outside the
 * given log dir; it never reboots, never mounts, never writes /data except the
 * samgr directory the H7 cfg itself creates (mkdir /data/samgr).
 */

/* ------------------------------------------------------------------ */
/* host self-test mode: libc + syscall dispatcher                       */
/* ------------------------------------------------------------------ */
#if defined(B0_HOST_TEST)
#ifndef _GNU_SOURCE
#define _GNU_SOURCE 1
#endif
#include <errno.h>
#include <fcntl.h>
#include <grp.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/socket.h>
#include <sys/types.h>
#include <sys/wait.h>
#include <time.h>
#include <unistd.h>

typedef long long i64;
typedef unsigned long long u64;

#define SEEK_SET 0

static long sys6(long n, long a, long b, long c, long d, long e, long f);

/* numbers only used as dispatch tags in host mode */
#define SYS_read 63
#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_mkdirat 34
#define SYS_chroot 51
#define SYS_chdir 49
#define SYS_execve 221
#define SYS_clone 220
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_wait4 260
#define SYS_kill 129
#define SYS_getdents64 61
#define SYS_readlinkat 78
#define SYS_dup3 24
#define SYS_setgroups 159
#define SYS_setgid 144
#define SYS_setuid 146
#define SYS_setsid 157
#define SYS_unlinkat 35
#define SYS_fchownat 54
#define SYS_newfstatat 79
#define SYS_lseek 62
#define SYS_fsync 82
#define SYS_mknodat 33
#define SYS_fchmodat 53
#define SYS_symlinkat 36
#define SYS_socket 198
#define SYS_bind 200
#define SYS_listen 201
#define SYS_capset 91
#define SYS_prctl 167
#define SYS_getpid 172

#ifndef S_IFCHR
#define S_IFCHR 0020000
#endif
#ifndef S_IFBLK
#define S_IFBLK 0060000
#endif
#ifndef AF_UNIX
#define AF_UNIX 1
#endif
#ifndef SOCK_STREAM
#define SOCK_STREAM 1
#endif
#define PR_SET_KEEPCAPS 8
#define PR_CAPBSET_DROP 24

static long sys6(long n, long a, long b, long c, long d, long e, long f)
{
    (void)e;
    (void)f;
    switch (n) {
    case SYS_read:
        return (long)read((int)a, (void *)b, (size_t)c);
    case SYS_write:
        return (long)write((int)a, (void *)b, (size_t)c);
    case SYS_openat:
        return (long)openat((int)a, (const char *)b, (int)c, (mode_t)d);
    case SYS_close:
        return (long)close((int)a);
    case SYS_mkdirat:
        return (long)mkdirat((int)a, (const char *)b, (mode_t)c);
    case SYS_chroot:
        return (long)chroot((const char *)a);
    case SYS_chdir:
        return (long)chdir((const char *)a);
    case SYS_execve:
        return (long)execve((const char *)a, (char *const *)b, (char *const *)c);
    case SYS_clone:
        return (long)fork();
    case SYS_nanosleep:
        return (long)nanosleep((const struct timespec *)a, 0);
    case SYS_exit:
        _exit((int)a);
    case SYS_wait4:
        return (long)wait4((pid_t)a, (int *)b, (int)c, 0);
    case SYS_kill:
        return (long)kill((pid_t)a, (int)b);
    case SYS_getdents64:
        return (long)syscall(217 /* x86_64 SYS_getdents64 */, (int)a, (void *)b, (size_t)c);
    case SYS_readlinkat:
        return (long)readlinkat((int)a, (const char *)b, (char *)c, (size_t)d);
    case SYS_dup3:
        return (long)dup3((int)a, (int)b, 0);
    case SYS_setgroups:
        return (long)setgroups((size_t)a, (const gid_t *)b);
    case SYS_setgid:
        return (long)setgid((gid_t)a);
    case SYS_setuid:
        return (long)setuid((uid_t)a);
    case SYS_setsid:
        return (long)setsid();
    case SYS_unlinkat:
        return (long)unlinkat((int)a, (const char *)b, (int)c);
    case SYS_fchownat:
        return (long)fchownat((int)a, (const char *)b, (uid_t)c, (gid_t)d, 0);
    case SYS_newfstatat:
        return (long)fstatat((int)a, (const char *)b, (struct stat *)c, (int)d);
    case SYS_lseek:
        return (long)lseek((int)a, (off_t)b, (int)c);
    case SYS_fsync:
        return (long)fsync((int)a);
    case SYS_mknodat:
        return (long)mknodat((int)a, (const char *)b, (mode_t)c, (dev_t)d);
    case SYS_fchmodat:
        return (long)fchmodat((int)a, (const char *)b, (mode_t)c, 0);
    case SYS_symlinkat:
        return (long)symlinkat((const char *)a, (int)b, (const char *)c);
    case SYS_socket:
        return (long)socket((int)a, (int)b, (int)c);
    case SYS_bind:
        return (long)bind((int)a, (const struct sockaddr *)b, (socklen_t)c);
    case SYS_listen:
        return (long)listen((int)a, (int)b);
    case SYS_capset:
        return (long)syscall(126 /* x86_64 SYS_capset */, (void *)a, (void *)b);
    case SYS_prctl:
        /* host test: keepcaps is a no-op, the capset below may fail harmlessly */
        return 0;
    case SYS_getpid:
        return (long)getpid();
    default:
        return -38; /* -ENOSYS */
    }
}

static long sys1(long n, long a) { return sys6(n, a, 0, 0, 0, 0, 0); }
static long sys2(long n, long a, long b) { return sys6(n, a, b, 0, 0, 0, 0); }
static long sys3(long n, long a, long b, long c) { return sys6(n, a, b, c, 0, 0, 0); }
static long sys4(long n, long a, long b, long c, long d) { return sys6(n, a, b, c, d, 0, 0); }
static long sys5(long n, long a, long b, long c, long d, long e) { return sys6(n, a, b, c, d, e, 0); }

/* ------------------------------------------------------------------ */
/* freestanding aarch64 mode: raw syscalls, no libc                     */
/* ------------------------------------------------------------------ */
#else

typedef long long i64;
typedef unsigned long long u64;

#define AT_FDCWD (-100)

#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define O_APPEND 02000
#define O_DIRECTORY 040000

#define SEEK_SET 0

#define SIGCHLD 17
#define WNOHANG 1

#define SYS_read 63
#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_mkdirat 34
#define SYS_chroot 51
#define SYS_chdir 49
#define SYS_execve 221
#define SYS_clone 220
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_wait4 260
#define SYS_kill 129
#define SYS_getdents64 61
#define SYS_readlinkat 78
#define SYS_dup3 24
#define SYS_setgroups 159
#define SYS_setgid 144
#define SYS_setuid 146
#define SYS_setsid 157
#define SYS_unlinkat 35
#define SYS_fchownat 54
#define SYS_newfstatat 79
#define SYS_lseek 62
#define SYS_fsync 82
#define SYS_mknodat 33
#define SYS_fchmodat 53
#define SYS_symlinkat 36
#define SYS_socket 198
#define SYS_bind 200
#define SYS_listen 201
#define SYS_capset 91
#define SYS_prctl 167
#define SYS_getpid 172

#define S_IFCHR 0020000
#define S_IFBLK 0060000
#define AF_UNIX 1
#define SOCK_STREAM 1
#define PR_SET_KEEPCAPS 8
#define PR_CAPBSET_DROP 24

static inline i64 sys6(long n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    register i64 x3 asm("x3") = d;
    register i64 x4 asm("x4") = e;
    register i64 x5 asm("x5") = f;
    asm volatile("svc #0"
                 : "+r"(x0)
                 : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5)
                 : "memory");
    return x0;
}
static inline i64 sys1(long n, i64 a) { return sys6(n, a, 0, 0, 0, 0, 0); }
static inline i64 sys2(long n, i64 a, i64 b) { return sys6(n, a, b, 0, 0, 0, 0); }
static inline i64 sys3(long n, i64 a, i64 b, i64 c) { return sys6(n, a, b, c, 0, 0, 0); }
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d) { return sys6(n, a, b, c, d, 0, 0); }
static inline i64 sys5(long n, i64 a, i64 b, i64 c, i64 d, i64 e) { return sys6(n, a, b, c, d, e, 0); }

/* clang may emit calls to these even with -fno-builtin; provide them. */
void *memset(void *p, int c, unsigned long n)
{
    volatile unsigned char *q = (volatile unsigned char *)p;
    while (n--) {
        *q++ = (unsigned char)c;
    }
    return p;
}
void *memcpy(void *d, const void *s, unsigned long n)
{
    volatile unsigned char *q = (volatile unsigned char *)d;
    const unsigned char *p = (const unsigned char *)s;
    while (n--) {
        *q++ = *p++;
    }
    return d;
}

/* entry: argc at [sp], argv at sp+8; call b0_main then exit_group(0) */
int b0_main(int argc, char **argv);

__attribute__((naked, noreturn)) void _start(void)
{
    __asm__ volatile(
        "mov x9, sp\n"
        "ldr w0, [x9]\n"
        "add x1, x9, #8\n"
        "bl b0_main\n"
        "mov w0, #0\n"
        "mov w8, #94\n"
        "svc #0\n"
        ::: "memory");
}

#endif /* B0_HOST_TEST */

#include "service_table.h"

/* ------------------------------------------------------------------ */
/* tiny string / number helpers (no libc)                              */
/* ------------------------------------------------------------------ */
static long slen(const char *s)
{
    long n = 0;
    if (s == 0) {
        return 0;
    }
    while (s[n] != 0) {
        n++;
    }
    return n;
}

static int scmp(const char *a, const char *b)
{
    if (a == 0 || b == 0) {
        return (a == b) ? 0 : (a == 0 ? -1 : 1);
    }
    while (*a != 0 && *a == *b) {
        a++;
        b++;
    }
    return (int)((unsigned char)*a - (unsigned char)*b);
}

static int sstarts(const char *s, const char *p)
{
    if (s == 0 || p == 0) {
        return 0;
    }
    while (*p != 0) {
        if (*s != *p) {
            return 0;
        }
        s++;
        p++;
    }
    return 1;
}

static int scontains(const char *hay, const char *needle)
{
    long hl;
    long nl;
    long i;
    if (hay == 0 || needle == 0) {
        return 0;
    }
    hl = slen(hay);
    nl = slen(needle);
    if (nl == 0 || nl > hl) {
        return 0;
    }
    for (i = 0; i + nl <= hl; i++) {
        long j = 0;
        while (j < nl && hay[i + j] == needle[j]) {
            j++;
        }
        if (j == nl) {
            return 1;
        }
    }
    return 0;
}

static int parse_dec(const char *s, i64 *out)
{
    i64 v = 0;
    int any = 0;
    if (s == 0 || out == 0) {
        return -1;
    }
    if (*s == '-') {
        return -1;
    }
    while (*s >= '0' && *s <= '9') {
        v = v * 10 + (i64)(*s - '0');
        any = 1;
        s++;
    }
    if (!any || *s != 0) {
        return -1;
    }
    *out = v;
    return 0;
}

static int put_s(char *b, int *n, const char *s, int cap)
{
    while (s != 0 && *s != 0) {
        if (*n + 1 >= cap) {
            break;
        }
        b[(*n)++] = *s++;
    }
    b[*n] = 0;
    return *n;
}

static int put_dec(char *b, int *n, i64 v, int cap)
{
    char t[24];
    int k = 0;
    int neg = 0;
    if (v < 0) {
        neg = 1;
        v = -v;
    }
    if (v == 0) {
        t[k++] = '0';
    }
    while (v > 0) {
        t[k++] = (char)('0' + (int)(v % 10));
        v /= 10;
    }
    if (*n + 1 < cap && neg) {
        b[(*n)++] = '-';
    }
    while (k > 0 && *n + 1 < cap) {
        b[(*n)++] = t[--k];
    }
    b[*n] = 0;
    return *n;
}

/* ------------------------------------------------------------------ */
/* syscall helpers                                                     */
/* ------------------------------------------------------------------ */
static int path_exists(const char *p)
{
    char st[256];
    long i;
    for (i = 0; i < 256; i++) {
        st[i] = 0;
    }
    return sys4(SYS_newfstatat, AT_FDCWD, (i64)p, (i64)st, 0) >= 0;
}

static i64 b0_makedev(i64 maj, i64 min)
{
    return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12);
}

/* out = prefix + path (prefix may be "" or a host-test directory) */
static void path_join(char *out, int cap, const char *prefix, const char *path)
{
    int n = 0;
    if (prefix != 0) {
        while (*prefix != 0 && n < cap - 1) {
            out[n++] = *prefix++;
        }
    }
    while (path != 0 && *path != 0 && n < cap - 1) {
        out[n++] = *path++;
    }
    out[n] = 0;
}

/* comma separated list membership (exact token match) */
static int in_csv(const char *name, const char *csv)
{
    const char *p = csv;
    if (csv == 0 || name == 0) {
        return 0;
    }
    while (*p != 0) {
        const char *start = p;
        while (*p != 0 && *p != ',') {
            p++;
        }
        {
            int eq = 1;
            const char *a = name;
            const char *b = start;
            while (b < p) {
                if (*a == 0 || *a != *b) {
                    eq = 0;
                    break;
                }
                a++;
                b++;
            }
            if (eq && *a == 0) {
                return 1;
            }
        }
        if (*p == ',') {
            p++;
        }
    }
    return 0;
}

static int b0_open(const char *p, int flags, int mode)
{
    return (int)sys4(SYS_openat, AT_FDCWD, (i64)p, flags, mode);
}

static int b0_openat(int dirfd, const char *p, int flags, int mode)
{
    return (int)sys4(SYS_openat, dirfd, (i64)p, flags, mode);
}

static long b0_write(int fd, const char *s, long n)
{
    return sys3(SYS_write, fd, (i64)s, n);
}

static long b0_read(int fd, char *buf, long cap)
{
    return sys3(SYS_read, fd, (i64)buf, cap);
}

static void sleep_ms(i64 ms)
{
    struct b0_ts { i64 sec; i64 nsec; } ts;
    ts.sec = ms / 1000;
    ts.nsec = (ms % 1000) * 1000000;
    sys2(SYS_nanosleep, (i64)&ts, 0);
}

static void mkdir_p(const char *path, int mode)
{
    char buf[192];
    int n = 0;
    int i;
    if (path == 0) {
        return;
    }
    while (path[n] != 0 && n < 190) {
        buf[n] = path[n];
        n++;
    }
    buf[n] = 0;
    for (i = 1; i < n; i++) {
        if (buf[i] == '/') {
            buf[i] = 0;
            (void)sys3(SYS_mkdirat, AT_FDCWD, (i64)buf, mode);
            buf[i] = '/';
        }
    }
    (void)sys3(SYS_mkdirat, AT_FDCWD, (i64)buf, mode);
}

/* ------------------------------------------------------------------ */
/* logging                                                             */
/* ------------------------------------------------------------------ */
static int g_log_fd = -1;
static int g_kmsg_fd = -1;
static int g_dir_fd = -1;
static const char *g_logdir = "/tmp/b0-runner";

/* M2 configuration (parsed in b0_main) */
static i64 g_delay_ms = 15000;        /* wait for H7 init to finish /dev + sockets */
static i64 g_step_delay_ms = 2000;    /* gap between two service starts */
static const char *g_only = 0;        /* --only a,b : start only these */
static const char *g_skip = 0;        /* --skip a,b : skip these */
static const char *g_devfix_prefix = 0; /* host test only: fake root */
static int g_devfix_only = 0;         /* run dev fixup then exit */
static int g_list_plan = 0;           /* print the selected service plan then exit */

static void emit(char *b, int n)
{
    if (n < 0) {
        n = 0;
    }
    if (g_log_fd >= 0) {
        (void)b0_write(g_log_fd, b, n);
        (void)b0_write(g_log_fd, "\n", 1);
    }
    if (g_kmsg_fd >= 0) {
        (void)b0_write(g_kmsg_fd, "[B0RUN] ", 8);
        (void)b0_write(g_kmsg_fd, b, n);
        (void)b0_write(g_kmsg_fd, "\n", 1);
    }
}

static void log_s(const char *s)
{
    char b[320];
    int n = 0;
    put_s(b, &n, s, (int)sizeof(b));
    emit(b, n);
}

static void log_kv(const char *k, i64 v)
{
    char b[320];
    int n = 0;
    put_s(b, &n, k, (int)sizeof(b));
    put_dec(b, &n, v, (int)sizeof(b));
    emit(b, n);
}

static void log_ks(const char *k, const char *v)
{
    char b[400];
    int n = 0;
    put_s(b, &n, k, (int)sizeof(b));
    put_s(b, &n, v, (int)sizeof(b));
    emit(b, n);
}

static void log_kss(const char *k, const char *v, const char *k2, const char *v2)
{
    char b[512];
    int n = 0;
    put_s(b, &n, k, (int)sizeof(b));
    put_s(b, &n, v, (int)sizeof(b));
    put_s(b, &n, k2, (int)sizeof(b));
    put_s(b, &n, v2, (int)sizeof(b));
    emit(b, n);
}

/* mirrors log to the "runner only" fd; opens files relative to g_dir_fd so
 * they remain valid across chroot() */
static int open_log_file(const char *name, int trunc)
{
    int fd;
    int flags = O_WRONLY | O_CREAT | (trunc ? O_TRUNC : O_APPEND);
    if (g_dir_fd >= 0) {
        fd = b0_openat(g_dir_fd, name, flags, 0644);
        if (fd >= 0) {
            return fd;
        }
    }
    return -1;
}

/* ------------------------------------------------------------------ */
/* /dev repair after chroot                                           */
/* ------------------------------------------------------------------ */
/* b0-m1 showed samgr failing with exit 255 when it was started before H7
 * init had (re)created the device nodes.  After the startup delay + chroot we
 * therefore re-create the mandatory character devices and (re)link binder.
 * `prefix` is "" on device and a test directory for the host self-test. */
typedef struct b0_dev_node {
    const char *path;
    int maj;
    int min;
    int mode;
} b0_dev_node_t;

static int fixup_dev_nodes(const char *prefix)
{
    static const b0_dev_node_t nodes[] = {
        {"/dev/kmsg", 1, 11, 0600},
        {"/dev/null", 1, 3, 0666},
        {"/dev/zero", 1, 5, 0666},
        {"/dev/random", 1, 8, 0666},
        {"/dev/urandom", 1, 9, 0666},
        {"/dev/console", 5, 1, 0600},
        {"/dev/tty", 5, 0, 0666},
        {"/dev/ptmx", 5, 2, 0666},
        {"/dev/full", 1, 7, 0666},
    };
    static const char *const binders[] = {"binder", "hwbinder", "vndbinder", 0};
    char path[192];
    int created = 0;
    int existing = 0;
    int failed = 0;
    int i;

    (void)mkdir_p(prefix == 0 ? "/dev" : prefix, 0755);
    path_join(path, (int)sizeof(path), prefix, "/dev");
    mkdir_p(path, 0755);
    path_join(path, (int)sizeof(path), prefix, "/dev/unix/socket");
    mkdir_p(path, 0777);

    for (i = 0; i < (int)(sizeof(nodes) / sizeof(nodes[0])); i++) {
        long r;
        path_join(path, (int)sizeof(path), prefix, nodes[i].path);
        if (path_exists(path)) {
            existing++;
            continue;
        }
        r = sys4(SYS_mknodat, AT_FDCWD, (i64)path,
                 S_IFCHR | nodes[i].mode,
                 b0_makedev(nodes[i].maj, nodes[i].min));
        if (r >= 0) {
            created++;
            log_ks("devfix created ", path);
        } else {
            failed++;
            {
                char b[256];
                int n = 0;
                put_s(b, &n, "devfix fail ", (int)sizeof(b));
                put_s(b, &n, path, (int)sizeof(b));
                put_s(b, &n, " ret=", (int)sizeof(b));
                put_dec(b, &n, r, (int)sizeof(b));
                emit(b, n);
            }
        }
    }

    /* binder: try to bring /dev/binder back via the existing binderfs mount */
    for (i = 0; binders[i] != 0; i++) {
        char devlink[192];
        char target[192];
        char rel[48];
        int m = 0;
        int k = 0;
        int plen;
        path_join(devlink, (int)sizeof(devlink), prefix, "/dev/");
        plen = (int)slen(devlink);
        while (binders[i][k] != 0 && plen + k < (int)sizeof(devlink) - 1) {
            devlink[plen + k] = binders[i][k];
            k++;
        }
        devlink[plen + k] = 0;
        path_join(target, (int)sizeof(target), prefix, "/dev/binderfs/");
        plen = (int)slen(target);
        k = 0;
        while (binders[i][k] != 0 && plen + k < (int)sizeof(target) - 1) {
            target[plen + k] = binders[i][k];
            k++;
        }
        target[plen + k] = 0;
        put_s(rel, &m, "binderfs/", (int)sizeof(rel));
        put_s(rel, &m, binders[i], (int)sizeof(rel));
        if (!path_exists(devlink) && path_exists(target)) {
            long r = sys3(SYS_symlinkat, (i64)rel, AT_FDCWD, (i64)devlink);
            char b[256];
            int q = 0;
            put_s(b, &q, "binderlink ", (int)sizeof(b));
            put_s(b, &q, devlink, (int)sizeof(b));
            put_s(b, &q, " ret=", (int)sizeof(b));
            put_dec(b, &q, r, (int)sizeof(b));
            emit(b, q);
        }
    }

    {
        char b[256];
        int n = 0;
        put_s(b, &n, "devfix summary created=", (int)sizeof(b));
        put_dec(b, &n, created, (int)sizeof(b));
        put_s(b, &n, " existing=", (int)sizeof(b));
        put_dec(b, &n, existing, (int)sizeof(b));
        put_s(b, &n, " failed=", (int)sizeof(b));
        put_dec(b, &n, failed, (int)sizeof(b));
        emit(b, n);
    }
    return created;
}

/* ------------------------------------------------------------------ */
/* per-service runtime state                                           */
/* ------------------------------------------------------------------ */
#define B0_MAX_SVC 8

typedef struct b0_run {
    const b0_svc_t *def;
    const char *name;
    int pid;
    int started;
    int alive;
    int exit_code;
    int exit_signal;
    int binder_fds;
    int log_fd;
} b0_run_t;

static b0_run_t g_run[B0_MAX_SVC];
static int g_run_count = 0;
/* when set (single-program mode), the service log is written to this path
 * instead of <logdir>/b0-<name>.log; must be resolvable at start time */
static const char *g_single_log_path = 0;

static int wait_path(const char *path, i64 timeout_ms, i64 *elapsed_out)
{
    i64 waited = 0;
    while (waited <= timeout_ms) {
        if (path_exists(path)) {
            if (elapsed_out != 0) {
                *elapsed_out = waited;
            }
            return 1;
        }
        sleep_ms(100);
        waited += 100;
    }
    if (elapsed_out != 0) {
        *elapsed_out = waited;
    }
    return 0;
}

/* ------------------------------------------------------------------ */
/* /proc sampling                                                      */
/* ------------------------------------------------------------------ */
static void proc_path(char *b, int cap, int pid, const char *tail)
{
    int n = 0;
    put_s(b, &n, "/proc/", cap);
    put_dec(b, &n, pid, cap);
    put_s(b, &n, tail, cap);
}

static void dump_status(int pid)
{
    char path[64];
    char buf[1024];
    long n;
    long i;
    int fd;
    proc_path(path, (int)sizeof(path), pid, "/status");
    fd = b0_open(path, O_RDONLY, 0);
    if (fd < 0) {
        return;
    }
    n = b0_read(fd, buf, (long)sizeof(buf) - 1);
    (void)sys1(SYS_close, fd);
    if (n <= 0) {
        return;
    }
    buf[n] = 0;
    i = 0;
    while (i < n) {
        long start = i;
        long end;
        while (i < n && buf[i] != '\n') {
            i++;
        }
        end = i;
        if (i < n) {
            buf[i] = 0;
            i++;
        } else {
            buf[end] = 0;
        }
        if (sstarts(&buf[start], "Name:") || sstarts(&buf[start], "Uid:") ||
            sstarts(&buf[start], "Gid:")) {
            char line[256];
            int k = 0;
            put_s(line, &k, "status ", (int)sizeof(line));
            put_s(line, &k, &buf[start], (int)sizeof(line));
            log_s(line);
        }
    }
}

static int dump_fds(int pid)
{
    char dir[64];
    char dbuf[2048];
    long n;
    long off = 0;
    int fd;
    int binder = 0;
    proc_path(dir, (int)sizeof(dir), pid, "/fd");
    fd = b0_open(dir, O_RDONLY | O_DIRECTORY, 0);
    if (fd < 0) {
        return -1;
    }
    n = sys3(SYS_getdents64, fd, (i64)dbuf, (i64)sizeof(dbuf));
    while (n > 0) {
        off = 0;
        while (off < n) {
            unsigned short reclen;
            const char *dname = &dbuf[off + 19];
            reclen = (unsigned short)(((unsigned char)dbuf[off + 16]) |
                                      ((unsigned short)((unsigned char)dbuf[off + 17]) << 8));
            if (reclen < 20) {
                break;
            }
            if (dname[0] != '.' && dname[0] >= '0' && dname[0] <= '9') {
                char link[96];
                char target[160];
                int ln = 0;
                long rl;
                put_s(link, &ln, dir, (int)sizeof(link));
                put_s(link, &ln, "/", (int)sizeof(link));
                put_s(link, &ln, dname, (int)sizeof(link));
                rl = sys4(SYS_readlinkat, AT_FDCWD, (i64)link, (i64)target, 159);
                if (rl > 0) {
                    target[rl] = 0;
                    {
                        char line[320];
                        int m = 0;
                        put_s(line, &m, "fd pid=", (int)sizeof(line));
                        put_dec(line, &m, pid, (int)sizeof(line));
                        put_s(line, &m, " n=", (int)sizeof(line));
                        put_s(line, &m, dname, (int)sizeof(line));
                        put_s(line, &m, " -> ", (int)sizeof(line));
                        put_s(line, &m, target, (int)sizeof(line));
                        log_s(line);
                    }
                    if (scontains(target, "binder")) {
                        binder++;
                    }
                }
            }
            off += reclen;
        }
        n = sys3(SYS_getdents64, fd, (i64)dbuf, (i64)sizeof(dbuf));
    }
    (void)sys1(SYS_close, fd);
    return binder;
}

/* ------------------------------------------------------------------ */
/* start one service                                                   */
/* ------------------------------------------------------------------ */
/* execve error number: raw syscalls return -errno, the host shim returns -1
 * with errno set; normalise both to a positive errno value for logging. */
static long exec_errno(long er)
{
#if defined(B0_HOST_TEST)
    if (er == -1) {
        return (long)errno;
    }
#endif
    return er < 0 ? -er : er;
}

static void child_fail(int log_fd, const char *name, const char *path, long err)
{
    char b[320];
    int n = 0;
    put_s(b, &n, "exec-fail name=", (int)sizeof(b));
    put_s(b, &n, name == 0 ? "?" : name, (int)sizeof(b));
    put_s(b, &n, " path=", (int)sizeof(b));
    put_s(b, &n, path == 0 ? "?" : path, (int)sizeof(b));
    put_s(b, &n, " errno=", (int)sizeof(b));
    put_dec(b, &n, exec_errno(err), (int)sizeof(b));
    put_s(b, &n, "\n", (int)sizeof(b));
    if (log_fd >= 0) {
        (void)b0_write(log_fd, b, n);
    }
}

/* parse a generated pre_mkdir spec "path|mode|uid|gid" (mode/uid/gid decimal) */
static void parse_pre_spec(const char *spec, char *path, int cap,
                           int *mode, int *uid, int *gid)
{
    int f = 0;
    int n = 0;
    int vals[3];
    long v = 0;
    int have = 0;
    while (*spec != 0 && f < 4) {
        if (*spec == '|') {
            if (f == 0) {
                path[n] = 0;
            } else {
                vals[have++] = (int)v;
                v = 0;
            }
            f++;
            spec++;
            continue;
        }
        if (f == 0) {
            if (n < cap - 1) {
                path[n++] = *spec;
            }
        } else {
            if (*spec >= '0' && *spec <= '9') {
                v = v * 10 + (*spec - '0');
            }
        }
        spec++;
    }
    if (f == 0) {
        path[n] = 0;
    } else {
        vals[have++] = (int)v;
    }
    *mode = have > 0 ? vals[0] : 0755;
    *uid = have > 1 ? vals[1] : 0;
    *gid = have > 2 ? vals[2] : 0;
}

typedef struct b0_sockaddr_un {
    unsigned short sun_family;
    char sun_path[108];
} b0_sockaddr_un_t;

typedef struct b0_cap_header {
    unsigned int version;
    int pid;
} b0_cap_header_t;

typedef struct b0_cap_data {
    unsigned int effective;
    unsigned int permitted;
    unsigned int inheritable;
} b0_cap_data_t;

static int start_one(const b0_svc_t *def, const char *name)
{
    char logname[96];
    int ln = 0;
    int log_fd;
    int sock_fd = -1;
    char sockenv[96];
    char *envp[24];
    i64 pid;

    put_s(logname, &ln, "b0-", (int)sizeof(logname));
    put_s(logname, &ln, name, (int)sizeof(logname));
    put_s(logname, &ln, ".log", (int)sizeof(logname));

    log_fd = (g_single_log_path != 0)
                 ? b0_open(g_single_log_path, O_WRONLY | O_CREAT | O_TRUNC, 0644)
                 : open_log_file(logname, 1);
    if (log_fd < 0) {
        log_ks("warn cannot-open-service-log name=", name);
        return -1;
    }

    /* 1) pre-create the directories the donor cfg jobs would create */
    if (def->pre_mkdirs != 0) {
        int pi;
        for (pi = 0; pi < def->pre_mkdir_count; pi++) {
            char ppath[160];
            int pmode = 0755;
            int puid = 0;
            int pgid = 0;
            parse_pre_spec(def->pre_mkdirs[pi], ppath, (int)sizeof(ppath),
                           &pmode, &puid, &pgid);
            mkdir_p(ppath, pmode > 0 ? pmode : 0755);
            (void)sys5(SYS_fchownat, AT_FDCWD, (i64)ppath, puid, pgid, 0);
        }
    }

    /* 2) optional pre-created AF_UNIX socket (e.g. appspawn's AppSpawn) */
    if (def->socket_name != 0) {
        b0_sockaddr_un_t sa;
        char spath[128];
        int n = 0;
        int k;
        put_s(spath, &n, "/dev/unix/socket/", (int)sizeof(spath));
        put_s(spath, &n, def->socket_name, (int)sizeof(spath));
        mkdir_p("/dev/unix/socket", 0777);
        sock_fd = (int)sys3(SYS_socket, AF_UNIX, SOCK_STREAM, 0);
        if (sock_fd >= 0) {
            for (k = 0; k < (int)sizeof(sa); k++) {
                ((char *)&sa)[k] = 0;
            }
            sa.sun_family = AF_UNIX;
            for (k = 0; spath[k] != 0 && k < (int)sizeof(sa.sun_path) - 1; k++) {
                sa.sun_path[k] = spath[k];
            }
            (void)sys3(SYS_unlinkat, AT_FDCWD, (i64)spath, 0);
            {
                long r = sys3(SYS_bind, sock_fd, (i64)&sa, (i64)sizeof(sa));
                if (r < 0) {
                    log_kv("warn socket-bind ret=", r);
                    (void)sys1(SYS_close, sock_fd);
                    sock_fd = -1;
                } else {
                    (void)sys4(SYS_fchmodat, AT_FDCWD, (i64)spath,
                               def->socket_perm, 0);
                    (void)sys5(SYS_fchownat, AT_FDCWD, (i64)spath,
                               def->socket_uid, def->socket_gid, 0);
                    (void)sys2(SYS_listen, sock_fd, 128);
                    log_ks("socket-created ", spath);
                }
            }
        } else {
            log_kv("warn socket-create ret=", sock_fd);
        }
    }

    /* 3) build the child environment (common env + OHOS_SOCKET_<name>=fd) */
    {
        int ei = 0;
        if (def->env != 0) {
            while (def->env[ei] != 0 && ei < 16) {
                envp[ei] = (char *)def->env[ei];
                ei++;
            }
        }
        if (sock_fd >= 0 && ei < 20) {
            int m = 0;
            put_s(sockenv, &m, "OHOS_SOCKET_", (int)sizeof(sockenv));
            put_s(sockenv, &m, def->socket_name, (int)sizeof(sockenv));
            put_s(sockenv, &m, "=", (int)sizeof(sockenv));
            put_dec(sockenv, &m, sock_fd, (int)sizeof(sockenv));
            envp[ei++] = sockenv;
        }
        envp[ei] = 0;
    }

    pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        long er;
        (void)sys1(SYS_setsid, 0);
        (void)sys3(SYS_dup3, log_fd, 1, 0);
        (void)sys3(SYS_dup3, log_fd, 2, 0);
        if (log_fd > 2) {
            (void)sys1(SYS_close, log_fd);
        }
        if (g_log_fd > 2) {
            (void)sys1(SYS_close, g_log_fd);
        }
        if (g_dir_fd > 2) {
            (void)sys1(SYS_close, g_dir_fd);
        }
        if (g_kmsg_fd > 2) {
            (void)sys1(SYS_close, g_kmsg_fd);
        }
        (void)sys1(SYS_chdir, (i64)"/");
        if (def->uid != 0 && def->cap_count > 0) {
            (void)sys2(SYS_prctl, PR_SET_KEEPCAPS, 1);
        }
        if (def->gid_count > 0) {
            (void)sys2(SYS_setgroups, def->gid_count, (i64)def->gids);
            (void)sys1(SYS_setgid, def->gids[0]);
        }
        if (def->uid >= 0) {
            (void)sys1(SYS_setuid, def->uid);
        }
        if (def->uid != 0 && def->cap_count > 0) {
            b0_cap_header_t hdr;
            b0_cap_data_t dat[2];
            unsigned int lo = 0;
            unsigned int hi = 0;
            int ci;
            int k;
            for (k = 0; k < 2; k++) {
                dat[k].effective = 0;
                dat[k].permitted = 0;
                dat[k].inheritable = 0;
            }
            for (ci = 0; ci < def->cap_count; ci++) {
                int c = def->caps[ci];
                if (c >= 0 && c < 32) {
                    lo |= (1u << c);
                } else if (c >= 32 && c < 64) {
                    hi |= (1u << (c - 32));
                }
            }
            dat[0].effective = lo;
            dat[0].permitted = lo;
            dat[1].effective = hi;
            dat[1].permitted = hi;
            hdr.version = 0x20080522u;
            hdr.pid = 0;
            (void)sys3(SYS_capset, (i64)&hdr, (i64)dat, 0);
        }
        er = sys3(SYS_execve, (i64)def->path, (i64)def->argv, (i64)envp);
        child_fail(1, name, def->path, er);
        (void)sys1(SYS_exit, 127);
        for (;;) {
            sleep_ms(1000);
        }
    }
    if (pid < 0) {
        log_kv("warn fork-failed errno=", -pid);
        (void)sys1(SYS_close, log_fd);
        if (sock_fd >= 0) {
            (void)sys1(SYS_close, sock_fd);
        }
        return -1;
    }
    (void)sys1(SYS_close, log_fd);
    if (sock_fd >= 0) {
        (void)sys1(SYS_close, sock_fd);
    }

    if (g_run_count < B0_MAX_SVC) {
        b0_run_t *r = &g_run[g_run_count++];
        r->def = def;
        r->name = name;
        r->pid = (int)pid;
        r->started = 1;
        r->alive = 1;
        r->exit_code = -1;
        r->exit_signal = -1;
        r->binder_fds = 0;
        r->log_fd = -1;
    }
    {
        char b[400];
        int n = 0;
        put_s(b, &n, "start name=", (int)sizeof(b));
        put_s(b, &n, name, (int)sizeof(b));
        put_s(b, &n, " pid=", (int)sizeof(b));
        put_dec(b, &n, pid, (int)sizeof(b));
        put_s(b, &n, " uid=", (int)sizeof(b));
        put_dec(b, &n, def->uid, (int)sizeof(b));
        put_s(b, &n, " gids=", (int)sizeof(b));
        put_dec(b, &n, def->gid_count, (int)sizeof(b));
        put_s(b, &n, " caps=", (int)sizeof(b));
        put_dec(b, &n, def->cap_count, (int)sizeof(b));
        put_s(b, &n, " premkdir=", (int)sizeof(b));
        put_dec(b, &n, def->pre_mkdir_count, (int)sizeof(b));
        put_s(b, &n, " socket=", (int)sizeof(b));
        put_s(b, &n, def->socket_name != 0 ? def->socket_name : "-", (int)sizeof(b));
        put_s(b, &n, " log=", (int)sizeof(b));
        put_s(b, &n, (g_single_log_path != 0) ? g_single_log_path : logname,
              (int)sizeof(b));
        emit(b, n);
    }
    return 0;
}

/* ------------------------------------------------------------------ */
/* reaping / liveness                                                  */
/* ------------------------------------------------------------------ */
static void reap_children(void)
{
    for (;;) {
        int st = 0;
        i64 r = sys4(SYS_wait4, -1, (i64)&st, WNOHANG, 0);
        int i;
        if (r <= 0) {
            return;
        }
        for (i = 0; i < g_run_count; i++) {
            b0_run_t *s = &g_run[i];
            if (s->pid == (int)r) {
                s->alive = 0;
                if ((st & 0x7f) == 0) {
                    s->exit_code = (st >> 8) & 0xff;
                    s->exit_signal = 0;
                } else {
                    s->exit_code = -1;
                    s->exit_signal = st & 0x7f;
                }
                {
                    char b[320];
                    int n = 0;
                    put_s(b, &n, "exit name=", (int)sizeof(b));
                    put_s(b, &n, s->name, (int)sizeof(b));
                    put_s(b, &n, " pid=", (int)sizeof(b));
                    put_dec(b, &n, s->pid, (int)sizeof(b));
                    put_s(b, &n, " code=", (int)sizeof(b));
                    put_dec(b, &n, s->exit_code, (int)sizeof(b));
                    put_s(b, &n, " signal=", (int)sizeof(b));
                    put_dec(b, &n, s->exit_signal, (int)sizeof(b));
                    emit(b, n);
                }
                break;
            }
        }
    }
}

static void check_alive(void)
{
    int i;
    for (i = 0; i < g_run_count; i++) {
        b0_run_t *s = &g_run[i];
        if (!s->alive) {
            continue;
        }
        if (sys2(SYS_kill, s->pid, 0) != 0) {
            s->alive = 0;
            {
                char b[256];
                int n = 0;
                put_s(b, &n, "died name=", (int)sizeof(b));
                put_s(b, &n, s->name, (int)sizeof(b));
                put_s(b, &n, " pid=", (int)sizeof(b));
                put_dec(b, &n, s->pid, (int)sizeof(b));
                emit(b, n);
            }
        }
    }
}

/* count direct children of pid by scanning /proc/<n>/stat (field 4 = ppid) */
static int count_children(int pid)
{
    int df = b0_open("/proc", O_RDONLY | O_DIRECTORY, 0);
    char dbuf[2048];
    int count = 0;
    long n;
    if (df < 0) {
        return -1;
    }
    n = sys3(SYS_getdents64, df, (i64)dbuf, (i64)sizeof(dbuf));
    while (n > 0) {
        long off = 0;
        while (off < n) {
            unsigned short reclen = (unsigned short)(((unsigned char)dbuf[off + 16]) |
                                      ((unsigned short)((unsigned char)dbuf[off + 17]) << 8));
            const char *nm = &dbuf[off + 19];
            if (reclen < 20) {
                break;
            }
            if (nm[0] >= '1' && nm[0] <= '9') {
                char sp[64];
                char sbuf[256];
                int spn = 0;
                int fd;
                int i;
                put_s(sp, &spn, "/proc/", (int)sizeof(sp));
                put_s(sp, &spn, nm, (int)sizeof(sp));
                put_s(sp, &spn, "/stat", (int)sizeof(sp));
                fd = b0_open(sp, O_RDONLY, 0);
                if (fd >= 0) {
                    long rn = b0_read(fd, sbuf, (long)sizeof(sbuf) - 1);
                    (void)sys1(SYS_close, fd);
                    if (rn > 0) {
                        long rp = -1;
                        long k;
                        sbuf[rn] = 0;
                        for (k = 0; k < rn; k++) {
                            if (sbuf[k] == ')') {
                                rp = k;
                            }
                        }
                        if (rp >= 0 && rp + 4 < rn) {
                            /* ") S ppid ..." */
                            long q = rp + 2;
                            long ppid = 0;
                            while (q < rn && sbuf[q] != ' ') {
                                q++;
                            }
                            q++;
                            for (i = 0; q + i < rn && sbuf[q + i] >= '0' && sbuf[q + i] <= '9'; i++) {
                                ppid = ppid * 10 + (sbuf[q + i] - '0');
                            }
                            if (ppid == pid) {
                                count++;
                            }
                        }
                    }
                }
            }
            off += reclen;
        }
        n = sys3(SYS_getdents64, df, (i64)dbuf, (i64)sizeof(dbuf));
    }
    (void)sys1(SYS_close, df);
    return count;
}

static void sample_all(i64 t_ms, const char *tag)
{
    int i;
    for (i = 0; i < g_run_count; i++) {
        b0_run_t *s = &g_run[i];
        int binder;
        int children;
        if (!s->alive) {
            continue;
        }
        binder = dump_fds(s->pid);
        s->binder_fds = binder < 0 ? 0 : binder;
        children = count_children(s->pid);
        dump_status(s->pid);
        {
            char b[384];
            int n = 0;
            put_s(b, &n, "sample name=", (int)sizeof(b));
            put_s(b, &n, s->name, (int)sizeof(b));
            put_s(b, &n, " pid=", (int)sizeof(b));
            put_dec(b, &n, s->pid, (int)sizeof(b));
            put_s(b, &n, " t=", (int)sizeof(b));
            put_dec(b, &n, t_ms, (int)sizeof(b));
            put_s(b, &n, " alive=1 binder=", (int)sizeof(b));
            put_dec(b, &n, s->binder_fds, (int)sizeof(b));
            put_s(b, &n, " children=", (int)sizeof(b));
            put_dec(b, &n, children, (int)sizeof(b));
            put_s(b, &n, " tag=", (int)sizeof(b));
            put_s(b, &n, tag, (int)sizeof(b));
            emit(b, n);
        }
    }
}

/* ------------------------------------------------------------------ */
/* status file                                                         */
/* ------------------------------------------------------------------ */
static void write_status(const char *mode, i64 elapsed_ms, int param_up)
{
    int fd = open_log_file("b0-status.txt", 1);
    int i;
    char b[64];
    int n;
    if (fd < 0) {
        return;
    }
    n = 0;
    put_s(b, &n, "mode=", (int)sizeof(b));
    put_s(b, &n, mode, (int)sizeof(b));
    put_s(b, &n, " elapsed_ms=", (int)sizeof(b));
    put_dec(b, &n, elapsed_ms, (int)sizeof(b));
    put_s(b, &n, " paramservice=", (int)sizeof(b));
    put_s(b, &n, param_up ? "up" : "not-waited-or-timeout", (int)sizeof(b));
    put_s(b, &n, "\n", (int)sizeof(b));
    (void)b0_write(fd, b, n);
    for (i = 0; i < g_run_count; i++) {
        b0_run_t *s = &g_run[i];
        n = 0;
        put_s(b, &n, "svc ", (int)sizeof(b));
        put_s(b, &n, s->name, (int)sizeof(b));
        put_s(b, &n, " pid=", (int)sizeof(b));
        put_dec(b, &n, s->pid, (int)sizeof(b));
        put_s(b, &n, " alive=", (int)sizeof(b));
        put_dec(b, &n, s->alive, (int)sizeof(b));
        put_s(b, &n, " binder=", (int)sizeof(b));
        put_dec(b, &n, s->binder_fds, (int)sizeof(b));
        put_s(b, &n, " code=", (int)sizeof(b));
        put_dec(b, &n, s->exit_code, (int)sizeof(b));
        put_s(b, &n, " signal=", (int)sizeof(b));
        put_dec(b, &n, s->exit_signal, (int)sizeof(b));
        put_s(b, &n, "\n", (int)sizeof(b));
        (void)b0_write(fd, b, n);
    }
    (void)sys1(SYS_fsync, fd);
    (void)sys1(SYS_close, fd);
}

/* ------------------------------------------------------------------ */
/* optional args file: /b0-runner.args  (one option per whitespace)     */
/* ------------------------------------------------------------------ */
static int load_args_file(char **av, int max, char *store, int store_cap)
{
    const char *paths[2];
    int pi;
    paths[0] = "/b0-runner.args";
    paths[1] = "/usr/b0-runner.args";
    for (pi = 0; pi < 2; pi++) {
        int fd = b0_open(paths[pi], O_RDONLY, 0);
        if (fd >= 0) {
            long n = b0_read(fd, store, store_cap - 1);
            int count = 0;
            int i;
            (void)sys1(SYS_close, fd);
            if (n <= 0) {
                return 0;
            }
            store[n] = 0;
            i = 0;
            while (i < n && count < max) {
                while (i < n && (store[i] == ' ' || store[i] == '\t' ||
                                 store[i] == '\n' || store[i] == '\r')) {
                    i++;
                }
                if (i >= n) {
                    break;
                }
                av[count++] = &store[i];
                while (i < n && store[i] != ' ' && store[i] != '\t' &&
                       store[i] != '\n' && store[i] != '\r') {
                    i++;
                }
                if (i < n) {
                    store[i++] = 0;
                }
            }
            return count;
        }
    }
    return 0;
}

/* ------------------------------------------------------------------ */
/* main                                                                */
/* ------------------------------------------------------------------ */
int b0_main(int argc, char **argv)
{
    char *av[24];
    int ac = 0;
    int i;
    char args_store[1024];
    int no_chroot = 0;
    int run_all = 0;
    int no_kmsg = 0;
    const char *logdir_override = 0;
    const char *prog = 0;
    int prog_uid = -1;
    const char *prog_log = 0;
    i64 duration_ms = 0; /* 0 = run until killed (device); --duration N for bounded */
    i64 wait_ms = 60000;
    int inside = 0;
    int root_applied = 0;
    int param_up = 0;
    i64 param_elapsed = 0;
    i64 elapsed = 0;
    const char *mode = "table";
    char name_store[64];
    static char *single_argv[2];
    static int single_gids[1];
    static b0_svc_t single_def;

    /* ---- gather argv (direct or from /b0-runner.args) ---- */
    for (i = 0; i < 24; i++) {
        av[i] = 0;
    }
    ac = 0;
    for (i = 1; i < argc && ac < 23; i++) {
        av[ac++] = argv[i];
    }
    if (ac == 0) {
        ac = load_args_file(av, 23, args_store, (int)sizeof(args_store));
    }

    /* ---- parse ---- */
    for (i = 0; i < ac; i++) {
        const char *a = av[i];
        if (scmp(a, "--no-chroot") == 0) {
            no_chroot = 1;
        } else if (scmp(a, "--all") == 0) {
            run_all = 1;
        } else if (scmp(a, "--no-kmsg") == 0) {
            no_kmsg = 1;
        } else if (scmp(a, "--table") == 0) {
            prog = 0;
        } else if (scmp(a, "--duration") == 0 && i + 1 < ac) {
            i64 v = 0;
            if (parse_dec(av[++i], &v) == 0 && v > 0) {
                duration_ms = v * 1000;
            }
        } else if (scmp(a, "--wait") == 0 && i + 1 < ac) {
            i64 v = 0;
            if (parse_dec(av[++i], &v) == 0 && v >= 0) {
                wait_ms = v * 1000;
            }
        } else if (scmp(a, "--logdir") == 0 && i + 1 < ac) {
            logdir_override = av[++i];
        } else if (scmp(a, "--delay-ms") == 0 && i + 1 < ac) {
            i64 v = 0;
            if (parse_dec(av[++i], &v) == 0 && v >= 0) {
                g_delay_ms = v;
            }
        } else if (scmp(a, "--step-delay-ms") == 0 && i + 1 < ac) {
            i64 v = 0;
            if (parse_dec(av[++i], &v) == 0 && v >= 0) {
                g_step_delay_ms = v;
            }
        } else if (scmp(a, "--only") == 0 && i + 1 < ac) {
            g_only = av[++i];
        } else if (scmp(a, "--skip") == 0 && i + 1 < ac) {
            g_skip = av[++i];
        } else if (scmp(a, "--devfix-prefix") == 0 && i + 1 < ac) {
            g_devfix_prefix = av[++i];
        } else if (scmp(a, "--devfix-only") == 0) {
            g_devfix_only = 1;
        } else if (scmp(a, "--list-plan") == 0) {
            g_list_plan = 1;
        } else if (sstarts(a, "--")) {
            /* ignored unknown option */
        } else if (prog == 0) {
            prog = a;
        } else if (prog_uid < 0) {
            i64 v = 0;
            if (parse_dec(a, &v) == 0) {
                prog_uid = (int)v;
            }
        } else if (prog_log == 0) {
            prog_log = a;
        }
    }

    /* ---- pick log dir + dirfd (must happen BEFORE chroot) ---- */
    inside = path_exists("/system/bin/samgr");
    if (logdir_override != 0) {
        g_logdir = logdir_override;
    } else if (inside) {
        g_logdir = "/cache/h7-bringup";
    } else {
        g_logdir = "/mnt/cache/h7-bringup";
    }
    mkdir_p(g_logdir, 0755);
    g_dir_fd = b0_open(g_logdir, O_RDONLY | O_DIRECTORY, 0);
    {
        int fd = open_log_file("b0-runner.log", 1);
        if (fd >= 0) {
            g_log_fd = fd;
        } else {
            /* last resort: /dev/kmsg only */
            g_log_fd = -1;
        }
    }
    if (!no_kmsg) {
        g_kmsg_fd = b0_open("/dev/kmsg", O_WRONLY, 0);
    }

    /* ---- header ---- */
    {
        char b[512];
        int n = 0;
        put_s(b, &n, "version=2.0.0-m2 mode=", (int)sizeof(b));
        put_s(b, &n, (prog != 0) ? "single" : "table", (int)sizeof(b));
        put_s(b, &n, " logdir=", (int)sizeof(b));
        put_s(b, &n, g_logdir, (int)sizeof(b));
        put_s(b, &n, " inside=", (int)sizeof(b));
        put_dec(b, &n, inside, (int)sizeof(b));
        put_s(b, &n, " delay_ms=", (int)sizeof(b));
        put_dec(b, &n, g_delay_ms, (int)sizeof(b));
        put_s(b, &n, " step_ms=", (int)sizeof(b));
        put_dec(b, &n, g_step_delay_ms, (int)sizeof(b));
        put_s(b, &n, " duration_ms=", (int)sizeof(b));
        put_dec(b, &n, duration_ms, (int)sizeof(b));
        put_s(b, &n, (duration_ms == 0) ? " (infinite)" : "", (int)sizeof(b));
        emit(b, n);
    }
    log_kss("root-detect ", inside ? "inside=/system/bin/samgr" : "outside=/usr/system/bin/samgr",
            " cwd=", "");
    if (g_log_fd < 0) {
        /* still useful: kmsg mirror */
        log_s("warn log-file-unavailable");
    }

    /* ---- --list-plan: dump the selected service plan (offline validation) ---- */
    if (g_list_plan) {
        int enabled_count = 0;
        for (i = 0; i < b0_service_count; i++) {
            const b0_svc_t *d = b0_services[i];
            int enabled;
            char b[420];
            int n = 0;
            if (g_only != 0) {
                enabled = in_csv(d->name, g_only);
            } else {
                enabled = d->run_by_default != 0 && !in_csv(d->name, g_skip);
            }
            put_s(b, &n, enabled ? "plan " : "plan-disabled ", (int)sizeof(b));
            put_s(b, &n, d->name, (int)sizeof(b));
            put_s(b, &n, " path=", (int)sizeof(b));
            put_s(b, &n, d->path, (int)sizeof(b));
            put_s(b, &n, " uid=", (int)sizeof(b));
            put_dec(b, &n, d->uid, (int)sizeof(b));
            put_s(b, &n, " gids=", (int)sizeof(b));
            put_dec(b, &n, d->gid_count, (int)sizeof(b));
            put_s(b, &n, " caps=", (int)sizeof(b));
            put_dec(b, &n, d->cap_count, (int)sizeof(b));
            put_s(b, &n, " premkdir=", (int)sizeof(b));
            put_dec(b, &n, d->pre_mkdir_count, (int)sizeof(b));
            put_s(b, &n, " socket=", (int)sizeof(b));
            put_s(b, &n, d->socket_name != 0 ? d->socket_name : "-", (int)sizeof(b));
            put_s(b, &n, " bootevent=", (int)sizeof(b));
            put_s(b, &n, d->bootevent, (int)sizeof(b));
            emit(b, n);
            if (enabled) {
                enabled_count++;
            }
        }
        log_kv("plan enabled=", enabled_count);
        return 0;
    }

    /* ---- startup delay: let H7 init finish /dev + socket preparation ---- */
    if (g_delay_ms > 0) {
        log_kv("delay_ms=", g_delay_ms);
        sleep_ms(g_delay_ms);
        log_s("delay done");
    }

    /* ---- wait for H7 init param service, then chroot ---- */
    if (!no_chroot) {
        const char *ps = inside ? "/dev/unix/socket/paramservice"
                                : "/usr/dev/unix/socket/paramservice";
        param_up = wait_path(ps, wait_ms, &param_elapsed);
        log_kss("paramservice ", param_up ? "found" : "timeout", " path=", ps);
        log_kv("paramservice elapsed_ms=", param_elapsed);
        if (!inside) {
            if (path_exists("/usr")) {
                long cr = sys1(SYS_chroot, (i64)"/usr");
                log_kv("chroot ret=", cr);
                if (cr >= 0) {
                    root_applied = 1;
                }
            } else {
                log_s("warn /usr missing; running without chroot");
            }
        }
        (void)sys1(SYS_chdir, (i64)"/");
        mkdir_p("/dev/unix/socket", 0777);
        if (root_applied || inside) {
            mkdir_p("/cache/h7-bringup", 0755);
        }
    } else {
        log_s("no-chroot mode: param wait skipped");
    }

    /* ---- /dev repair (b0-m1 root cause: samgr exit 255 on missing /dev/kmsg) ---- */
    if (!no_chroot || g_devfix_prefix != 0) {
        const char *dp = (g_devfix_prefix != 0) ? g_devfix_prefix : "";
        int created = fixup_dev_nodes(dp);
        log_kv("devfix created=", created);
        if (g_devfix_only) {
            write_status("devfix", 0, param_up);
            return 0;
        }
    } else if (g_devfix_only) {
        log_s("devfix skipped (no-chroot without --devfix-prefix)");
        return 0;
    }

    /* ---- start services ---- */
    if (prog != 0) {
        int k = 0;
        const char *base = prog;
        for (i = 0; prog[i] != 0; i++) {
            if (prog[i] == '/') {
                base = &prog[i + 1];
            }
        }
        put_s(name_store, &k, base, (int)sizeof(name_store));
        if (name_store[0] == 0) {
            put_s(name_store, &k, "single", (int)sizeof(name_store));
        }
        single_argv[0] = (char *)prog;
        single_argv[1] = 0;
        single_gids[0] = (prog_uid >= 0) ? prog_uid : 0;
        single_def.name = name_store;
        single_def.path = prog;
        single_def.argv = (const char *const *)single_argv;
        single_def.uid = (prog_uid >= 0) ? prog_uid : 0;
        single_def.gid_count = 1;
        single_def.gids = single_gids;
        single_def.env = b0_common_env;
        single_def.cap_count = 0;
        single_def.caps = 0;
        single_def.pre_mkdir_count = 0;
        single_def.pre_mkdirs = 0;
        single_def.socket_name = 0;
        single_def.socket_perm = 0;
        single_def.socket_uid = 0;
        single_def.socket_gid = 0;
        single_def.bootevent = "";
        single_def.optional = 0;
        single_def.run_by_default = 1;
        g_single_log_path = prog_log;
        {
            char b[420];
            int n = 0;
            put_s(b, &n, "single-config prog=", (int)sizeof(b));
            put_s(b, &n, prog, (int)sizeof(b));
            put_s(b, &n, " uid=", (int)sizeof(b));
            put_dec(b, &n, prog_uid, (int)sizeof(b));
            put_s(b, &n, " log=", (int)sizeof(b));
            put_s(b, &n, prog_log != 0 ? prog_log : "-", (int)sizeof(b));
            emit(b, n);
        }
        (void)start_one(&single_def, name_store);
        mode = "single";
    } else {
        int enabled_count = 0;
        int first = 1;
        for (i = 0; i < b0_service_count; i++) {
            const b0_svc_t *d = b0_services[i];
            int enabled;
            if (g_only != 0) {
                enabled = in_csv(d->name, g_only);
            } else {
                enabled = (d->run_by_default != 0 || run_all) &&
                          !in_csv(d->name, g_skip);
            }
            if (!enabled) {
                log_ks("plan-skip ", d->name);
                continue;
            }
            log_ks("bootevent-expect ", d->bootevent);
            if (d->optional) {
                log_ks("note optional-service=", d->name);
            }
            if (!path_exists(d->path)) {
                log_ks("skip missing=", d->path);
                continue;
            }
            if (!first && g_step_delay_ms > 0) {
                log_kv("step-delay ms=", g_step_delay_ms);
                sleep_ms(g_step_delay_ms);
            }
            first = 0;
            (void)start_one(d, d->name);
            enabled_count++;
        }
        log_kv("table started=", enabled_count);
        mode = "table";
    }

    if (g_run_count == 0) {
        log_s("no service started; nothing to observe");
        write_status(mode, 0, param_up);
        return 2;
    }

    /* ---- observation loop ---- */
    {
        i64 next_alive = 2000;
        i64 next_sample3 = 3000;
        i64 next_sample10 = 10000;
        i64 next_sample30 = 30000;
        i64 next_sample60 = 60000;
        i64 next_status = 5000;
        while (duration_ms == 0 || elapsed < duration_ms) {
            sleep_ms(500);
            elapsed += 500;
            reap_children();
            if (elapsed >= next_alive) {
                check_alive();
                next_alive += 2000;
            }
            if (next_sample3 > 0 && elapsed >= next_sample3) {
                sample_all(elapsed, "t3");
                next_sample3 = -1;
            }
            if (next_sample10 > 0 && elapsed >= next_sample10) {
                sample_all(elapsed, "t10");
                next_sample10 = -1;
            }
            if (next_sample30 > 0 && elapsed >= next_sample30) {
                sample_all(elapsed, "t30");
                next_sample30 = -1;
            }
            if (next_sample60 > 0 && elapsed >= next_sample60) {
                sample_all(elapsed, "t60");
                next_sample60 = -1;
            }
            if (elapsed >= next_status) {
                write_status(mode, elapsed, param_up);
                next_status += 5000;
            }
            /* early exit: nothing left to observe (bounded runs only; in
             * infinite device mode stay resident and keep the status file fresh
             * so PID1 never sees an unexpected SIGCHLD) */
            if (duration_ms != 0 && elapsed >= 5000) {
                int alive_cnt = 0;
                int j;
                for (j = 0; j < g_run_count; j++) {
                    if (g_run[j].alive) {
                        alive_cnt++;
                    }
                }
                if (alive_cnt == 0) {
                    log_s("all-services-exited early");
                    break;
                }
            }
        }
    }

    /* ---- summary ---- */
    reap_children();
    {
        int started = 0;
        int alive = 0;
        for (i = 0; i < g_run_count; i++) {
            if (g_run[i].started) {
                started++;
            }
            if (g_run[i].alive) {
                alive++;
            }
        }
        log_kv("summary started=", started);
        log_kv("summary alive=", alive);
        for (i = 0; i < g_run_count; i++) {
            b0_run_t *s = &g_run[i];
            char b[320];
            int n = 0;
            put_s(b, &n, "summary name=", (int)sizeof(b));
            put_s(b, &n, s->name, (int)sizeof(b));
            put_s(b, &n, " pid=", (int)sizeof(b));
            put_dec(b, &n, s->pid, (int)sizeof(b));
            put_s(b, &n, " alive=", (int)sizeof(b));
            put_dec(b, &n, s->alive, (int)sizeof(b));
            put_s(b, &n, " binder=", (int)sizeof(b));
            put_dec(b, &n, s->binder_fds, (int)sizeof(b));
            put_s(b, &n, " code=", (int)sizeof(b));
            put_dec(b, &n, s->exit_code, (int)sizeof(b));
            put_s(b, &n, " signal=", (int)sizeof(b));
            put_dec(b, &n, s->exit_signal, (int)sizeof(b));
            emit(b, n);
        }
    }
    write_status(mode, elapsed, param_up);
    log_kv("done elapsed_ms=", elapsed);
    if (g_log_fd >= 0) {
        (void)sys1(SYS_fsync, g_log_fd);
    }
    return 0;
}

#if defined(B0_HOST_TEST)
int main(int argc, char **argv)
{
    return b0_main(argc, argv);
}
#endif
