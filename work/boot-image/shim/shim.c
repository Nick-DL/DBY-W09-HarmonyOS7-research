/*
 * H7 bringup-0: /init shim for Huawei DBY-W09 (aarch64, static, no libc).
 *
 * Design goals (see outputs/lead/BOOT-PORT-DESIGN.md):
 *  1. Run as PID1 from the stock `ramdisk` partition (2 MiB, ANDROID! header v0).
 *  2. Keep the stock Android init available at /aninit and exec it at the end,
 *     so a normal Android/HarmonyOS-4.3 boot still happens (safe fallback).
 *  3. Mount userdata read-write, run an optional stage2 diagnostic binary from
 *     /data (so iteration does not require re-flashing), then fall back.
 *  4. Boot-loop protection: create a marker before running stage2; if the
 *     device panics and reboots, the marker makes the shim skip stage2 and go
 *     straight to the Android fallback.
 *
 * Build: clang --target=aarch64-linux-gnu -nostdlib -static -O2 -Wl,-e,_start
 */
typedef unsigned long u64;
typedef long i64;
typedef unsigned int u32;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define O_APPEND 02000

#define S_IFMT 0170000
#define S_IFCHR 0020000
#define S_IFBLK 0060000
#define S_IFDIR 0040000
#define S_IFREG 0100000

#define MS_RDONLY 1
#define MS_NOSUID 2
#define MS_NODEV 4
#define MS_NOEXEC 8
#define MS_NOATIME 1024
#define MNT_DETACH 2

#define WNOHANG 1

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

/* aarch64 syscall numbers */
#define SYS_read 63
#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_lseek 62
#define SYS_mknodat 33
#define SYS_mkdirat 34
#define SYS_umount2 39
#define SYS_mount 40
#define SYS_fsync 82
#define SYS_sync 81
#define SYS_nanosleep 101
#define SYS_clone 220
#define SYS_execve 221
#define SYS_wait4 260
#define SYS_exit 93
#define SYS_reboot 142
#define SYS_getpid 172
#define SYS_getdents64 61
#define SYS_uname 160

#define SIGCHLD 17
#define CLONE_VM 0x00000100
#define CLONE_FS 0x00000200

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }

static long kfd = -1;
static long lfd = -1;

static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static void klog(const char *s) {
    if (kfd >= 0) sys3(SYS_write, kfd, (i64)s, slen(s));
    if (lfd >= 0) { sys3(SYS_write, lfd, (i64)s, slen(s)); sys1(SYS_fsync, lfd); }
}

static void klog_hex(const char *pfx, i64 v) {
    char b[64]; int i = 0;
    for (int j = 0; pfx[j]; j++) b[i++] = pfx[j];
    char t[18]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { int d = v & 0xf; t[n++] = d < 10 ? '0' + d : 'a' + d - 10; v >>= 4; }
    while (n > 0) b[i++] = t[--n];
    b[i++] = '\n'; b[i] = 0;
    klog(b);
}

static int mkdir_p(const char *p, int mode) {
    return (int)sys3(SYS_mkdirat, AT_FDCWD, (i64)p, mode);
}

static int open_wr(const char *p) {
    return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_APPEND, 0644, 0, 0);
}

static int open_rd(const char *p) {
    return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0, 0, 0);
}

static void sleep_ms(i64 ms) {
    i64 ts[2];
    ts[0] = ms / 1000;
    ts[1] = (ms % 1000) * 1000000L;
    sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0);
}

static char logbuf[8192];
static int loglen = 0;
static void logadd(const char *s) {
    while (*s && loglen < (int)sizeof(logbuf) - 1) logbuf[loglen++] = *s++;
    logbuf[loglen] = 0;
}
static void logadd_hex(const char *pfx, i64 v) {
    char b[64]; int i = 0;
    for (int j = 0; pfx[j]; j++) b[i++] = pfx[j];
    char t[18]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { int d = v & 0xf; t[n++] = d < 10 ? '0' + d : 'a' + d - 10; v >>= 4; }
    while (n > 0) b[i++] = t[--n];
    b[i] = 0;
    logadd(b);
}

static void logflush(const char *path) {
    int fd = open_wr(path);
    if (fd >= 0) {
        sys3(SYS_write, fd, (i64)logbuf, loglen);
        sys1(SYS_fsync, fd);
        sys1(SYS_close, fd);
    }
}

static int exec_file(const char *prog, char **argv, char **envp) {
    return (int)sys3(SYS_execve, (i64)prog, (i64)argv, (i64)envp);
}

static const char *DATA_MNT = "/mnt/data";
static const char *DATA_DEV = "/dev/sda40";      /* userdata: LUN0 partition 40, major 259 minor 24 */
static const char *STORE = "/mnt/data/h7-port-test-store";
static const char *LEAD = "/mnt/data/h7-port-test-store/lead";
static const char *MARKER = "/mnt/data/h7-port-test-store/lead/stage2.ran";
static const char *STAGE2 = "/mnt/data/h7-port-test-store/lead/stage2";

void _start(void) {
    /* 1. basic filesystem skeleton (stock cpio already has most dirs). */
    mkdir_p("/dev", 0755);
    mkdir_p("/proc", 0755);
    mkdir_p("/sys", 0755);
    mkdir_p("/mnt", 0755);
    mkdir_p("/mnt/data", 0755);
    mkdir_p("/tmp", 0777);

    /* 2. console + kmsg so early output is visible in dmesg/console. */
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    {
        int c = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_RDWR, 0, 0, 0);
        if (c >= 0) {
            /* dup2(c, 0..2) using syscall 24 (dup3) */
            sys3(24, c, 0, 0); sys3(24, c, 1, 0); sys3(24, c, 2, 0);
        }
    }

    klog("H7BRINGUP: shim pid=");
    {
        char b[16]; i64 p = sys1(SYS_getpid, 0); int n = 0;
        if (!p) b[n++] = '0';
        while (p) { b[n++] = '0' + (p % 10); p /= 10; }
        char o[16]; int k = 0; while (n) o[k++] = b[--n]; o[k] = 0;
        klog(o);
        klog("\n");
    }

    int data_ok = 0;
    {
        /* 3. block device node for userdata (no devtmpfs on this kernel). */
        sys4(SYS_mknodat, AT_FDCWD, (i64)DATA_DEV, S_IFBLK | 0600, makedev(259, 24));
        mkdir_p("/dev/block", 0755);
        sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/block/sda40", S_IFBLK | 0600, makedev(259, 24));

        int r = (int)sys6(SYS_mount, (i64)DATA_DEV, (i64)DATA_MNT, (i64)"f2fs", MS_NOATIME, (i64)"noatime,nodiscard", 0);
        logadd_hex("H7BRINGUP: mount /data rw ret=", r);
        if (r == 0) data_ok = 1;
        if (!data_ok) {
            r = (int)sys6(SYS_mount, (i64)DATA_DEV, (i64)DATA_MNT, (i64)"f2fs", MS_RDONLY | MS_NOATIME, (i64)"noatime,nodiscard", 0);
            logadd_hex("H7BRINGUP: mount /data ro ret=", r);
            if (r == 0) data_ok = 1;
        }
        if (!data_ok) {
            r = (int)sys6(SYS_mount, (i64)DATA_DEV, (i64)DATA_MNT, (i64)"ext4", MS_RDONLY, (i64)"", 0);
            logadd_hex("H7BRINGUP: mount /data ext4 ro ret=", r);
            if (r == 0) data_ok = 1;
        }
    }

    if (data_ok) {
        mkdir_p(STORE, 0755);
        mkdir_p(LEAD, 0755);
        lfd = open_wr("/mnt/data/h7-port-test-store/lead/bringup-0.log");
        klog("H7BRINGUP: data mounted, log file opened\n");
        logadd("H7BRINGUP bringup-0 shim log\n");
        logadd("H7BRINGUP: pid1 reached, /data mounted\n");

        int have_marker = 0;
        {
            int fd = open_rd(MARKER);
            if (fd >= 0) { have_marker = 1; sys1(SYS_close, fd); }
        }
        if (have_marker) {
            klog("H7BRINGUP: stage2 marker present, skip stage2 (boot-loop guard)\n");
            logadd("H7BRINGUP: marker present -> skip stage2\n");
        } else {
            /* 4. boot-loop guard: create marker BEFORE running stage2. */
            int m = (int)sys6(SYS_openat, AT_FDCWD, (i64)MARKER, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0);
            if (m >= 0) { sys3(SYS_write, m, (i64)"armed\n", 6); sys1(SYS_fsync, m); sys1(SYS_close, m); }
            klog("H7BRINGUP: marker created, stage2 armed\n");

            int s2 = open_rd(STAGE2);
            if (s2 < 0) {
                klog("H7BRINGUP: stage2 missing, fallback only\n");
                logadd("H7BRINGUP: stage2 missing\n");
            } else {
                sys1(SYS_close, s2);
                char *argv[2];
                argv[0] = (char *)STAGE2;
                argv[1] = 0;
                char *envp[3];
                envp[0] = (char *)"PATH=/system/bin:/vendor/bin:/sbin:/bin";
                envp[1] = (char *)"HOME=/";
                envp[2] = 0;
                i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
                if (pid == 0) {
                    exec_file(STAGE2, argv, envp);
                    klog("H7BRINGUP: exec stage2 failed\n");
                    sys1(SYS_exit, 127);
                }
                logadd_hex("H7BRINGUP: stage2 forked pid=", pid);
                if (pid > 0) {
                    i64 status = 0;
                    int waited_ms = 0;
                    for (;;) {
                        i64 w = sys6(SYS_wait4, pid, (i64)&status, WNOHANG, 0, 0, 0);
                        if (w == pid) break;
                        if (w < 0) { logadd_hex("H7BRINGUP: wait4 err=", w); break; }
                        sleep_ms(200);
                        waited_ms += 200;
                        if (waited_ms >= 60000) {
                            logadd("H7BRINGUP: stage2 timeout\n");
                            break;
                        }
                    }
                    logadd_hex("H7BRINGUP: stage2 status=", status);
                }
            }
        }
        logadd("H7BRINGUP: falling back to /aninit (stock Android init)\n");
        logflush("/mnt/data/h7-port-test-store/lead/bringup-0.log");
        klog("H7BRINGUP: log flushed, exec /aninit\n");
        sys3(SYS_umount2, (i64)DATA_MNT, MNT_DETACH, 0);
    } else {
        klog("H7BRINGUP: /data not mountable, no persistent log\n");
    }

    /* 5. safe fallback: stock Android/HarmonyOS-4.3 init (renamed by repack). */
    {
        char *argv[1]; argv[0] = 0;
        char *envp[3];
        envp[0] = (char *)"PATH=/sbin:/system/bin:/system/xbin";
        envp[1] = (char *)"ANDROID_ROOT=/system";
        envp[2] = 0;
        exec_file("/aninit", argv, envp);
    }
    klog("H7BRINGUP: FATAL /aninit exec failed, sleeping\n");
    for (;;) sleep_ms(60000);
}
