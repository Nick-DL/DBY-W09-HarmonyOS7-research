/*
 * H7 recovery bringup shim v2 (aarch64 static, no libc).
 *
 * Fixes the v1 boot loop: v1 rebooted without clearing the bootloader control
 * block (BCB) in `misc`, so the bootloader kept selecting recovery. v2:
 *   1. writes a boot counter + stage log into the unused area of the misc
 *      partition (offset 64 KiB) so diagnostics survive even if mounts fail;
 *   2. clears the BCB (first 1 KiB of misc) as its very first write, so a
 *      reboot can never re-enter recovery in a loop;
 *   3. then mounts userdata and execs /data/h7-bringup/preinit as PID 1
 *      (the iterable part), else reboots to the normal system.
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
#define MS_NOATIME 1024
#define MNT_DETACH 2

#define LINUX_REBOOT_MAGIC1 0xfee1deadUL
#define LINUX_REBOOT_MAGIC2 672274793UL
#define LINUX_REBOOT_CMD_RESTART 0x01234567UL

#define SEEK_SET 0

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
#define SYS_read 63
#define SYS_openat 56
#define SYS_close 57
#define SYS_lseek 62
#define SYS_mknodat 33
#define SYS_mkdirat 34
#define SYS_mount 40
#define SYS_fsync 82
#define SYS_sync 81
#define SYS_reboot 142
#define SYS_execve 221
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_getpid 172

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long kfd = -1;
static long mfd = -1;
static i64 moff = 65536 + 32;   /* stage log area in misc */
static unsigned int stage = 0;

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
static void put_hex(char *b, int *i, i64 v) {
    char t[18]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { int d = v & 0xf; t[n++] = d < 10 ? '0' + d : 'a' + d - 10; v >>= 4; }
    b[(*i)++] = '0'; b[(*i)++] = 'x';
    while (n > 0) b[(*i)++] = t[--n];
}
/* log a stage line into the misc partition; stage stored in first 4 bytes of
 * the 64 KiB area, append-only text after offset 65568. */
static void mlog(const char *tag, i64 val) {
    if (mfd < 0) return;
    i64 boot = 0;
    char rb[4];
    sys3(SYS_lseek, mfd, 65536, SEEK_SET);
    if (sys3(SYS_read, mfd, (i64)rb, 4) == 4) {
        unsigned int v = (unsigned char)rb[0] | ((unsigned char)rb[1] << 8) |
                         ((unsigned char)rb[2] << 16) | ((unsigned char)rb[3] << 24);
        boot = v;
    }
    char line[160]; int i = 0;
    line[i++] = 'B'; line[i++] = 'O'; line[i++] = 'O'; line[i++] = 'T'; line[i++] = ' ';
    if (boot == 0) { line[i++] = '0'; }
    else { char t[12]; int n = 0; while (boot > 0) { t[n++] = '0' + (boot % 10); boot /= 10; } while (n > 0) line[i++] = t[--n]; }
    line[i++] = ' '; line[i++] = 'S'; line[i++] = 'T'; line[i++] = ' ';
    { char t[12]; int n = 0; if (stage == 0) t[n++] = '0'; while (stage > 0) { t[n++] = '0' + (stage % 10); stage /= 10; } while (n > 0) line[i++] = t[--n]; }
    line[i++] = ' '; line[i++] = ':'; line[i++] = ' ';
    while (*tag && i < 120) line[i++] = *tag++;
    if (val != -1) { line[i++] = ' '; line[i++] = '='; put_hex(line, &i, val); }
    line[i++] = '\n';
    sys3(SYS_lseek, mfd, moff, SEEK_SET);
    sys3(SYS_write, mfd, (i64)line, i);
    moff += i;
    if (moff > 65536 + 8192) moff = 65536 + 32;
    /* update stage marker */
    char sb[4];
    sb[0] = stage & 0xff; sb[1] = (stage >> 8) & 0xff; sb[2] = (stage >> 16) & 0xff; sb[3] = (stage >> 24) & 0xff;
    sys3(SYS_lseek, mfd, 65536, SEEK_SET);
    sys3(SYS_write, mfd, (i64)sb, 4);
    sys1(SYS_fsync, mfd);
}

static void reboot_system(void) {
    klog("H7REC2: rebooting to normal system\n");
    if (mfd >= 0) sys1(SYS_fsync, mfd);
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) { i64 ts[2] = {30, 0}; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
}

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt", 0755);

    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    {
        long c = (long)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_RDWR, 0, 0, 0);
        if (c >= 0) { sys3(24, c, 0, 0); sys3(24, c, 1, 0); sys3(24, c, 2, 0); }
    }

    /* misc: LUN0 partition 4 -> 8:4 */
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/misc", S_IFBLK | 0600, makedev(8, 4));
    mfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/misc", O_RDWR, 0, 0, 0);
    stage = 1;
    mlog("shim-v2-start", sys1(SYS_getpid, 0));

    /* 2. clear the bootloader control block FIRST so we can never loop */
    if (mfd >= 0) {
        char zero[1024];
        for (int i = 0; i < 1024; i++) zero[i] = 0;
        sys3(SYS_lseek, mfd, 0, SEEK_SET);
        i64 w = sys3(SYS_write, mfd, (i64)zero, 1024);
        sys1(SYS_fsync, mfd);
        stage = 2;
        mlog("bcb-cleared-bytes", w);
    } else {
        stage = 2;
        mlog("misc-open-FAILED", -1);
    }

    /* 3. userdata: LUN0 partition 40 -> major 259 minor 24 */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda40", S_IFBLK | 0600, makedev(259, 24));
    stage = 3;
    i64 r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", MS_NOATIME, (i64)"noatime,nodiscard", 0);
    mlog("mount-data-rw", r);
    if (r != 0) {
        r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", MS_RDONLY | MS_NOATIME, (i64)"noatime,nodiscard", 0);
        stage = 4;
        mlog("mount-data-ro", r);
    }
    if (r != 0) {
        klog("H7REC2: cannot mount userdata, rebooting\n");
        stage = 5;
        mlog("data-mount-FAILED-reboot", -1);
        reboot_system();
    }

    {
        long fd = (long)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/data/h7-bringup/preinit", O_RDONLY, 0, 0, 0);
        stage = 6;
        mlog("open-preinit", fd);
        if (fd < 0) {
            klog("H7REC2: preinit missing, rebooting\n");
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
        stage = 7;
        mlog("exec-preinit", -1);
        klog("H7REC2: exec preinit as PID 1\n");
        sys3(SYS_execve, (i64)"/mnt/data/h7-bringup/preinit", (i64)argv, (i64)envp);
        stage = 8;
        mlog("exec-preinit-FAILED", -1);
    }
    reboot_system();
    sys1(SYS_exit, 0);
    for (;;) { i64 ts[2] = {60, 0}; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
}
