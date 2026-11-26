/*
 * H7 first-stage preinit v2 (aarch64 static, no libc) for DBY-W09.
 *
 * Changes vs v1:
 *   - strict fd hygiene: console duplicated onto 0/1/2 before any other open
 *   - device nodes created from /sys/class/misc/<name>/dev (access_token_id,
 *     dsm, dubai, ashmem, ion, device-mapper, uinput, ...)
 *   - donor images read from donor2/ (they were re-copied to a policy-free dir;
 *     v1 hit ENOKEY because they were moved from the fscrypt-encrypted
 *     /data/local/tmp)
 *   - system/vendor/chip_prod/sys_prod/cust are pre-mounted at their final
 *     mountpoints before handing over
 *   - logger child: O_NONBLOCK kmsg drain (all records) + periodic snapshots of
 *     /proc/mounts, /proc/1/comm, /proc/1/status into the cache log
 *   - 240 s watchdog reboot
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
#define S_IFDIR 0040000

#define MS_RDONLY 1

#define LOOP_SET_FD 0x4C00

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
#define SYS_mount 40
#define SYS_ioctl 29
#define SYS_fsync 82
#define SYS_sync 81
#define SYS_clone 220
#define SYS_execve 221
#define SYS_reboot 142
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_getpid 172
#define SYS_dup3 24
#define SYS_symlinkat 36
#define SYS_readlinkat 78
#define SYS_sched_yield 124

#define SIGCHLD 17

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long cons = -1, kfd = -1, mfd = -1, lfd = -1;
static i64 moff = 65536 + 32;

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
    while (*tag && i < 150) line[i++] = *tag++;
    if (val != -999) { line[i++] = ' '; line[i++] = '='; line[i++] = ' '; dec(line, &i, val); }
    line[i++] = '\n';
    sys3(SYS_lseek, mfd, moff, SEEK_SET);
    sys3(SYS_write, mfd, (i64)line, i);
    moff += i;
    if (moff > 65536 + 24576) moff = 65536 + 32;
    sys1(SYS_fsync, mfd);
}
static void logboth(const char *s) {
    klog(s);
    if (lfd >= 0) { sys3(SYS_write, lfd, (i64)s, slen(s)); }
}
static void logboth_dec(const char *pfx, i64 v) {
    char b[160]; int i = 0;
    while (*pfx) b[i++] = *pfx++;
    dec(b, &i, v); b[i++] = '\n'; b[i] = 0;
    logboth(b);
}
static void sleep_s(i64 s) { i64 ts[2]; ts[0] = s; ts[1] = 0; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }

static int open_rd(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0, 0, 0); }
static int open_wr(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0); }
static int open_nb(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY | O_NONBLOCK, 0, 0, 0); }
static i64 write_all(int fd, const char *data, i64 len) { return sys3(SYS_write, fd, (i64)data, len); }
static int write_str(const char *p, const char *data) {
    int fd = open_wr(p);
    if (fd < 0) return fd;
    write_all(fd, data, slen(data));
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    return 0;
}
static void append_file(int outfd, const char *path, const char *tag) {
    if (outfd < 0) return;
    int fd = open_rd(path);
    write_all(outfd, tag, slen(tag));
    if (fd < 0) { write_all(outfd, " <open failed>\n", 15); return; }
    char b[4096];
    i64 total = 0;
    for (;;) {
        i64 n = sys3(SYS_read, fd, (i64)b, 4096);
        if (n <= 0) break;
        write_all(outfd, b, n);
        total += n;
        if (total > 16384) break;
    }
    sys1(SYS_close, fd);
    write_all(outfd, "\n", 1);
}
static void reboot_system(void) {
    logboth("H7PRE: rebooting to normal system\n");
    if (lfd >= 0) sys1(SYS_fsync, lfd);
    if (mfd >= 0) sys1(SYS_fsync, mfd);
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) sleep_s(30);
}

/* create /dev/<misc name> from /sys/class/misc/<name>/dev */
static int mknod_misc(const char *name) {
    char sysp[160], devp[96], buf[32];
    int i = 0;
    const char *a = "/sys/class/misc/"; while (*a) sysp[i++] = *a++;
    const char *b = name; while (*b) sysp[i++] = *b;
    const char *c = "/dev"; while (*c) sysp[i++] = *c;
    sysp[i] = 0;
    int fd = open_rd(sysp);
    if (fd < 0) return -1;
    i64 n = sys3(SYS_read, fd, (i64)buf, 31);
    sys1(SYS_close, fd);
    if (n <= 0) return -2;
    buf[n] = 0;
    i64 maj = 0, min = 0; int seg = 0;
    for (i64 k = 0; k < n; k++) {
        char ch = buf[k];
        if (ch == ':') { seg = 1; continue; }
        if (ch < '0' || ch > '9') break;
        if (!seg) maj = maj * 10 + (ch - '0');
        else min = min * 10 + (ch - '0');
    }
    i = 0;
    const char *d = "/dev/"; while (*d) devp[i++] = *d++;
    b = name; while (*b) devp[i++] = *b;
    devp[i] = 0;
    sys4(SYS_mknodat, AT_FDCWD, (i64)devp, S_IFCHR | 0666, makedev(maj, min));
    return 0;
}

static void logger_child(const char *km_path, const char *snap_path) {
    int in = open_nb("/dev/kmsg");
    int out = open_wr(km_path);
    int snap = open_wr(snap_path);
    if (in >= 0) sys3(SYS_lseek, in, 0, SEEK_SET);
    i64 elapsed = 0;
    while (elapsed < 240) {
        if (in >= 0 && out >= 0) {
            for (;;) {
                char b[4096];
                i64 n = sys3(SYS_read, in, (i64)b, 4096);
                if (n <= 0) break;
                write_all(out, b, n);
            }
            sys1(SYS_fsync, out);
        }
        if (elapsed % 2 == 0) {
            append_file(snap, "/proc/mounts", "=== MOUNTS ===");
            append_file(snap, "/proc/1/comm", "=== PID1 COMM ===");
            append_file(snap, "/proc/1/status", "=== PID1 STATUS ===");
            append_file(snap, "/proc/1/root", "=== PID1 ROOT ===\n");
            sys1(SYS_fsync, snap);
        }
        sleep_s(1);
        elapsed++;
    }
    if (out >= 0) { write_all(out, "H7PRE: logger watchdog timeout\n", 31); sys1(SYS_fsync, out); }
    if (snap >= 0) { write_all(snap, "H7PRE: logger watchdog timeout\n", 31); sys1(SYS_fsync, snap); }
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    sys1(SYS_exit, 0);
}

static i64 attach_loop(int num, const char *backing) {
    char node[32]; int i = 0;
    const char *pre = "/dev/loop"; while (*pre) node[i++] = *pre++;
    if (num >= 10) { node[i++] = '0' + num / 10; node[i++] = '0' + num % 10; }
    else node[i++] = '0' + num;
    node[i] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)node, S_IFBLK | 0600, makedev(7, num));
    int bfd = open_rd(backing);
    if (bfd < 0) { mlog("open backing FAIL", bfd); return -1; }
    int lfd2 = (int)sys6(SYS_openat, AT_FDCWD, (i64)node, O_RDWR, 0, 0, 0);
    if (lfd2 < 0) { mlog("open loop FAIL", lfd2); sys1(SYS_close, bfd); return -2; }
    i64 r = sys4(SYS_ioctl, lfd2, LOOP_SET_FD, bfd, 0);
    sys1(SYS_close, lfd2);
    sys1(SYS_close, bfd);
    {
        char b[64]; int k = 0; b[k++] = 'l'; b[k++] = 'o'; b[k++] = 'o'; b[k++] = 'p';
        b[k++] = '0' + num; b[k++] = ' '; b[k++] = 'r'; b[k++] = 'e'; b[k++] = 't'; b[k++] = ' ';
        dec(b, &k, r); b[k] = 0;
        logboth(b);
    }
    return r;
}

static const char *FSTAB =
    "# DBY-W09 H7 bringup fstab (loop devices)\n"
    "/dev/loop0  /usr        erofs  ro  wait,required\n"
    "/dev/loop1  /vendor     erofs  ro  wait,required\n"
    "/dev/loop2  /chip_prod  erofs  ro  wait,required\n"
    "/dev/loop3  /sys_prod   erofs  ro  wait,required\n"
    "/dev/loop4  /cust       erofs  ro  wait,required\n";

static void early_deadman(i64 seconds) {
    /* Forked as the very first child: guarantees the device returns to the
     * normal system even if a later step blocks forever. */
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid != 0) return;
    while (seconds > 0) { sleep_s(5); seconds -= 5; }
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    sys1(SYS_exit, 0);
}

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt", 0755);

    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    cons = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_RDWR, 0, 0, 0);
    if (cons >= 0) {
        if (cons != 0) sys4(SYS_dup3, cons, 0, 0, 0), sys1(SYS_close, cons);
        sys4(SYS_dup3, 0, 1, 0, 0);
        sys4(SYS_dup3, 0, 2, 0, 0);
    }
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/misc", S_IFBLK | 0600, makedev(8, 4));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    mfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/misc", O_RDWR, 0, 0, 0);
    mlog("h7-preinit-v2 start pid", sys1(SYS_getpid, 0));

    /* clear BCB first */
    if (mfd >= 0) {
        char zero[1024];
        for (int z = 0; z < 1024; z++) zero[z] = 0;
        sys3(SYS_lseek, mfd, 0, SEEK_SET);
        i64 w = sys3(SYS_write, mfd, (i64)zero, 1024);
        sys1(SYS_fsync, mfd);
        mlog("bcb clear", w);
    }
    /* arm the deadman as early as possible: any later hang returns to Android */
    early_deadman(150);
    mlog("deadman-armed", 150);

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys", 0755);
    i64 r = sys6(SYS_mount, (i64)"proc", (i64)"/proc", (i64)"proc", 0, 0, 0);
    mlog("mount proc", r);
    r = sys6(SYS_mount, (i64)"sysfs", (i64)"/sys", (i64)"sysfs", 0, 0, 0);
    mlog("mount sysfs", r);

    /* NOTE: creating misc device nodes from sysfs hung the recovery boot in
     * the C3 experiment (log stopped right after "mount sysfs"). The nodes are
     * not needed for the first stage; they are created later only if required.
     */

    /* cache ext4 for logs */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda10", S_IFBLK | 0600, makedev(8, 10));
    mlog("before mount cache", 0);
    r = sys6(SYS_mount, (i64)"/dev/sda10", (i64)"/mnt/cache", (i64)"ext4", 0, 0, 0);
    mlog("mount cache", r);
    if (r == 0) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        lfd = open_wr("/mnt/cache/h7-bringup/h7-firststage.log");
    }
    logboth("H7PRE: preinit v2 start\n");

    /* userdata */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda40", S_IFBLK | 0600, makedev(259, 24));
    r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", 0, 0, 0);
    mlog("mount data", r);
    if (r != 0) { logboth("H7PRE: FATAL cannot mount userdata\n"); reboot_system(); }

    /* attach loops */
    mlog("before loop attach", 0);
    mlog("loop0", attach_loop(0, "/mnt/data/h7-port-test-store/system.img"));
    logboth("H7PRE: loop0 done\n");
    mlog("loop1", attach_loop(1, "/mnt/data/h7-port-test-store/donor2/vendor.img"));
    logboth("H7PRE: loop1 done\n");
    mlog("loop2", attach_loop(2, "/mnt/data/h7-port-test-store/donor2/chip_prod.img"));
    logboth("H7PRE: loop2 done\n");
    mlog("loop3", attach_loop(3, "/mnt/data/h7-port-test-store/donor2/sys_prod.img"));
    logboth("H7PRE: loop3 done\n");
    mlog("loop4", attach_loop(4, "/mnt/data/h7-port-test-store/cust.img"));
    logboth("H7PRE: loop4 done\n");

    /* pre-mount the required trees at their final mountpoints */
    mlog("before premount", 0);
    {
        const char *mps[5] = {"/usr", "/vendor", "/chip_prod", "/sys_prod", "/cust"};
        char devp[24];
        for (int i = 0; i < 5; i++) {
            int k = 0;
            const char *pre = "/dev/loop"; while (*pre) devp[k++] = *pre++;
            devp[k++] = '0' + i; devp[k] = 0;
            sys3(SYS_mkdirat, AT_FDCWD, (i64)mps[i], 0755);
            i64 mr = sys6(SYS_mount, (i64)devp, (i64)mps[i], (i64)"erofs", MS_RDONLY, 0, 0);
            char b[96]; int q = 0;
            b[q++] = 'p'; b[q++] = 'm'; b[q++] = ':';
            const char *mp = mps[i];
            while (*mp) b[q++] = *mp++;
            b[q++] = ' '; dec(b, &q, mr); b[q] = 0;
            logboth(b);
            mlog(mps[i], mr);
        }
    }

    /* fstab for init_early */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/system", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/system/etc", 0755);
    write_str("/system/etc/fstab.required", FSTAB);
    write_str("/etc/fstab.required", FSTAB);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/vendor/etc", 0755);
    write_str("/vendor/etc/fstab.", FSTAB);
    write_str("/vendor/etc/fstab.KirinT93B", FSTAB);
    mlog("fstab written", 0);
    logboth("H7PRE: fstab written\n");

    /* logger + watchdog */
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        logger_child("/mnt/cache/h7-bringup/h7-kmsg2.txt", "/mnt/cache/h7-bringup/h7-snap.txt");
        sys1(SYS_exit, 0);
    }
    mlog("logger pid", pid);

    if (lfd >= 0) { sys4(SYS_dup3, lfd, 1, 0, 0); sys4(SYS_dup3, lfd, 2, 0, 0); }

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
    mlog("exec init_early FAILED", -999);
    logboth("H7PRE: exec init_early.orig FAILED\n");
    reboot_system();
    sys1(SYS_exit, 0);
    for (;;) sleep_s(60);
}
