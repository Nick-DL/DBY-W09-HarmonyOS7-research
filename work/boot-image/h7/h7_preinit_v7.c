/*
 * H7 first-stage preinit v3 (aarch64 static, no libc) for DBY-W09.
 *
 * Changes vs v2:
 *   - loop devices: read the real major:minor from /sys/class/block/loopN/dev
 *     (DBY uses sparse loop minors: loop1=7:8, loop2=7:16, ...)
 *   - hardcoded misc device nodes (access_token_id 10:46, dsm 10:254,
 *     dubai 10:11, hw_random 10:183, ashmem 10:54, ion 10:62, ...) which the
 *     second stage needs
 *   - logger child keeps /proc dirfd open so snapshots still work after
 *     switch_root; kmsg drained every 100 ms (panic_on_oops=1 -> panics reset
 *     very fast, need tight polling)
 *   - clean fd layout: log file is duplicated onto 1/2, never aliased with the
 *     misc/kmsg fds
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
#define O_DIRECTORY 040000

#define S_IFCHR 0020000
#define S_IFBLK 0060000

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
#define SYS_openat2 437
#define SYS_unlinkat 35

#define SIGCHLD 17

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long kfd = -1, mfd = -1;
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
    if (moff > 65536 + 30720) moff = 65536 + 32;
    sys1(SYS_fsync, mfd);
}
static void logboth(const char *s) {
    klog(s);
    sys3(SYS_write, 1, (i64)s, slen(s));
}
static void sleep_ms(i64 ms) { i64 ts[2]; ts[0] = ms / 1000; ts[1] = (ms % 1000) * 1000000L; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
static void sleep_s(i64 s) { sleep_ms(s * 1000); }

static int open_rd(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0, 0, 0); }
static int open_wr(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0); }
static int open_nb(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY | O_NONBLOCK, 0, 0, 0); }
static int open_dir(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY | O_DIRECTORY, 0, 0, 0); }
static int write_str_file(const char *p, const char *data) {
    int fd = open_wr(p);
    if (fd < 0) return fd;
    sys3(SYS_write, fd, (i64)data, slen(data));
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    return 0;
}

static void reboot_system(void) {
    logboth("H7PRE: rebooting to normal system\n");
    sys1(SYS_fsync, 1);
    if (mfd >= 0) sys1(SYS_fsync, mfd);
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) sleep_s(30);
}

static void early_deadman(i64 seconds) {
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid != 0) return;
    while (seconds > 0) { sleep_s(5); seconds -= 5; }
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    sys1(SYS_exit, 0);
}

/* create a device node from /sys/class/<class>/<name>/dev */
static int mknod_from_sysfs(const char *cls, const char *name, const char *node) {
    char p[192], buf[32];
    int i = 0;
    const char *pre = "/sys/class/"; while (*pre) p[i++] = *pre++;
    while (*cls) p[i++] = *cls++;
    p[i++] = '/';
    while (*name) p[i++] = *name++;
    const char *suf = "/dev"; while (*suf) p[i++] = *suf++;
    p[i] = 0;
    int fd = open_rd(p);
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
    sys4(SYS_mknodat, AT_FDCWD, (i64)node, S_IFCHR | 0666, makedev(maj, min));
    return 0;
}

static void mknod_hardcoded(const char *node, i64 maj, i64 min, i64 flags) {
    sys4(SYS_mknodat, AT_FDCWD, (i64)node, flags, makedev(maj, min));
}

/* ---- persistent log ring in the misc partition spare area ----
 * misc is 2 MiB; the bootloader BCB lives in the first KiB. We use
 * [1 MiB, 1.5 MiB) as a text ring so log capture survives even if the cache
 * filesystem disappears after switch_root. */
#define RING_BASE 1048576LL
#define RING_SIZE 524288LL
static i64 ring_pos = RING_BASE;

static void ring_write(const char *data, i64 len) {
    if (mfd < 0 || len <= 0) return;
    if (ring_pos + len > RING_BASE + RING_SIZE) {
        ring_pos = RING_BASE;
        sys3(SYS_lseek, mfd, ring_pos, SEEK_SET);
        sys3(SYS_write, mfd, (i64)"\n===RING-WRAP===\n", 17);
        ring_pos += 17;
    }
    sys3(SYS_lseek, mfd, ring_pos, SEEK_SET);
    sys3(SYS_write, mfd, (i64)data, len);
    ring_pos += len;
}
static void ring_flush(void) {
    if (mfd >= 0) sys1(SYS_fsync, mfd);
}

static i64 attach_loop(int num, const char *backing) {
    char node[40], spp[96], buf[32];
    int i = 0;
    const char *pre = "/dev/loop"; while (*pre) node[i++] = *pre++;
    if (num >= 10) { node[i++] = '0' + num / 10; node[i++] = '0' + num % 10; }
    else node[i++] = '0' + num;
    node[i] = 0;
    /* real major:minor from sysfs (sparse loop minors on this kernel) */
    i = 0;
    const char *s1 = "/sys/class/block/loop"; while (*s1) spp[i++] = *s1++;
    if (num >= 10) { spp[i++] = '0' + num / 10; spp[i++] = '0' + num % 10; }
    else spp[i++] = '0' + num;
    const char *s2 = "/dev"; while (*s2) spp[i++] = *s2++;
    spp[i] = 0;
    int fd = open_rd(spp);
    if (fd < 0) { mlog("loop sysfs missing", num); return -10; }
    i64 n = sys3(SYS_read, fd, (i64)buf, 31);
    sys1(SYS_close, fd);
    if (n <= 0) return -11;
    buf[n] = 0;
    i64 maj = 0, min = 0; int seg = 0;
    for (i64 k = 0; k < n; k++) {
        char ch = buf[k];
        if (ch == ':') { seg = 1; continue; }
        if (ch < '0' || ch > '9') break;
        if (!seg) maj = maj * 10 + (ch - '0');
        else min = min * 10 + (ch - '0');
    }
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)node, S_IFBLK | 0600, makedev(maj, min));
    int bfd = open_rd(backing);
    if (bfd < 0) { mlog("open backing FAIL", bfd); return -1; }
    int lfd2 = (int)sys6(SYS_openat, AT_FDCWD, (i64)node, O_RDWR, 0, 0, 0);
    if (lfd2 < 0) { mlog("open loop node FAIL", lfd2); sys1(SYS_close, bfd); return -2; }
    i64 r = sys4(SYS_ioctl, lfd2, LOOP_SET_FD, bfd, 0);
    sys1(SYS_close, lfd2);
    sys1(SYS_close, bfd);
    mlog("LOOP_SET_FD", r);
    return r;
}

static const char *FSTAB =
    "# DBY-W09 H7 bringup fstab (loop devices)\n"
    "/dev/loop0  /usr        erofs  ro  wait,required\n"
    "/dev/loop1  /vendor     erofs  ro  wait,required\n"
    "/dev/loop2  /chip_prod  erofs  ro  wait,required\n"
    "/dev/loop3  /sys_prod   erofs  ro  wait,required\n"
    "/dev/loop4  /cust       erofs  ro  wait,required\n";

/* logger child: kmsg drain (100 ms) + snapshots through a kept /proc dirfd */
static void logger_child(const char *km_path, const char *snap_path) {
    int in = open_nb("/dev/kmsg");
    int out = open_wr(km_path);
    int snap = open_wr(snap_path);
    int proc = open_dir("/proc");
    if (in >= 0) sys3(SYS_lseek, in, 0, SEEK_SET);
    i64 elapsed_ms = 0;
    while (elapsed_ms < 180000) {
        if (in >= 0) {
            for (;;) {
                char b[4096];
                i64 n = sys3(SYS_read, in, (i64)b, 4096);
                if (n <= 0) break;
                if (out >= 0) sys3(SYS_write, out, (i64)b, n);
                ring_write(b, n);
            }
            if (out >= 0) sys1(SYS_fsync, out);
        }
        if (elapsed_ms % 2000 == 0) {
            if (snap >= 0) {
                char b[4096];
                const char *items[6] = {"mounts", "1/comm", "1/cmdline", "1/status", "poweroff_reason", "sys/hguard/user_list"};
                const char *tags[6] = {"=== MOUNTS ===", "=== PID1 COMM ===", "=== PID1 CMDLINE ===", "=== PID1 STATUS ===", "=== POWEROFF REASON ===", "=== HGUARD USER LIST ==="};
                for (int it = 0; it < 6; it++) {
                    sys3(SYS_write, snap, (i64)tags[it], slen(tags[it]));
                    ring_write(tags[it], slen(tags[it]));
                    int fd = proc >= 0
                        ? (int)sys6(SYS_openat, proc, (i64)items[it], O_RDONLY, 0, 0, 0)
                        : open_rd(items[it][0] == 'm' ? "/proc/mounts" : "/proc/1/comm");
                    if (fd < 0) {
                        sys3(SYS_write, snap, (i64)" <fail>", 7);
                        ring_write(" <fail>", 7);
                    } else {
                        for (;;) {
                            i64 n = sys3(SYS_read, fd, (i64)b, 4095);
                            if (n <= 0) break;
                            sys3(SYS_write, snap, (i64)b, n);
                            ring_write(b, n);
                            if (n < 4095) break;
                        }
                        sys1(SYS_close, fd);
                    }
                    sys3(SYS_write, snap, (i64)"\n", 1);
                    ring_write("\n", 1);
                }
                sys1(SYS_fsync, snap);
            }
            ring_write("=== LOGGER ALIVE ===\n", 21);
            ring_flush();
        }
        sleep_ms(100);
        elapsed_ms += 100;
    }
    if (out >= 0) { sys3(SYS_write, out, (i64)"H7PRE: logger watchdog\n", 23); sys1(SYS_fsync, out); }
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    sys1(SYS_exit, 0);
}

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt", 0755);

    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    {
        int cons = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/console", O_RDWR, 0, 0, 0);
        if (cons >= 0) {
            if (cons != 0) { sys3(SYS_dup3, cons, 0, 0); sys1(SYS_close, cons); }
            sys3(SYS_dup3, 0, 1, 0);
            sys3(SYS_dup3, 0, 2, 0);
        }
    }
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/misc", S_IFBLK | 0600, makedev(8, 4));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
    /* misc devices needed by the OH second stage (numbers verified on device) */
    mknod_hardcoded("/dev/access_token_id", 10, 46, S_IFCHR | 0666);
    mknod_hardcoded("/dev/dsm", 10, 254, S_IFCHR | 0600);
    mknod_hardcoded("/dev/dubai", 10, 11, S_IFCHR | 0660);
    mknod_hardcoded("/dev/hw_random", 10, 183, S_IFCHR | 0440);
    mknod_hardcoded("/dev/device-mapper", 10, 236, S_IFCHR | 0600);
    mknod_hardcoded("/dev/ashmem", 10, 54, S_IFCHR | 0666);
    mknod_hardcoded("/dev/ion", 10, 62, S_IFCHR | 0666);

    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    mfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/misc", O_RDWR, 0, 0, 0);
    mlog("h7-preinit-v3 start", sys1(SYS_getpid, 0));

    /* self-check the misc log ring: write, flush, read back */
    ring_write("=== RING INIT SELFCHECK ===\n", 28);
    ring_flush();
    if (mfd >= 0) {
        char rb[32];
        sys3(SYS_lseek, mfd, RING_BASE, SEEK_SET);
        i64 n = sys3(SYS_read, mfd, (i64)rb, 28);
        mlog("ring selfcheck read", n);
        if (n == 28) {
            i64 ok = 1;
            const char *want = "=== RING INIT SELFCHECK ===";
            for (i64 k = 0; k < 27; k++) if (rb[k] != want[k]) { ok = 0; break; }
            mlog("ring selfcheck ok", ok);
        }
    }

    if (mfd >= 0) {
        char zero[1024];
        for (int z = 0; z < 1024; z++) zero[z] = 0;
        sys3(SYS_lseek, mfd, 0, SEEK_SET);
        i64 w = sys3(SYS_write, mfd, (i64)zero, 1024);
        sys1(SYS_fsync, mfd);
        mlog("bcb clear", w);
    }
    early_deadman(150);
    mlog("deadman-armed", 150);

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys", 0755);
    i64 r = sys6(SYS_mount, (i64)"proc", (i64)"/proc", (i64)"proc", 0, 0, 0);
    mlog("mount proc", r);
    r = sys6(SYS_mount, (i64)"sysfs", (i64)"/sys", (i64)"sysfs", 0, 0, 0);
    mlog("mount sysfs", r);

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda10", S_IFBLK | 0600, makedev(8, 10));
    r = sys6(SYS_mount, (i64)"/dev/sda10", (i64)"/mnt/cache", (i64)"ext4", 0, 0, 0);
    mlog("mount cache", r);
    if (r == 0) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        int lf = open_wr("/mnt/cache/h7-bringup/h7-firststage.log");
        if (lf >= 0) {
            if (lf != 1) { sys3(SYS_dup3, lf, 1, 0); sys1(SYS_close, lf); }
            sys3(SYS_dup3, 1, 2, 0);
        }
    }
    logboth("H7PRE: preinit v3 start\n");

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda40", S_IFBLK | 0600, makedev(259, 24));
    r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", 0, 0, 0);
    mlog("mount data", r);
    if (r != 0) { logboth("H7PRE: FATAL cannot mount userdata\n"); reboot_system(); }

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

    /* /usr: overlayfs so the post-switch_root new root is writable.
     * lower = H7 system EROFS, upper/work = tmpfs. */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/sysro", 0755);
    r = sys6(SYS_mount, (i64)"/dev/loop0", (i64)"/mnt/sysro", (i64)"erofs", MS_RDONLY, 0, 0);
    mlog("mount sysro", r);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl", 0755);
    r = sys6(SYS_mount, (i64)"tmpfs", (i64)"/mnt/ovl", (i64)"tmpfs", 0, (i64)"size=128m,mode=0755", 0);
    mlog("mount ovl tmpfs", r);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/work", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr", 0755);
    r = sys6(SYS_mount, (i64)"overlay", (i64)"/usr", (i64)"overlay", 0,
             (i64)"lowerdir=/mnt/sysro,upperdir=/mnt/ovl/upper,workdir=/mnt/ovl/work", 0);
    mlog("mount usr overlay", r);
    if (r != 0) {
        r = sys6(SYS_mount, (i64)"/dev/loop0", (i64)"/usr", (i64)"erofs", MS_RDONLY, 0, 0);
        mlog("usr erofs fallback", r);
    }
    /* switch_root moves old mounts to <newroot><oldpath>; create those dirs */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/mnt", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/mnt/cache", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/mnt/data", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/mnt/sysro", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/mnt/ovl", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/tmp", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev", 0755);
    logboth("H7PRE: /usr overlay ready\n");

    {
        const char *mps[4] = {"/vendor", "/chip_prod", "/sys_prod", "/cust"};
        char devp[24];
        for (int i = 0; i < 4; i++) {
            int k = 0;
            const char *pre = "/dev/loop"; while (*pre) devp[k++] = *pre++;
            devp[k++] = '1' + i; devp[k] = 0;
            sys3(SYS_mkdirat, AT_FDCWD, (i64)mps[i], 0755);
            i64 mr = sys6(SYS_mount, (i64)devp, (i64)mps[i], (i64)"erofs", MS_RDONLY, 0, 0);
            char b[96]; int q = 0;
            b[q++] = 'p'; b[q++] = 'm'; b[q++] = ':';
            const char *mp = mps[i];
            while (*mp) b[q++] = *mp++;
            b[q++] = ' '; dec(b, &q, mr); b[q++] = '\n'; b[q] = 0;
            logboth(b);
            mlog("premount", mr);
        }
    }

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/system", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/system/etc", 0755);
    write_str_file("/system/etc/fstab.required", FSTAB);
    write_str_file("/etc/fstab.required", FSTAB);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/vendor/etc", 0755);
    write_str_file("/vendor/etc/fstab.", FSTAB);
    write_str_file("/vendor/etc/fstab.KirinT93B", FSTAB);
    mlog("fstab written", 0);
    logboth("H7PRE: fstab written\n");

    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        logger_child("/mnt/cache/h7-bringup/h7-kmsg3.txt", "/mnt/cache/h7-bringup/h7-snap3.txt");
        sys1(SYS_exit, 0);
    }
    mlog("logger pid", pid);

    /* mark the start of the handover in the persistent ring as well */
    ring_write("=== HANDOVER TO init_early ===\n", 32);
    ring_flush();

    /* The second-stage init only opens its log device if mknod("/dev/kmsg")
     * succeeds; an existing node makes it skip logging entirely (verified by
     * reverse engineering). Remove our node from the old-root /dev. */
    sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/kmsg", 0);
    mlog("unlinked old kmsg", 0);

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
