/*
 * H7 recovery bringup: minimal /init shim for a custom recovery_ramdisk.
 * aarch64 static, no libc.
 *
 * The recovery partition/initrd are separate from normal boot, so a failure
 * here cannot prevent the normal Android/HarmonyOS-4.3 system from booting.
 *
 * Responsibilities (deliberately tiny and stable):
 *   1. create console/kmsg nodes and start kernel logging
 *   2. mknod the userdata block device and mount it at /mnt/data
 *   3. exec /mnt/data/h7-bringup/preinit as PID 1 (iteration happens there,
 *      updatable from Android via adb push without re-flashing)
 *   4. if anything fails: log and reboot back to the normal system
 */
typedef long i64;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define O_APPEND 02000

#define S_IFCHR 0020000
#define S_IFBLK 0060000
#define S_IFREG 0100000

#define MS_RDONLY 1
#define MS_NOSUID 2
#define MS_NODEV 4
#define MS_NOATIME 1024
#define MS_RDONLY2 1

#define LINUX_REBOOT_MAGIC1 0xfee1deadUL
#define LINUX_REBOOT_MAGIC2 672274793UL
#define LINUX_REBOOT_CMD_RESTART 0x01234567UL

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

#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_mknodat 33
#define SYS_mkdirat 34
#define SYS_mount 40
#define SYS_reboot 142
#define SYS_sync 81
#define SYS_execve 221
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_getpid 172

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long kfd = -1;
static void klog(const char *s) {
    if (kfd >= 0) sys3(SYS_write, kfd, (i64)s, slen(s));
}
static void klog_hex(const char *pfx, i64 v) {
    char b[96]; int i = 0;
    while (*pfx) b[i++] = *pfx++;
    char t[18]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { int d = v & 0xf; t[n++] = d < 10 ? '0' + d : 'a' + d - 10; v >>= 4; }
    while (n > 0) b[i++] = t[--n];
    b[i++] = '\n'; b[i] = 0;
    klog(b);
}

static void reboot_system(void) {
    klog("H7REC: rebooting to normal system\n");
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) { i64 ts[2] = {30, 0}; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
}

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/tmp", 0777);

    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    {
        long c = (long)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_RDWR, 0, 0, 0);
        if (c >= 0) { sys3(24, c, 0, 0); sys3(24, c, 1, 0); sys3(24, c, 2, 0); }
    }

    klog("H7REC: recovery shim pid=");
    klog_hex("", sys1(SYS_getpid, 0));

    /* userdata: LUN0 partition 40 -> major 259 minor 24 (no devtmpfs on stock kernel) */
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda40", S_IFBLK | 0600, makedev(259, 24));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/block", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/block/sda40", S_IFBLK | 0600, makedev(259, 24));

    i64 r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", MS_NOATIME, (i64)"noatime,nodiscard", 0);
    klog_hex("H7REC: mount /data rw ret=", r);
    if (r != 0) {
        r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", MS_RDONLY | MS_NOATIME, (i64)"noatime,nodiscard", 0);
        klog_hex("H7REC: mount /data ro ret=", r);
    }
    if (r != 0) {
        klog("H7REC: FATAL cannot mount userdata\n");
        reboot_system();
    }

    {
        long fd = (long)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/data/h7-bringup/preinit", O_RDONLY, 0, 0, 0);
        if (fd < 0) {
            klog("H7REC: preinit missing, reboot to system\n");
            reboot_system();
        }
        sys1(SYS_close, fd);
    }
    {
        char *argv[2];
        argv[0] = (char *)"/mnt/data/h7-bringup/preinit";
        argv[1] = 0;
        char *envp[4];
        envp[0] = (char *)"PATH=/system/bin:/vendor/bin:/sbin:/bin";
        envp[1] = (char *)"HOME=/";
        envp[2] = (char *)"H7_RECOVERY=1";
        envp[3] = 0;
        klog("H7REC: exec preinit as PID 1\n");
        sys3(SYS_execve, (i64)"/mnt/data/h7-bringup/preinit", (i64)argv, (i64)envp);
        klog("H7REC: exec preinit failed\n");
    }
    reboot_system();
}
