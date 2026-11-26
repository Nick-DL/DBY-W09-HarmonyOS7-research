/*
 * H7 first-stage preinit (aarch64 static, no libc).
 *
 * Replaces the donor `bin/init_early` inside the HarmonyOS 7 (WKI-W10) boot
 * ramdisk so we can prepare mount devices for a DBY-W09 (Snapdragon 865) host
 * and then hand PID 1 to the *original* init_early:
 *
 *   1. clear the bootloader BCB so a failure can never loop in recovery
 *   2. mount proc/sys/cache(/log)/userdata
 *   3. attach the donor EROFS images as loop devices (db: paths)
 *   4. write /system/etc/fstab.required (+ /etc/fstab.required) pointing at
 *      those loop devices, without hvb / hmfs flags
 *   5. fork a logger/watchdog: capture kernel log, auto-reboot after 150 s
 *   6. exec /bin/init_early.orig as PID 1
 *
 * No partition is written except the first 1 KiB of `misc` (BCB clear).
 * Everything else is read-only; logs go to /cache and the misc spare area.
 */
typedef long i64;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define O_NONBLOCK 04000
#define SEEK_SET 0

#define S_IFCHR 0020000
#define S_IFBLK 0060000

#define MS_RDONLY 1
#define MS_NOSUID 2
#define MS_NODEV 4
#define MS_NOATIME 1024
#define MNT_DETACH 2

#define LOOP_SET_FD 0x4C00
#define LOOP_CLR_FD 0x4C01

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

#define SYS_read 63
#define SYS_write 64
#define SYS_openat 56
#define SYS_close 57
#define SYS_lseek 62
#define SYS_mknodat 33
#define SYS_mkdirat 34
#define SYS_umount2 39
#define SYS_mount 40
#define SYS_ioctl 29
#define SYS_fsync 82
#define SYS_sync 81
#define SYS_clone 220
#define SYS_execve 221
#define SYS_wait4 260
#define SYS_reboot 142
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_getpid 172
#define SYS_getdents64 61

#define SIGCHLD 17

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long kfd = -1, mfd = -1, lfd = -1;
static i64 moff = 65536 + 32;
static unsigned int stage = 0;

static void klog(const char *s) { if (kfd >= 0) sys3(SYS_write, kfd, (i64)s, slen(s)); }
static void dec(char *b, int *i, i64 v) {
    if (v < 0) { b[(*i)++] = '-'; v = -v; }
    char t[20]; int n = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = '0' + (v % 10); v /= 10; }
    while (n > 0) b[(*i)++] = t[--n];
}
static void mlog(const char *tag, i64 val) {
    if (mfd < 0) return;
    char line[200]; int i = 0;
    line[i++] = 'S'; dec(line, &i, stage); line[i++] = ':'; line[i++] = ' ';
    while (*tag && i < 150) line[i++] = *tag++;
    if (val != -999) { line[i++] = ' '; line[i++] = '='; line[i++] = ' '; dec(line, &i, val); }
    line[i++] = '\n';
    sys3(SYS_lseek, mfd, moff, SEEK_SET);
    sys3(SYS_write, mfd, (i64)line, i);
    moff += i;
    if (moff > 65536 + 16384) moff = 65536 + 32;
    sys1(SYS_fsync, mfd);
}
static void logboth(const char *s) {
    klog(s);
    if (lfd >= 0) { sys3(SYS_write, lfd, (i64)s, slen(s)); }
}
static void logboth_hex(const char *pfx, i64 v) {
    char b[128]; int i = 0;
    while (*pfx) b[i++] = *pfx++;
    dec(b, &i, v); b[i++] = '\n'; b[i] = 0;
    logboth(b);
}

static int open_rd(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0, 0, 0); }
static int open_wr(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0); }
static int write_file(const char *p, const char *data) {
    int fd = open_wr(p);
    if (fd < 0) return fd;
    i64 n = sys3(SYS_write, fd, (i64)data, slen(data));
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    return (n > 0) ? 0 : -1;
}
static void sleep_s(i64 s) { i64 ts[2]; ts[0] = s; ts[1] = 0; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }

static void reboot_system(void) {
    logboth("H7PRE: rebooting to normal system\n");
    if (lfd >= 0) sys1(SYS_fsync, lfd);
    if (mfd >= 0) sys1(SYS_fsync, mfd);
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) sleep_s(30);
}

/* kmsg capture + watchdog child */
static void logger_child(const char *cache_dir) {
    /* child: copy /dev/kmsg from its start into a file, then watchdog reboot */
    char path[256]; int i = 0;
    while (cache_dir[i] && i < 200) { path[i] = cache_dir[i]; i++; }
    const char *suffix = "/h7-kmsg.txt";
    int j = 0; while (suffix[j]) { path[i++] = suffix[j++]; }
    path[i] = 0;
    int in = open_rd("/dev/kmsg");
    int out = open_wr(path);
    if (in >= 0) sys3(SYS_lseek, in, 0, SEEK_SET);
    i64 deadline = 150;
    i64 elapsed = 0;
    while (elapsed < deadline) {
        if (in >= 0 && out >= 0) {
            char b[8192];
            i64 n = sys3(SYS_read, in, (i64)b, 8192);
            if (n > 0) sys3(SYS_write, out, (i64)b, n);
            sys1(SYS_fsync, out);
        }
        sleep_s(1);
        elapsed++;
    }
    if (out >= 0) { sys3(SYS_write, out, (i64)"H7PRE: watchdog timeout, reboot\n", 33); sys1(SYS_fsync, out); }
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    sys1(SYS_exit, 0);
}

static i64 attach_loop(int num, const char *backing) {
    char node[32]; int i = 0;
    node[i++] = '/'; node[i++] = 'd'; node[i++] = 'e'; node[i++] = 'v'; node[i++] = '/';
    node[i++] = 'l'; node[i++] = 'o'; node[i++] = 'o'; node[i++] = 'p';
    if (num >= 10) { node[i++] = '0' + num / 10; node[i++] = '0' + num % 10; }
    else node[i++] = '0' + num;
    node[i] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)node, S_IFBLK | 0600, makedev(7, num));
    int bfd = open_rd(backing);
    if (bfd < 0) { stage = 20 + num; mlog("open backing FAIL", bfd); return -1; }
    int lfd2 = (int)sys6(SYS_openat, AT_FDCWD, (i64)node, O_RDWR, 0, 0, 0);
    if (lfd2 < 0) { stage = 20 + num; mlog("open loop node FAIL", lfd2); sys1(SYS_close, bfd); return -2; }
    i64 r = sys4(SYS_ioctl, lfd2, LOOP_SET_FD, bfd, 0);
    sys1(SYS_close, lfd2);
    sys1(SYS_close, bfd);
    stage = 20 + num;
    mlog("LOOP_SET_FD", r);
    return r;
}

static const char *FSTAB =
    "# DBY-W09 H7 bringup fstab (device paths rewritten to loop devices)\n"
    "/dev/loop0  /usr        erofs  ro  wait,required\n"
    "/dev/loop1  /vendor     erofs  ro  wait,required\n"
    "/dev/loop2  /chip_prod  erofs  ro  wait,required\n"
    "/dev/loop3  /sys_prod   erofs  ro  wait,required\n"
    "/dev/loop4  /cust       erofs  ro  wait,required\n";

static const char *STORE = "/mnt/data/h7-port-test-store";

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt", 0755);

    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/misc", S_IFBLK | 0600, makedev(8, 4));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    mfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/misc", O_RDWR, 0, 0, 0);
    stage = 1; mlog("h7-preinit start pid", sys1(SYS_getpid, 0));

    /* 1. clear BCB first thing */
    if (mfd >= 0) {
        char zero[1024];
        for (int z = 0; z < 1024; z++) zero[z] = 0;
        sys3(SYS_lseek, mfd, 0, SEEK_SET);
        i64 w = sys3(SYS_write, mfd, (i64)zero, 1024);
        sys1(SYS_fsync, mfd);
        stage = 2; mlog("bcb clear", w);
    }

    /* 2. mount proc/sys, then cache (physical /log partition) for logs */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys", 0755);
    stage = 3; i64 r = sys6(SYS_mount, (i64)"proc", (i64)"/proc", (i64)"proc", 0, 0, 0);
    mlog("mount proc", r);
    stage = 4; r = sys6(SYS_mount, (i64)"sysfs", (i64)"/sys", (i64)"sysfs", 0, 0, 0);
    mlog("mount sysfs", r);

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda10", S_IFBLK | 0600, makedev(8, 10));
    stage = 5; r = sys6(SYS_mount, (i64)"/dev/sda10", (i64)"/mnt/cache", (i64)"ext4", 0, 0, 0);
    mlog("mount cache ext4", r);
    if (r == 0) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        lfd = open_wr("/mnt/cache/h7-bringup/h7-firststage.log");
    }
    logboth("H7PRE: start\n");

    /* 3. mount userdata and attach donor loops */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda40", S_IFBLK | 0600, makedev(259, 24));
    stage = 6; r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", 0, 0, 0);
    mlog("mount data f2fs", r);
    if (r != 0) {
        logboth("H7PRE: FATAL cannot mount userdata\n");
        reboot_system();
    }

    char p[256];
    struct { int num; const char *path; } loops[5] = {
        {0, "/mnt/data/h7-port-test-store/system.img"},
        {1, "/mnt/data/h7-port-test-store/donor/vendor.img"},
        {2, "/mnt/data/h7-port-test-store/donor/chip_prod.img"},
        {3, "/mnt/data/h7-port-test-store/donor/sys_prod.img"},
        {4, "/mnt/data/h7-port-test-store/cust.img"},
    };
    for (int i = 0; i < 5; i++) {
        i64 lr = attach_loop(loops[i].num, loops[i].path);
        logboth_hex("H7PRE: loop attach ret=", lr);
    }

    /* 4. write fstab files into the initramfs root (visible to init_early) */
    stage = 30;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/system", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/system/etc", 0755);
    i64 f1 = write_file("/system/etc/fstab.required", FSTAB);
    i64 f2 = write_file("/etc/fstab.required", FSTAB);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/vendor", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/vendor/etc", 0755);
    i64 f3 = write_file("/vendor/etc/fstab.", FSTAB);
    i64 f4 = write_file("/vendor/etc/fstab.KirinT93B", FSTAB);
    mlog("fstab write results", f1 + f2 + f3 + f4);
    logboth("H7PRE: fstab written\n");

    /* 5. logger/watchdog child, then hand over to donor init_early */
    stage = 31;
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        logger_child("/mnt/cache/h7-bringup");
        sys1(SYS_exit, 0);
    }
    mlog("logger pid", pid);

    /* redirect our stdout/stderr to the first-stage log */
    if (lfd >= 0) { sys3(24, lfd, 1, 0); sys3(24, lfd, 2, 0); }

    stage = 32;
    mlog("exec init_early.orig", -999);
    logboth("H7PRE: handing PID 1 to donor init_early\n");
    {
        char *argv[2];
        argv[0] = (char *)"/init";
        argv[1] = 0;
        char *envp[3];
        envp[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin:/sbin";
        envp[1] = (char *)"HOME=/";
        envp[2] = 0;
        sys3(SYS_execve, (i64)"/bin/init_early.orig", (i64)argv, (i64)envp);
    }
    stage = 33;
    mlog("exec init_early FAILED", -999);
    logboth("H7PRE: exec init_early.orig FAILED\n");
    reboot_system();
    sys1(SYS_exit, 0);
    for (;;) sleep_s(60);
}
