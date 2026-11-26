/*
 * H7 recovery bringup preinit v1: diagnostics as PID 1 in recovery mode.
 * aarch64 static, no libc.
 *
 * Everything is read-only on hardware partitions. Results are written to
 * /mnt/cache/h7-bringup/diag.txt (ext4 cache, survives reboot) and, if
 * writable, /data/h7-bringup/diag.txt. Then the device reboots back to the
 * normal system so normal boot is never endangered.
 *
 * This binary lives on /data and can be replaced from Android without
 * re-flashing the recovery image (the ramdisk shim execs it as PID 1).
 */
typedef long i64;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define O_APPEND 02000
#define O_DIRECTORY 040000

#define S_IFCHR 0020000
#define S_IFBLK 0060000
#define S_IFREG 0100000
#define S_IFDIR 0040000

#define MS_RDONLY 1
#define MS_NOSUID 2
#define MS_NODEV 4
#define MS_NOEXEC 8
#define MS_NOATIME 1024
#define MNT_DETACH 2

#define LINUX_REBOOT_MAGIC1 0xfee1deadUL
#define LINUX_REBOOT_MAGIC2 672274793UL
#define LINUX_REBOOT_CMD_RESTART 0x01234567UL

#define LOOP_SET_FD 0x4C00
#define LOOP_CLR_FD 0x4C01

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
static inline i64 sys4(long n, i64 a, i64 b, i64 c, i64 d) { return sys6(n, a, b, c, d, 0, 0); }
static inline i64 sys3(long n, i64 a, i64 b, i64 c) { return sys6(n, a, b, c, 0, 0, 0); }
static inline i64 sys1(long n, i64 a) { return sys6(n, a, 0, 0, 0, 0, 0); }

#define SYS_read 63
#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_mknodat 33
#define SYS_mkdirat 34
#define SYS_umount2 39
#define SYS_mount 40
#define SYS_ioctl 29
#define SYS_fsync 82
#define SYS_sync 81
#define SYS_nanosleep 101
#define SYS_clone 220
#define SYS_exit 93
#define SYS_reboot 142
#define SYS_getpid 172
#define SYS_getdents64 61
#define SYS_lseek 62

#define SIGCHLD 17

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long lfd = -1;      /* persistent log file */
static int logfail = 0;

static void out(const char *s) {
    i64 n = slen(s);
    if (lfd >= 0) sys3(SYS_write, lfd, (i64)s, n);
}
static void out_hex(const char *pfx, i64 v) {
    char b[128]; int i = 0;
    while (*pfx) b[i++] = *pfx++;
    char t[20]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { int d = v & 0xf; t[n++] = d < 10 ? '0' + d : 'a' + d - 10; v >>= 4; }
    b[i++] = '0'; b[i++] = 'x';
    char q[20]; int k = 0; while (n) q[k++] = t[--n];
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
    char q[24]; int k = 0; while (n) q[k++] = b[--n];
    q[k] = 0; out(q); out("\n");
}
static int open_rd(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0, 0, 0); }
static int open_wr(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0); }
static int open_dir(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY | O_DIRECTORY, 0, 0, 0); }

static void cat(const char *path, int maxlen) {
    int fd = open_rd(path);
    if (fd < 0) { out("  <open failed> "); out(path); out("\n"); return; }
    char b[513]; int total = 0;
    for (;;) {
        i64 n = sys3(SYS_read, fd, (i64)b, 512);
        if (n <= 0) break;
        b[n] = 0;
        for (i64 i = 0; i < n; i++) {
            char c = b[i];
            if (c == '\n') out("|");
            else if (c != '\r') { char s[2] = {c, 0}; out(s); }
        }
        total += (int)n;
        if (total > maxlen) break;
    }
    sys1(SYS_close, fd);
    out("\n");
}

static void listdir(const char *path, const char *tag) {
    int fd = open_dir(path);
    if (fd < 0) { out("DIR "); out(tag); out(": open failed\n"); return; }
    char b[8192];
    for (;;) {
        i64 n = sys3(SYS_getdents64, fd, (i64)b, 8192);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = *(unsigned short *)(b + off + 16);
            unsigned char dtype = *(unsigned char *)(b + off + 18);
            char *name = b + off + 19;
            if (name[0] != '.') {
                out("  "); out(tag); out("/"); out(name); out(dtype == 4 ? " <dir>\n" : "\n");
            }
            off += reclen;
        }
    }
    sys1(SYS_close, fd);
}

static void sleep_s(i64 s) {
    i64 ts[2]; ts[0] = s; ts[1] = 0;
    sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0);
}

/* Dump the kernel ring buffer (from the start) into a file. This preserves the
 * recovery boot's kernel messages for post-mortem after we reboot to Android. */
static void dump_kmsg(const char *path) {
    int in = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_RDONLY | 04000 /*O_NONBLOCK*/, 0, 0, 0);
    int ofd = open_wr(path);
    if (in < 0 || ofd < 0) {
        out("kmsg dump: open failed\n");
        if (in >= 0) sys1(SYS_close, in);
        if (ofd >= 0) sys1(SYS_close, ofd);
        return;
    }
    char b[8192];
    i64 total = 0;
    for (;;) {
        i64 n = sys3(SYS_read, in, (i64)b, 8192);
        if (n <= 0) break;
        sys3(SYS_write, ofd, (i64)b, n);
        total += n;
        if (total > 1024 * 1024) break;
    }
    sys1(SYS_fsync, ofd);
    sys1(SYS_close, ofd);
    sys1(SYS_close, in);
}

static void reboot_system(void) {
    out("H7DIAG: rebooting to normal system\n");
    if (lfd >= 0) sys1(SYS_fsync, lfd);
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) sleep_s(30);
}

/* watchdog: force reboot after timeout so a hung mount cannot strand recovery */
static void start_watchdog(i64 seconds) {
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        sleep_s(seconds);
        i64 l = (i64)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
        if (l >= 0) sys3(SYS_write, l, (i64)"<3>H7DIAG: watchdog timeout, forcing reboot\n", 45);
        sys1(SYS_sync, 0);
        sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
        sys1(SYS_exit, 0);
    }
}

static int mount_or_log(const char *src, const char *tgt, const char *fstype,
                        unsigned long flags, const char *data, const char *tag) {
    i64 r = sys6(SYS_mount, (i64)src, (i64)tgt, (i64)fstype, (i64)flags, (i64)data, 0);
    out("MOUNT "); out(tag); out(" = "); out_dec("", r);
    return r == 0;
}

void _start(void) {
    /* console fds for any stray output */
    {
        long c = (long)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_RDWR, 0, 0, 0);
        if (c >= 0) { sys3(24, c, 0, 0); sys3(24, c, 1, 0); sys3(24, c, 2, 0); }
    }
    start_watchdog(150);

    /* mount cache (ext4, sda10 = 8:10) for persistent logs */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda10", S_IFBLK | 0600, makedev(8, 10));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda12", S_IFBLK | 0600, makedev(8, 12));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache", 0755);
    int cache_ok = mount_or_log("/dev/sda10", "/mnt/cache", "ext4", MS_NOSUID | MS_NODEV, "", "cache");
    if (!cache_ok) cache_ok = mount_or_log("/dev/sda10", "/mnt/cache", "ext4", MS_RDONLY, "", "cache-ro");
    if (cache_ok) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        lfd = open_wr("/mnt/cache/h7-bringup/diag.txt");
    }

    out("=== H7 recovery diag v1 ===\n");
    out_dec("pid=", sys1(SYS_getpid, 0));

    if (cache_ok) dump_kmsg("/mnt/cache/h7-bringup/kmsg-recovery.txt");

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
    mount_or_log("proc", "/proc", "proc", MS_NOSUID | MS_NODEV | MS_NOEXEC, "", "proc");
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys", 0755);
    mount_or_log("sysfs", "/sys", "sysfs", MS_NOSUID | MS_NODEV | MS_NOEXEC, "", "sysfs");

    out("\n== /proc/version ==\n"); cat("/proc/version", 1024);
    out("== /proc/cmdline ==\n"); cat("/proc/cmdline", 4096);
    out("== /proc/filesystems ==\n"); cat("/proc/filesystems", 4096);
    out("== /proc/devices ==\n"); cat("/proc/devices", 4096);
    out("== block devices ==\n"); cat("/proc/partitions", 4096);

    /* staged files on userdata (mounted by the ramdisk shim) */
    out("\n== userdata staging ==\n");
    listdir("/mnt/data", "data");
    listdir("/mnt/data/h7-port-test-store", "store");
    listdir("/mnt/data/h7-bringup", "bringup");

    /* donor EROFS image readable? */
    out("\n== donor system.img ==\n");
    {
        int fd = open_rd("/mnt/data/h7-port-test-store/system.img");
        out_dec("open=", fd);
        if (fd >= 0) {
            unsigned char b[4096];
            i64 n = sys3(SYS_read, fd, (i64)b, 4096);
            out_dec("read=", n);
            if (n >= 1028) {
                unsigned int m = (unsigned)b[1024] | ((unsigned)b[1025] << 8) |
                                 ((unsigned)b[1026] << 16) | ((unsigned)b[1027] << 24);
                out_hex("erofs magic@1024=", (i64)m);
            }
            sys1(SYS_close, fd);
        }
    }

    /* loop attach + read-only EROFS mount of the donor system */
    out("\n== loop + erofs mount test (read-only) ==\n");
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/h7sys", 0755);
        sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/loop0", S_IFBLK | 0600, makedev(7, 0));
        int backing = open_rd("/mnt/data/h7-port-test-store/system.img");
        int loop = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/loop0", O_RDWR, 0, 0, 0);
        out_dec("backing fd=", backing);
        out_dec("loop fd=", loop);
        if (backing >= 0 && loop >= 0) {
            i64 r = sys4(SYS_ioctl, loop, LOOP_SET_FD, backing, 0);
            out_hex("LOOP_SET_FD=", r);
            sys1(SYS_close, loop);
            if (r == 0) {
                cat("/sys/class/block/loop0/dev", 256);
                cat("/sys/class/block/loop0/size", 256);
                int m = mount_or_log("/dev/loop0", "/mnt/h7sys", "erofs", MS_RDONLY, "", "erofs");
                if (m) {
                    listdir("/mnt/h7sys", "h7sys");
                    {
                        int f1 = open_rd("/mnt/h7sys/system/bin/init");
                        int f2 = open_rd("/mnt/h7sys/init");
                        out_dec("open /system/bin/init=", f1);
                        out_dec("open /init=", f2);
                        if (f1 >= 0) sys1(SYS_close, f1);
                        if (f2 >= 0) sys1(SYS_close, f2);
                    }
                    sys3(SYS_umount2, (i64)"/mnt/h7sys", MNT_DETACH, 0);
                }
                loop = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/loop0", O_RDONLY, 0, 0, 0);
                if (loop >= 0) { sys4(SYS_ioctl, loop, LOOP_CLR_FD, 0, 0); sys1(SYS_close, loop); }
            }
            sys1(SYS_close, backing);
        }
    }

    /* copy the same log to userdata too, if writable */
    {
        if (lfd >= 0) sys1(SYS_fsync, lfd);
        out("\n=== diag complete ===\n");
        if (lfd >= 0) { sys1(SYS_fsync, lfd); }
        int dst = open_wr("/mnt/data/h7-bringup/diag.txt");
        if (dst >= 0) {
            int src = open_rd("/mnt/cache/h7-bringup/diag.txt");
            if (src >= 0) {
                char b[4096]; i64 n;
                while ((n = sys3(SYS_read, src, (i64)b, 4096)) > 0) sys3(SYS_write, dst, (i64)b, n);
                sys1(SYS_close, src);
            }
            sys1(SYS_fsync, dst);
            sys1(SYS_close, dst);
        }
    }

    reboot_system();
    sys1(SYS_exit, 0);
    for (;;) sleep_s(60);
}
