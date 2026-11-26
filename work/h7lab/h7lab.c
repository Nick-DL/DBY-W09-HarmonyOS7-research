/* h7lab - Android-side chroot lab for real-time H7 (HarmonyOS 7) userspace debugging.
 *
 * Runs H7 userland inside Android (root/magisk shell), without rebooting:
 *   - private mount namespace (propagation private; nothing leaks into Android)
 *   - donor EROFS images loop-mounted read-only (system/vendor/chip_prod/sys_prod/cust)
 *   - overlayfs root at /data/h7-lab/usr (upper on tmpfs)
 *   - private binderfs instance (never Android's /dev/binder)
 *   - tmpfs /dev with device nodes + symlinks into the private binderfs
 *   - platformsdk symlinks shadowed with real files (avoids the erofs symlink kernel reset)
 *   - chroot + run H7 binaries, streams logs back over adb
 *
 * Commands:
 *   h7lab up                      set up the lab (daemon), prints status
 *   h7lab down                    kill lab processes + detach loops
 *   h7lab status                  lab state
 *   h7lab ps                      list lab processes
 *   h7lab exec <argv...>          run a command in the lab, streaming output
 *   h7lab spawn <name> <argv...>  run in background, log to /data/h7-lab/logs/<name>.log
 *   h7lab stop <name>             stop a spawned process
 *   h7lab tail <name> [lines]     last log lines of a spawned process
 *   h7lab svc <samgr|hdf|composer|allocator|render|all>
 *   h7lab killall                 kill all lab processes
 *   h7lab sh [args...]            H7 shell (interactive if tty, else reads stdin)
 *
 * Layout:
 *   /data/h7-lab/usr        H7 root (overlay)
 *   /data/h7-lab/logs       persistent logs
 *   /data/h7-lab/run        pid files
 *   /data/h7-lab/status     ready/failed + details
 *   /data/h7-lab/loops      attached loop indexes (for down)
 */
#define _GNU_SOURCE
typedef unsigned long u64;
typedef long i64;
typedef unsigned int u32;

/* ---------- syscall numbers (aarch64) ---------- */
#define SYS_ioctl 29
#define SYS_mknodat 33
#define SYS_mkdirat 34
#define SYS_unlinkat 35
#define SYS_symlinkat 36
#define SYS_umount2 39
#define SYS_mount 40
#define SYS_chroot 51
#define SYS_fchmodat 53
#define SYS_openat 56
#define SYS_close 57
#define SYS_getdents64 61
#define SYS_read 63
#define SYS_write 64
#define SYS_fstatat 79
#define SYS_fsync 82
#define SYS_unshare 97
#define SYS_nanosleep 101
#define SYS_kill 129
#define SYS_rt_sigaction 134
#define SYS_prctl 167
#define SYS_getpid 172
#define SYS_clone 220
#define SYS_execve 221
#define SYS_wait4 260
#define SYS_setns 268
#define SYS_readlinkat 78
#define SYS_chdir 49
#define SYS_exit 93
#define SYS_exit_group 94
#define SYS_setsid 157

#define AT_FDCWD -100
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define S_IFCHR 0020000
#define S_IFMT 0170000

#define MS_RDONLY 1
#define MS_REMOUNT 32
#define MS_BIND 4096
#define MS_REC 16384
#define MS_PRIVATE (1 << 18)
#define CLONE_NEWNS 0x00020000
#define CLONE_NEWPID 0x20000000
#define SIGKILL 9
#define SIGTERM 15

#define PR_SET_PDEATHSIG 1
#define PR_SET_CHILD_SUBREAPER 36

#ifndef NL
#define NL "\n"
#endif

/* ---------- tiny libc ---------- */
static inline i64 sc6(i64 n, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f)
{
    register i64 x8 asm("x8") = n;
    register i64 x0 asm("x0") = a;
    register i64 x1 asm("x1") = b;
    register i64 x2 asm("x2") = c;
    register i64 x3 asm("x3") = d;
    register i64 x4 asm("x4") = e;
    register i64 x5 asm("x5") = f;
    asm volatile("svc 0" : "+r"(x0) : "r"(x8), "r"(x1), "r"(x2), "r"(x3), "r"(x4), "r"(x5)
                 : "memory", "x6", "x7");
    return x0;
}
#define SY1(n, a) sc6((n), (i64)(a), 0, 0, 0, 0, 0)
#define SY2(n, a, b) sc6((n), (i64)(a), (i64)(b), 0, 0, 0, 0)
#define SY3(n, a, b, c) sc6((n), (i64)(a), (i64)(b), (i64)(c), 0, 0, 0)
#define SY4(n, a, b, c, d) sc6((n), (i64)(a), (i64)(b), (i64)(c), (i64)(d), 0, 0)
#define SY6(n, a, b, c, d, e, f) sc6((n), (i64)(a), (i64)(b), (i64)(c), (i64)(d), (i64)(e), (i64)(f))

static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }
static void scopy(char *d, const char *s) { while (*s) *d++ = *s++; *d = 0; }
static void scat(char *d, const char *s) { char *p = d; while (*p) p++; scopy(p, s); }
static int scmp(const char *a, const char *b) { while (*a && *a == *b) { a++; b++; } return (unsigned char)*a - (unsigned char)*b; }
static int sncmp(const char *a, const char *b, i64 n) { for (i64 i = 0; i < n; i++) { if (a[i] != b[i]) return (unsigned char)a[i] - (unsigned char)b[i]; if (!a[i]) break; } return 0; }

static void writes(int fd, const char *s) { SY3(SYS_write, fd, s, slen(s)); }
static void write_n(int fd, const char *s, i64 n) { SY3(SYS_write, fd, s, n); }

static void u2s(char *b, u64 v)
{
    char t[24]; int n = 0;
    if (v == 0) { b[0] = '0'; b[1] = 0; return; }
    while (v && n < 23) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) b[i] = t[n - 1 - i];
    b[n] = 0;
}
static void i2s(char *b, i64 v) { char *p = b; if (v < 0) { *p++ = '-'; u2s(p, (u64)(-v)); } else u2s(p, (u64)v); }

static void print2(const char *a, const char *b)
{
    writes(1, a); if (b) writes(1, b); writes(1, NL);
}

/* ---------- helpers ---------- */
#define LAB "/data/h7-lab"
#define LAB_USR LAB "/usr"
#define LAB_LOGS LAB "/logs"
#define LAB_RUN LAB "/run"
#define LAB_STATUS LAB "/status"
#define LAB_LOOPS LAB "/loops"

static int mkdir_p(const char *path)
{
    char buf[256]; i64 n = slen(path); if (n >= 200) return -1;
    for (i64 i = 0; i <= n; i++) buf[i] = path[i];
    for (i64 i = 1; i < n; i++) {
        if (buf[i] == '/') {
            buf[i] = 0;
            SY3(SYS_mkdirat, AT_FDCWD, (i64)buf, 0755);
            buf[i] = '/';
        }
    }
    SY3(SYS_mkdirat, AT_FDCWD, (i64)buf, 0755);
    return 0;
}

static int open_rd(const char *p) { return (int)SY4(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0); }
static int open_wr(const char *p) { return (int)SY4(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644); }
static int open_append(const char *p) { return (int)SY4(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644); }

static i64 read_file(const char *p, char *buf, i64 cap)
{
    int fd = open_rd(p); if (fd < 0) return fd;
    i64 n = SY3(SYS_read, fd, (i64)buf, cap - 1);
    SY1(SYS_close, fd);
    if (n < 0) n = 0;
    buf[n] = 0;
    return n;
}

static void status_write(const char *s)
{
    int fd = open_wr(LAB_STATUS);
    if (fd >= 0) { writes(fd, s); writes(fd, NL); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
}

static int log_fd = -1;
static void bootlog(const char *s)
{
    if (log_fd < 0) log_fd = open_wr(LAB_LOGS "/lab-boot.log");
    if (log_fd >= 0) { writes(log_fd, s); writes(log_fd, NL); SY1(SYS_fsync, log_fd); }
    writes(1, s); writes(1, NL);
}

static i64 uuid_pid(void) { return SY1(SYS_getpid, 0); }

/* mount wrapper with logging; returns 0 on success */
static i64 mnt(const char *src, const char *tgt, const char *fstype, u64 flags, const char *data, const char *tag)
{
    i64 r = SY6(SYS_mount, (i64)src, (i64)tgt, (i64)fstype, (i64)flags, (i64)data, 0);
    char b[256]; i2s(b, r);
    writes(1, tag ? tag : "mount"); writes(1, "="); writes(1, b);
    if (r != 0) { writes(1, " ("); writes(1, src); writes(1, " -> "); writes(1, tgt); writes(1, ")"); }
    writes(1, NL);
    return r;
}

static u64 makedev(i64 maj, i64 min) { return (u64)(((maj & 0xfff) << 8) | (min & 0xff) | ((min & ~0xff) << 12)); }

static i64 mknod_chr(const char *path, i64 maj, i64 min, i64 mode)
{
    SY3(SYS_unlinkat, AT_FDCWD, (i64)path, 0);
    return SY4(SYS_mknodat, AT_FDCWD, (i64)path, S_IFCHR | (mode & 07777), makedev(maj, min));
}

static char *path_join(char *dst, const char *a, const char *b)
{
    scopy(dst, a); scat(dst, b); return dst;
}

/* copy file src -> dst (mode 0755); returns bytes or negative errno */
static i64 copy_file(const char *src, const char *dst)
{
    int in = open_rd(src); if (in < 0) return in;
    SY3(SYS_unlinkat, AT_FDCWD, (i64)dst, 0);
    int out = open_wr(dst); if (out < 0) { SY1(SYS_close, in); return out; }
    static char buf[65536]; i64 total = 0;
    for (;;) {
        i64 n = SY3(SYS_read, in, (i64)buf, sizeof(buf));
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            i64 w = SY3(SYS_write, out, (i64)(buf + off), n - off);
            if (w <= 0) break;
            off += w;
        }
        total += n;
    }
    SY1(SYS_fsync, out); SY1(SYS_close, out); SY1(SYS_close, in);
    SY4(SYS_fchmodat, AT_FDCWD, (i64)dst, 0755, 0);
    return total;
}

/* loop device helpers */
static int loop_ctl_fd = -1;
static int loop_fds[8];
static int loop_idx[8];
static int loop_n = 0;

static void loops_save(void)
{
    int fd = open_wr(LAB_LOOPS);
    if (fd < 0) return;
    for (int i = 0; i < loop_n; i++) { char b[16]; u2s(b, (u64)loop_idx[i]); writes(fd, b); writes(fd, i + 1 < loop_n ? " " : NL); }
    SY1(SYS_fsync, fd); SY1(SYS_close, fd);
}

static int attach_loop(const char *img, const char *tag)
{
    if (loop_ctl_fd < 0) loop_ctl_fd = open_rd("/dev/loop-control");
    if (loop_ctl_fd < 0) { bootlog("no /dev/loop-control"); return -1; }
    i64 idx = SY3(SYS_ioctl, loop_ctl_fd, 0x4C82 /*LOOP_CTL_GET_FREE*/, 0);
    if (idx < 0) { bootlog("LOOP_CTL_GET_FREE failed"); return -1; }
    char lp[48]; scopy(lp, "/dev/block/loop"); { char b[16]; u2s(b, (u64)idx); scat(lp, b); }
    int lfd = (int)SY4(SYS_openat, AT_FDCWD, (i64)lp, O_RDWR, 0);
    if (lfd < 0) { bootlog("open loop dev failed"); return -1; }
    int ifd = open_rd(img);
    if (ifd < 0) { bootlog("open image failed"); SY1(SYS_close, lfd); return -1; }
    i64 r = SY3(SYS_ioctl, lfd, 0x4C00 /*LOOP_SET_FD*/, ifd);
    SY1(SYS_close, ifd);
    if (r != 0) { bootlog("LOOP_SET_FD failed"); SY1(SYS_close, lfd); return -1; }
    loop_fds[loop_n] = lfd;
    loop_idx[loop_n] = (int)idx;
    loop_n++;
    bootlog(tag);
    return lfd;
}

static void loop_detach_all(void)
{
    for (int i = 0; i < loop_n; i++) {
        SY3(SYS_ioctl, loop_fds[i], 0x4C01 /*LOOP_CLR_FD*/, 0);
        SY1(SYS_close, loop_fds[i]);
    }
    loop_n = 0;
    if (loop_ctl_fd >= 0) { SY1(SYS_close, loop_ctl_fd); loop_ctl_fd = -1; }
    SY3(SYS_unlinkat, AT_FDCWD, (i64)LAB_LOOPS, 0);
}

/* ---------- namespace setup ---------- */
static int sup_ready = 0;

static i64 read_sup_pid(void)
{
    char b[32];
    i64 n = read_file(LAB_RUN "/supervisor.pid", b, sizeof(b));
    if (n <= 0) return -1;
    i64 v = 0, seen = 0;
    for (i64 i = 0; i < n; i++) { if (b[i] >= '0' && b[i] <= '9') { v = v * 10 + (b[i] - '0'); seen = 1; } else if (seen) break; }
    return seen ? v : -1;
}

static int sup_alive(void)
{
    i64 pid = read_sup_pid();
    if (pid <= 0) return 0;
    char p[64]; scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(p, b); } scat(p, "/comm");
    int fd = open_rd(p);
    if (fd < 0) return 0;
    char cb[16]; i64 cn = SY3(SYS_read, fd, (i64)cb, 12);
    SY1(SYS_close, fd);
    if (cn <= 0) return 0;
    for (i64 i = 0; i < cn; i++) if (cb[i] == '\n') cb[i] = 0;
    return sncmp(cb, "h7lab", 5) == 0;
}

/* copy every platformsdk symlink target into the overlay upper as a real file */
static i64 shadow_platformsdk(void)
{
    const char *dir = LAB_USR "/system/lib64/platformsdk";
    int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)dir, O_RDONLY, 0);
    if (df < 0) return df;
    static char dbuf[8192];
    i64 copied = 0, total = 0;
    for (;;) {
        i64 n = SY3(SYS_getdents64, df, (i64)dbuf, sizeof(dbuf) - 1);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
            unsigned char dtype = *(unsigned char *)(dbuf + off + 18);
            const char *nm = dbuf + off + 19;
            if (dtype == 10 /*DT_LNK*/ && nm[0] && nm[0] != '.') {
                char src[320], dst[320];
                path_join(src, LAB_USR "/system/lib64/chipset-sdk-sp/", nm);
                path_join(dst, dir, "/");
                scat(dst, nm);
                i64 r = copy_file(src, dst);
                if (r > 0) { copied++; total += r; }
            }
            off += reclen;
        }
    }
    SY1(SYS_close, df);
    { char b[128]; char nb[24]; char tb[24]; u2s(nb, (u64)copied); u2s(tb, (u64)total); scopy(b, "shadow symlinks copied="); scat(b, nb); scat(b, " bytes="); scat(b, tb); bootlog(b); }
    return copied;
}

static int setup_lab(void)
{
    mkdir_p(LAB);
    mkdir_p(LAB_LOGS);
    mkdir_p(LAB_RUN);
    mkdir_p(LAB "/ovl");
    mkdir_p(LAB "/sysro");
    mkdir_p(LAB_USR);
    mkdir_p(LAB "/shared");
    { int fd = open_wr(LAB_STATUS); if (fd >= 0) { writes(fd, "starting\n"); SY1(SYS_close, fd); } }

    /* private mount namespace + private propagation so nothing leaks into Android */
    i64 r = SY1(SYS_unshare, CLONE_NEWNS);
    if (r != 0) { bootlog("unshare(CLONE_NEWNS) failed"); return -1; }
    r = SY6(SYS_mount, (i64)"none", (i64)"/", (i64)0, MS_REC | MS_PRIVATE, 0, 0);
    if (r != 0) { bootlog("make / private failed"); }
    /* overlay upper/work on tmpfs (same layout that worked in recovery; avoids
     * overlayfs copy-up bugs on f2fs that reset the device) */
    if (mnt("tmpfs", LAB "/ovl", "tmpfs", 0, "size=512m,mode=0755", "mount ovl tmpfs") != 0) {
        status_write("failed: ovl tmpfs"); return -1;
    }
    mkdir_p(LAB "/ovl/upper");
    mkdir_p(LAB "/ovl/work");

    /* H7 userdata/metadata images (f2fs/ext4) - isolated from Android /data */
    attach_loop("/data/h7-port-test-store/system.img", "loop system.img");
    attach_loop("/data/h7-port-test-store/donor2/vendor.img", "loop vendor.img");
    attach_loop("/data/h7-port-test-store/donor2/chip_prod.img", "loop chip_prod.img");
    attach_loop("/data/h7-port-test-store/donor2/sys_prod.img", "loop sys_prod.img");
    attach_loop("/data/h7-port-test-store/cust.img", "loop cust.img");
    attach_loop("/data/h7-port-test-store/data.img", "loop data.img");
    attach_loop("/data/h7-port-test-store/metadata.img", "loop metadata.img");
    loops_save();
    if (loop_n < 1) { status_write("failed: no loop devices"); return -1; }

    char dev[32];
    /* system erofs (read-only) */
    { scopy(dev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[0]); scat(dev, b); } }
    if (mnt(dev, LAB "/sysro", "erofs", MS_RDONLY, 0, "mount sysro") != 0) { status_write("failed: sysro"); return -1; }

    /* overlay root */
    {
        static char o[256];
        scopy(o, "lowerdir=" LAB "/sysro,upperdir=" LAB "/ovl/upper,workdir=" LAB "/ovl/work");
        if (mnt("overlay", LAB_USR, "overlay", 0, o, "mount usr overlay") != 0) {
            status_write("failed: overlay"); return -1;
        }
    }

    /* donor trees inside the H7 root */
    mkdir_p(LAB_USR "/vendor");
    mkdir_p(LAB_USR "/chip_prod");
    mkdir_p(LAB_USR "/sys_prod");
    mkdir_p(LAB_USR "/cust");
    mkdir_p(LAB_USR "/proc");
    mkdir_p(LAB_USR "/sys");
    mkdir_p(LAB_USR "/dev");
    mkdir_p(LAB_USR "/tmp");
    mkdir_p(LAB_USR "/data");
    mkdir_p(LAB_USR "/metadata");
    mkdir_p(LAB_USR "/log");
    mkdir_p(LAB_USR "/cache");
    mkdir_p(LAB_USR "/dev/dri");
    mkdir_p(LAB_USR "/dev/unix/socket");
    mkdir_p(LAB_USR "/dev/binderfs");

    int li = 1;
    { scopy(dev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[li++]); scat(dev, b); } }
    mnt(dev, LAB_USR "/vendor", "erofs", MS_RDONLY, 0, "mount vendor");
    { scopy(dev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[li++]); scat(dev, b); } }
    mnt(dev, LAB_USR "/chip_prod", "erofs", MS_RDONLY, 0, "mount chip_prod");
    { scopy(dev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[li++]); scat(dev, b); } }
    mnt(dev, LAB_USR "/sys_prod", "erofs", MS_RDONLY, 0, "mount sys_prod");
    { scopy(dev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[li++]); scat(dev, b); } }
    mnt(dev, LAB_USR "/cust", "erofs", MS_RDONLY, 0, "mount cust");

    mnt("proc", LAB_USR "/proc", "proc", 0, 0, "mount proc");
    if (mnt("sysfs", LAB_USR "/sys", "sysfs", MS_RDONLY, 0, "mount sysfs(ro)") != 0)
        mnt("sysfs", LAB_USR "/sys", "sysfs", 0, 0, "mount sysfs(rw fallback)");
    mnt("tmpfs", LAB_USR "/dev", "tmpfs", 0, "size=128m,mode=0755", "mount dev tmpfs");
    mnt("tmpfs", LAB_USR "/tmp", "tmpfs", 0, "size=64m,mode=0777", "mount tmpfs");
    mnt("tmpfs", LAB_USR "/cache", "tmpfs", 0, "size=64m,mode=0777", "mount cache tmpfs");
    mnt("tmpfs", LAB_USR "/log", "tmpfs", 0, "size=64m,mode=0777", "mount log tmpfs");

    /* device nodes: H7 libc++ needs a working urandom; binder comes from private binderfs */
    {
        struct { const char *p; i64 maj, min, mode; } rn[] = {
            { LAB_USR "/dev/urandom", 1, 9, 0666 }, { LAB_USR "/dev/random", 1, 8, 0666 },
            { LAB_USR "/dev/null", 1, 3, 0666 },    { LAB_USR "/dev/zero", 1, 5, 0666 },
            { LAB_USR "/dev/full", 1, 7, 0666 },    { LAB_USR "/dev/tty", 5, 0, 0666 },
            { LAB_USR "/dev/ptmx", 5, 2, 0666 },    { LAB_USR "/dev/console", 5, 1, 0600 },
            { LAB_USR "/dev/kmsg", 1, 3, 0660 },    /* swallow: never inject into Android kmsg */
            { LAB_USR "/dev/dri/card0", 1, 3, 0666 }, /* default safe: hidden from Android DRM */
        };
        int ok = 0;
        for (int i = 0; i < 10; i++) if (mknod_chr(rn[i].p, rn[i].maj, rn[i].min, rn[i].mode) == 0) ok++;
        /* real DRM node only when explicitly requested (devmode=real) */
        {
            char dm[16];
            i64 dn = read_file(LAB "/devmode", dm, sizeof(dm));
            int real = 0;
            if (dn >= 4 && sncmp(dm, "real", 4) == 0) real = 1;
            mknod_chr(LAB_USR "/dev/dri/card0", real ? 226 : 1, real ? 0 : 3, 0666);
            bootlog(real ? "drm node: REAL (226,0)" : "drm node: safe stub (1,3)");
        }
        { char b[64]; char nb[8]; u2s(nb, (u64)ok); scopy(b, "dev nodes ok="); scat(b, nb); bootlog(b); }
    }
    /* fake Kirin devices that some H7 services look for */
    {
        const char *fakes[] = {
            LAB_USR "/dev/block/by-name/oeminfo", LAB_USR "/dev/block/by-name/nvme",
            LAB_USR "/dev/block/by-name/secure_storage", LAB_USR "/dev/block/by-name/userdata",
            LAB_USR "/dev/block/by-name/bootctrl", LAB_USR "/dev/block/by-name/version",
            LAB_USR "/dev/hicrypto", LAB_USR "/dev/nve0", LAB_USR "/dev/tc_ns_client",
            LAB_USR "/dev/code_sign", LAB_USR "/dev/xpm", LAB_USR "/dev/encaps"
        };
        mkdir_p(LAB_USR "/dev/block/by-name");
        for (int i = 0; i < 12; i++) mknod_chr(fakes[i], 1, 3, 0666);
    }

    /* fake selinuxfs: H7 init's load_policy step needs /sys/fs/selinux (getenforce).
     * The lab sysfs has no selinuxfs submount, so provide a minimal tmpfs with
     * permissive values. Android's real selinuxfs is never touched. */
    {
        mkdir_p(LAB_USR "/sys/fs/selinux");
        if (mnt("tmpfs", LAB_USR "/sys/fs/selinux", "tmpfs", 0, "size=4m,mode=0755", "mount fake selinuxfs") == 0) {
            struct { const char *n; const char *v; } sf[] = {
                { "enforce", "0" }, { "mls", "0" }, { "checkreqprot", "0" },
                { "deny_unknown", "0" }, { "reject_unknown", "0" }, { "status", "0" },
                { "policy", "" }, { "commit_pending_bools", "0" }, { "class", "" },
                { "policyvers", "31" }, { "booleans", "" }, { "initialized", "1" }
            };
            for (int i = 0; i < 12; i++) {
                char fp[256];
                path_join(fp, LAB_USR "/sys/fs/selinux/", sf[i].n);
                int fd = open_wr(fp);
                if (fd >= 0) { writes(fd, sf[i].v); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
            }
            bootlog("fake selinuxfs=permissive");
        }
    }

    /* H7 init exposes parameter workspaces under /dev/__parameters__:
     *   <workspace>/<name> where workspace derives from the SELinux label.
     * samgr mmaps these files (sizes up to 2 MiB), so they must be sparse-sized
     * rather than empty, and the workspace dir must exist. */
    {
        const char *pnames[8] = {
            "param_selinux", "param_sec_dac", "param_dac", "param_log",
            "param_sandbox", "param_sched", "param_control", "param_default"
        };
        const char *labels[3] = {
            "u:object_r:default_param:s0",
            "u:object_r:system_param:s0",
            "u:object_r:param_service:s0"
        };
        mkdir_p(LAB_USR "/dev/__parameters__");
        i64 pcnt = 0;
        for (int w = -1; w < 3; w++) {
            char base[256];
            if (w < 0) scopy(base, LAB_USR "/dev/__parameters__");
            else {
                path_join(base, LAB_USR "/dev/__parameters__/", labels[w]);
                mkdir_p(base);
            }
            for (int i = 0; i < 8; i++) {
                char path[384];
                path_join(path, base, "/"); scat(path, pnames[i]);
                int fd = open_wr(path);
                if (fd >= 0) {
                    SY3(46 /*ftruncate*/, fd, (i64)3 * 1024 * 1024, 0);
                    SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                    pcnt++;
                }
            }
        }
        char lb[80]; char nb[16]; u2s(nb, (u64)pcnt);
        scopy(lb, "param files="); scat(lb, nb); bootlog(lb);
    }

    /* private binderfs + symlinks (never Android's /dev/binder) */
    {
        i64 mb = mnt("binder", LAB_USR "/dev/binderfs", "binder", 0, 0, "mount private binderfs");
        if (mb == 0) {
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/binder"), 0);
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/hwbinder"), 0);
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/vndbinder"), 0);
            SY3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)(LAB_USR "/dev/binder"));
            SY3(SYS_symlinkat, (i64)"binderfs/hwbinder", AT_FDCWD, (i64)(LAB_USR "/dev/hwbinder"));
            SY3(SYS_symlinkat, (i64)"binderfs/vndbinder", AT_FDCWD, (i64)(LAB_USR "/dev/vndbinder"));
        }
    }

    /* H7 /data: isolated f2fs image; fallback to a bind of /data/h7-lab/shared */
    {
        char ddev[32];
        if (loop_n > 5) {
            scopy(ddev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[5]); scat(ddev, b); }
            if (mnt(ddev, LAB_USR "/data", "f2fs", 0, 0, "mount H7 data(f2fs)") != 0)
                mnt(LAB "/shared", LAB_USR "/data", 0, MS_BIND, 0, "bind data fallback");
        } else mnt(LAB "/shared", LAB_USR "/data", 0, MS_BIND, 0, "bind data fallback");
        if (loop_n > 6) {
            scopy(ddev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[6]); scat(ddev, b); }
            if (mnt(ddev, LAB_USR "/metadata", "ext4", 0, 0, "mount H7 metadata(ext4)") != 0)
                mnt("tmpfs", LAB_USR "/metadata", "tmpfs", 0, "size=16m", "metadata fallback");
        } else mnt("tmpfs", LAB_USR "/metadata", "tmpfs", 0, "size=16m", "metadata fallback");
    }
    /* persistent lab logs visible inside the H7 root too */
    mnt(LAB_LOGS, LAB_USR "/log/lab", 0, MS_BIND, 0, "bind lab logs");

    /* deterministic overlay-upper seeding: /data/h7-lab/upper-seed/MANIFEST lists
     * every file (relative path). This replaces the recursive walk, which was
     * unreliable on this f2fs/toybox combination. */
    {
        const char *seed = LAB "/upper-seed";
        const char *upper = LAB "/ovl/upper";
        char mpath[256]; path_join(mpath, seed, "/MANIFEST");
        i64 mcnt = 0;
        int mf = open_rd(mpath);
        if (mf >= 0) {
            static char mb[65536];
            i64 mn = SY3(SYS_read, mf, (i64)mb, sizeof(mb) - 1);
            SY1(SYS_close, mf);
            if (mn > 0) {
                mb[mn] = 0;
                i64 i = 0;
                while (i < mn) {
                    /* one relative path per line */
                    i64 j = i;
                    while (j < mn && mb[j] != '\n') j++;
                    if (j > i) {
                        char rel[320]; i64 rl = j - i;
                        if (rl > 300) rl = 300;
                        for (i64 z = 0; z < rl; z++) rel[z] = mb[i + z];
                        rel[rl] = 0;
                        char src[420], dst[420];
                        path_join(src, seed, "/"); scat(src, rel);
                        path_join(dst, upper, "/"); scat(dst, rel);
                        /* create parent dirs of dst */
                        char dir[420];
                        scopy(dir, dst);
                        i64 dl = slen(dir);
                        for (i64 z = dl - 1; z > 0; z--) if (dir[z] == '/') { dir[z] = 0; break; }
                        mkdir_p(dir);
                        if (copy_file(src, dst) > 0) mcnt++;
                    }
                    i = j + 1;
                }
            }
        }
        char lb[96]; char nb[24]; u2s(nb, (u64)mcnt);
        scopy(lb, "seeded files (manifest)="); scat(lb, nb); bootlog(lb);
    }

    /* H7 init exposes parameter workspaces under /dev/__parameters__:
     *   <workspace>/<name> where workspace derives from the SELinux label.
     * samgr mmaps these files (sizes up to 2 MiB), so they must be sparse-sized
     * rather than empty, and the workspace dir must exist. */
    {
        const char *pnames[8] = {
            "param_selinux", "param_sec_dac", "param_dac", "param_log",
            "param_sandbox", "param_sched", "param_control", "param_default"
        };
        const char *labels[3] = {
            "u:object_r:default_param:s0",
            "u:object_r:system_param:s0",
            "u:object_r:param_service:s0"
        };
        mkdir_p(LAB_USR "/dev/__parameters__");
        i64 pcnt = 0;
        for (int w = -1; w < 3; w++) {
            char base[256];
            if (w < 0) scopy(base, LAB_USR "/dev/__parameters__");
            else {
                path_join(base, LAB_USR "/dev/__parameters__/", labels[w]);
                mkdir_p(base);
            }
            for (int i = 0; i < 8; i++) {
                char path[384];
                path_join(path, base, "/"); scat(path, pnames[i]);
                int fd = open_wr(path);
                if (fd >= 0) {
                    SY3(46 /*ftruncate*/, fd, (i64)3 * 1024 * 1024, 0);
                    SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                    pcnt++;
                }
            }
        }
        char lb[80]; char nb[16]; u2s(nb, (u64)pcnt);
        scopy(lb, "param files="); scat(lb, nb); bootlog(lb);
    }

    /* private binderfs + symlinks (never Android's /dev/binder) */
    {
        i64 mb = mnt("binder", LAB_USR "/dev/binderfs", "binder", 0, 0, "mount private binderfs");
        if (mb == 0) {
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/binder"), 0);
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/hwbinder"), 0);
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/vndbinder"), 0);
            SY3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)(LAB_USR "/dev/binder"));
            SY3(SYS_symlinkat, (i64)"binderfs/hwbinder", AT_FDCWD, (i64)(LAB_USR "/dev/hwbinder"));
            SY3(SYS_symlinkat, (i64)"binderfs/vndbinder", AT_FDCWD, (i64)(LAB_USR "/dev/vndbinder"));
        }
    }

    /* H7 /data: isolated f2fs image; fallback to a bind of /data/h7-lab/shared */
    {
        char ddev[32];
        if (loop_n > 5) {
            scopy(ddev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[5]); scat(ddev, b); }
            if (mnt(ddev, LAB_USR "/data", "f2fs", 0, 0, "mount H7 data(f2fs)") != 0)
                mnt(LAB "/shared", LAB_USR "/data", 0, MS_BIND, 0, "bind data fallback");
        } else mnt(LAB "/shared", LAB_USR "/data", 0, MS_BIND, 0, "bind data fallback");
        if (loop_n > 6) {
            scopy(ddev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[6]); scat(ddev, b); }
            if (mnt(ddev, LAB_USR "/metadata", "ext4", 0, 0, "mount H7 metadata(ext4)") != 0)
                mnt("tmpfs", LAB_USR "/metadata", "tmpfs", 0, "size=16m", "metadata fallback");
        } else mnt("tmpfs", LAB_USR "/metadata", "tmpfs", 0, "size=16m", "metadata fallback");
    }
    /* persistent lab logs visible inside the H7 root too */
    mnt(LAB_LOGS, LAB_USR "/log/lab", 0, MS_BIND, 0, "bind lab logs");

    /* seed the overlay upper with the host-provided tree:
     *  - platformsdk symlink targets as real files (erofs symlink reset fix)
     *  - H7 init bootfail / load_policy stubs (same files the recovery image used) */
    {
        static char stack[8][256];
        int sp = 0;
        scopy(stack[0], LAB "/upper-seed");
        int sd = 0;
        i64 scnt = 0;
        while (sp >= 0) {
            char cur[256];
            scopy(cur, stack[sp--]);
            int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)cur, O_RDONLY, 0);
            if (df < 0) continue;
            static char db[8192];
            for (;;) {
                i64 n = SY3(SYS_getdents64, df, (i64)db, sizeof(db) - 1);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short rl = *(unsigned short *)(db + off + 16);
                    unsigned char dt = *(unsigned char *)(db + off + 18);
                    const char *nm = db + off + 19;
                    if (nm[0] && nm[0] != '.') {
                        char src[320], dst[320];
                        path_join(src, cur, "/"); scat(src, nm);
                        path_join(dst, LAB "/ovl/upper", src + slen(LAB "/upper-seed"));
                        if (dt == 4 /*DT_DIR*/) {
                            mkdir_p(dst);
                            if (sd < 7) { scopy(stack[++sd], src); }
                        } else if (dt == 8 /*DT_REG*/ || dt == 0) {
                            if (copy_file(src, dst) > 0) scnt++;
                        }
                    }
                    off += rl;
                }
            }
            SY1(SYS_close, df);
        }
        char lb[80]; char nb[24]; u2s(nb, (u64)scnt);
        scopy(lb, "seeded upper files="); scat(lb, nb);
        bootlog(lb);
        /* explicit stubs (deterministic; the recursive walk has been flaky for these) */
        {
            const char *rel[5] = {
                "/system/lib64/init/libinit_bootDetector.z.so",
                "/system/lib64/kick_pid1.so",
                "/system/lib64/libload_policy.z.so",
                "/system/lib64/reboot_trap.so",
                "/system/lib64/trace_lite.so"
            };
            mkdir_p(LAB "/ovl/upper/system/lib64");
            mkdir_p(LAB "/ovl/upper/system/lib64/init");
            i64 extra = 0;
            for (int i = 0; i < 5; i++) {
                char sp[320], dp[320];
                path_join(sp, LAB "/upper-seed", rel[i]);
                path_join(dp, LAB "/ovl/upper", rel[i]);
                if (copy_file(sp, dp) > 0) extra++;
            }
            char lb2[80]; char nb2[16]; u2s(nb2, (u64)extra);
            scopy(lb2, "seeded stubs="); scat(lb2, nb2); bootlog(lb2);
        }
    }

    /* H7 init exposes parameter workspaces under /dev/__parameters__:
     *   <workspace>/<name> where workspace derives from the SELinux label.
     * samgr mmaps these files (sizes up to 2 MiB), so they must be sparse-sized
     * rather than empty, and the workspace dir must exist. */
    {
        const char *pnames[8] = {
            "param_selinux", "param_sec_dac", "param_dac", "param_log",
            "param_sandbox", "param_sched", "param_control", "param_default"
        };
        const char *labels[3] = {
            "u:object_r:default_param:s0",
            "u:object_r:system_param:s0",
            "u:object_r:param_service:s0"
        };
        mkdir_p(LAB_USR "/dev/__parameters__");
        i64 pcnt = 0;
        for (int w = -1; w < 3; w++) {
            char base[256];
            if (w < 0) scopy(base, LAB_USR "/dev/__parameters__");
            else {
                path_join(base, LAB_USR "/dev/__parameters__/", labels[w]);
                mkdir_p(base);
            }
            for (int i = 0; i < 8; i++) {
                char path[384];
                path_join(path, base, "/"); scat(path, pnames[i]);
                int fd = open_wr(path);
                if (fd >= 0) {
                    SY3(46 /*ftruncate*/, fd, (i64)3 * 1024 * 1024, 0);
                    SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                    pcnt++;
                }
            }
        }
        char lb[80]; char nb[16]; u2s(nb, (u64)pcnt);
        scopy(lb, "param files="); scat(lb, nb); bootlog(lb);
    }

    /* private binderfs + symlinks (never Android's /dev/binder) */
    {
        i64 mb = mnt("binder", LAB_USR "/dev/binderfs", "binder", 0, 0, "mount private binderfs");
        if (mb == 0) {
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/binder"), 0);
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/hwbinder"), 0);
            SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/vndbinder"), 0);
            SY3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)(LAB_USR "/dev/binder"));
            SY3(SYS_symlinkat, (i64)"binderfs/hwbinder", AT_FDCWD, (i64)(LAB_USR "/dev/hwbinder"));
            SY3(SYS_symlinkat, (i64)"binderfs/vndbinder", AT_FDCWD, (i64)(LAB_USR "/dev/vndbinder"));
        }
    }

    /* H7 /data: isolated f2fs image; fallback to a bind of /data/h7-lab/shared */
    {
        char ddev[32];
        if (loop_n > 5) {
            scopy(ddev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[5]); scat(ddev, b); }
            if (mnt(ddev, LAB_USR "/data", "f2fs", 0, 0, "mount H7 data(f2fs)") != 0)
                mnt(LAB "/shared", LAB_USR "/data", 0, MS_BIND, 0, "bind data fallback");
        } else mnt(LAB "/shared", LAB_USR "/data", 0, MS_BIND, 0, "bind data fallback");
        if (loop_n > 6) {
            scopy(ddev, "/dev/block/loop"); { char b[16]; u2s(b, (u64)loop_idx[6]); scat(ddev, b); }
            if (mnt(ddev, LAB_USR "/metadata", "ext4", 0, 0, "mount H7 metadata(ext4)") != 0)
                mnt("tmpfs", LAB_USR "/metadata", "tmpfs", 0, "size=16m", "metadata fallback");
        } else mnt("tmpfs", LAB_USR "/metadata", "tmpfs", 0, "size=16m", "metadata fallback");
    }
    /* persistent lab logs visible inside the H7 root too */
    mnt(LAB_LOGS, LAB_USR "/log/lab", 0, MS_BIND, 0, "bind lab logs");

    /* the erofs symlink reset fix: seed the overlay upper with real files for the
     * platformsdk symlinks (device never reads those erofs targets) */
    {
        const char *seed = LAB "/upper-seed/system/lib64/platformsdk";
        const char *dst = LAB "/ovl/upper/system/lib64/platformsdk";
        mkdir_p(LAB "/ovl/upper/system");
        mkdir_p(LAB "/ovl/upper/system/lib64");
        mkdir_p(LAB "/ovl/upper/system/lib64/platformsdk");
        int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)seed, O_RDONLY, 0);
        i64 scnt = 0;
        if (df >= 0) {
            static char db[8192];
            for (;;) {
                i64 n = SY3(SYS_getdents64, df, (i64)db, sizeof(db) - 1);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short rl = *(unsigned short *)(db + off + 16);
                    const char *nm2 = db + off + 19;
                    if (nm2[0] && nm2[0] != '.') {
                        char sp[320], dp[320];
                        path_join(sp, seed, "/"); scat(sp, nm2);
                        path_join(dp, dst, "/"); scat(dp, nm2);
                        if (copy_file(sp, dp) > 0) scnt++;
                    }
                    off += rl;
                }
            }
            SY1(SYS_close, df);
        }
        char lb[80]; char nb[24]; u2s(nb, (u64)scnt);
        scopy(lb, "seeded upper files="); scat(lb, nb);
        bootlog(lb);
    }
    {
        const char *ud = LAB "/ovl/upper/system/lib64/platformsdk";
        int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)ud, O_RDONLY, 0);
        i64 cnt = 0;
        if (df >= 0) {
            static char db[4096];
            for (;;) {
                i64 n = SY3(SYS_getdents64, df, (i64)db, sizeof(db) - 1);
                if (n <= 0) break;
                i64 off = 0;
                while (off < n) {
                    unsigned short rl = *(unsigned short *)(db + off + 16);
                    const char *nm2 = db + off + 19;
                    if (nm2[0] && nm2[0] != '.') cnt++;
                    off += rl;
                }
            }
            SY1(SYS_close, df);
        }
        char lb[80]; char nb[24]; u2s(nb, (u64)cnt);
        scopy(lb, "upper platformsdk files="); scat(lb, nb);
        bootlog(lb);
    }

    sup_ready = 1;
    status_write("ready");
    bootlog("LAB READY");
    return 0;
}

static void sup_reap(void)
{
    for (;;) {
        int st = 0;
        i64 w = SY4(SYS_wait4, -1, (i64)&st, 1 /*WNOHANG*/, 0);
        if (w <= 0) break;
    }
}

static int cmd_up(void)
{
    if (sup_alive()) { print2("lab already up", 0); return 0; }
    mkdir_p(LAB_LOGS); mkdir_p(LAB_RUN);
    i64 pid = SY6(SYS_clone, 17 /*SIGCHLD*/, 0, 0, 0, 0, 0); /* clone(SIGCHLD) == fork */
    if (pid < 0) { print2("fork failed", 0); return 1; }
    if (pid > 0) {
        /* parent: wait until status ready/failed (up to ~20s) then print */
        for (int i = 0; i < 200; i++) {
            char st[128];
            i64 n = read_file(LAB_STATUS, st, sizeof(st));
            if (n > 0 && (sncmp(st, "ready", 5) == 0 || sncmp(st, "failed", 6) == 0)) break;
            struct { i64 s, ns; } ts; ts.s = 0; ts.ns = 100 * 1000 * 1000;
            SY3(SYS_nanosleep, (i64)&ts, 0, 0);
        }
        char st[256];
        if (read_file(LAB_STATUS, st, sizeof(st)) > 0) { writes(1, "status: "); writes(1, st); }
        else writes(1, "status: unknown" NL);
        char lp[64]; scopy(lp, LAB_RUN "/supervisor.pid");
        char b[32]; i64 n = read_file(lp, b, sizeof(b)); if (n > 0) { writes(1, "supervisor pid: "); write_n(1, b, n); }
        /* print boot log tail */
        int fd = open_rd(LAB_LOGS "/lab-boot.log");
        if (fd >= 0) {
            static char buf[8192]; i64 n2 = SY3(SYS_read, fd, (i64)buf, sizeof(buf) - 1);
            SY1(SYS_close, fd);
            if (n2 > 0) { buf[n2] = 0; writes(1, "--- lab boot log ---" NL); writes(1, buf); }
        }
        return 0;
    }
    /* child: become the supervisor daemon */
    SY3(SYS_prctl, PR_SET_CHILD_SUBREAPER, 1, 0);
    SY1(SYS_setsid, 0);
    {
        int dn = open_rd("/dev/null");
        if (dn >= 0) { SY3(24, dn, 0, 0); SY3(24, dn, 1, 0); SY3(24, dn, 2, 0); if (dn > 2) SY1(SYS_close, dn); }
    }
    int devnull = open_rd("/dev/null");
    (void)devnull;
    if (setup_lab() != 0) { SY1(SYS_exit_group, 1); }
    {
        char b[32]; u2s(b, (u64)uuid_pid());
        int fd = open_wr(LAB_RUN "/supervisor.pid");
        if (fd >= 0) { writes(fd, b); writes(fd, NL); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
    }
    for (;;) {
        struct { i64 s, ns; } ts; ts.s = 1; ts.ns = 0;
        SY3(SYS_nanosleep, (i64)&ts, 0, 0);
        sup_reap();
        /* keep running */
    }
    return 0;
}

/* enter the lab mount namespace (and set pid-ns for children) */
static i64 enter_lab(void)
{
    i64 pid = read_sup_pid();
    if (pid <= 0) { print2("lab is down (no supervisor pid)", 0); return -1; }
    char p[64];
    scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(p, b); }
    static char mntns[80], pidns[80];
    scopy(mntns, p); scat(mntns, "/ns/mnt");
    scopy(pidns, p); scat(pidns, "/ns/pid");
    int mfd = open_rd(mntns);
    if (mfd < 0) { print2("cannot open lab mount ns (supervisor gone?)", 0); return -1; }
    i64 r = SY3(SYS_setns, mfd, CLONE_NEWNS, 0);
    SY1(SYS_close, mfd);
    if (r != 0) { print2("setns(mnt) failed", 0); return -1; }
    int pfd2 = open_rd(pidns);
    if (pfd2 >= 0) { SY3(SYS_setns, pfd2, CLONE_NEWPID, 0); SY1(SYS_close, pfd2); }
    return pid;
}

static char *envp_fixed[4];

static int run_in_lab(char *const *argv, const char *logpath, int background, const char *name)
{
    i64 sup = enter_lab();
    if (sup < 0) return 1;
    /* fork: child lands in the lab pid namespace (setns pid affects children only) */
    i64 pid = SY6(SYS_clone, 17 /*SIGCHLD*/, 0, 0, 0, 0, 0);
    if (pid < 0) { print2("fork failed", 0); return 1; }
    if (pid == 0) {
        /* child */
        if (logpath) {
            int lf = open_append(logpath);
            if (lf >= 0) { SY3(24, lf, 1, 0); SY3(24, lf, 2, 0); if (lf > 2) SY1(SYS_close, lf); }
        }
        SY1(SYS_chroot, (i64)LAB_USR);
        SY1(SYS_chdir, (i64)"/");
        SY3(SYS_execve, (i64)argv[0], (i64)argv, (i64)envp_fixed);
        writes(2, "exec failed: "); writes(2, argv[0]); writes(2, NL);
        SY1(SYS_exit_group, 127);
    }
    if (background) {
        char pf[128]; scopy(pf, LAB_RUN "/"); scat(pf, name); scat(pf, ".pid");
        int fd = open_wr(pf);
        if (fd >= 0) { char b[24]; u2s(b, (u64)pid); writes(fd, b); writes(fd, NL); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
        char b[64]; scopy(b, "started "); scat(b, name); scat(b, " pid "); { char nb[24]; u2s(nb, (u64)pid); scat(b, nb); }
        print2(b, 0);
        return 0;
    }
    int st = 0;
    SY4(SYS_wait4, pid, (i64)&st, 0, 0);
    return (int)((st >> 8) & 0xff);
}

static int lab_pids(int *out, int cap)
{
    int df = (int)SY4(SYS_openat, AT_FDCWD, (i64)"/proc", O_RDONLY, 0);
    if (df < 0) return 0;
    static char dbuf[8192];
    int n_out = 0;
    for (;;) {
        i64 n = SY3(SYS_getdents64, df, (i64)dbuf, sizeof(dbuf) - 1);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n && n_out < cap) {
            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
            const char *nm = dbuf + off + 19;
            int is_num = 1;
            for (const char *q = nm; *q; q++) if (*q < '0' || *q > '9') { is_num = 0; break; }
            if (is_num) {
                char p[80]; scopy(p, "/proc/"); scat(p, nm); scat(p, "/root");
                char link[128];
                i64 l = SY4(SYS_readlinkat, AT_FDCWD, (i64)p, (i64)link, 120);
                if (l > 0) {
                    link[l] = 0;
                    if (sncmp(link, LAB_USR, slen(LAB_USR)) == 0) {
                        i64 v = 0;
                        for (const char *q = nm; *q; q++) v = v * 10 + (*q - '0');
                        out[n_out++] = (int)v;
                    }
                }
            }
            off += reclen;
        }
    }
    SY1(SYS_close, df);
    return n_out;
}

static int cmd_down(void)
{
    int pids[256];
    int n = lab_pids(pids, 256);
    for (int i = 0; i < n; i++) SY2(SYS_kill, pids[i], SIGKILL);
    i64 sup = read_sup_pid();
    if (sup > 0) { SY2(SYS_kill, sup, SIGTERM); SY2(SYS_kill, sup, SIGKILL); }
    /* detach loop devices recorded by the supervisor (works even after SIGKILL) */
    char b[128];
    i64 ln = read_file(LAB_LOOPS, b, sizeof(b));
    if (ln > 0) {
        i64 v = 0; int seen = 0;
        for (i64 i = 0; i <= ln; i++) {
            char c = (i < ln) ? b[i] : ' ';
            if (c >= '0' && c <= '9') { v = v * 10 + (c - '0'); seen = 1; }
            else if (seen) {
                char lp[48]; scopy(lp, "/dev/block/loop"); { char nb[16]; u2s(nb, (u64)v); scat(lp, nb); }
                int fd = (int)SY4(SYS_openat, AT_FDCWD, (i64)lp, O_RDWR, 0);
                if (fd >= 0) { SY3(SYS_ioctl, fd, 0x4C01, 0); SY1(SYS_close, fd); }
                v = 0; seen = 0;
            }
        }
        SY3(SYS_unlinkat, AT_FDCWD, (i64)LAB_LOOPS, 0);
    }
    SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_RUN "/supervisor.pid"), 0);
    SY3(SYS_unlinkat, AT_FDCWD, (i64)LAB_STATUS, 0);
    print2("lab down", 0);
    return 0;
}

static int cmd_status(void)
{
    i64 sup = read_sup_pid();
    char b[64]; scopy(b, "supervisor pid: "); { char nb[24]; i2s(nb, sup); scat(b, nb); } print2(b, 0);
    print2(sup_alive() ? "alive: yes" : "alive: no", 0);
    char st[128]; if (read_file(LAB_STATUS, st, sizeof(st)) > 0) { writes(1, "status: "); writes(1, st); }
    int pids[128]; int n = lab_pids(pids, 128);
    char c[64]; scopy(c, "lab processes: "); { char nb[16]; u2s(nb, (u64)n); scat(c, nb); } print2(c, 0);
    return 0;
}

static int cmd_ps(void)
{
    int pids[256];
    int n = lab_pids(pids, 256);
    for (int i = 0; i < n; i++) {
        char p[64], comm[64] = {0}, cmd[192] = {0};
        scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pids[i]); scat(p, b); }
        char tmp[80]; scopy(tmp, p); scat(tmp, "/comm"); read_file(tmp, comm, sizeof(comm));
        scopy(tmp, p); scat(tmp, "/cmdline"); i64 cl = read_file(tmp, cmd, 160);
        for (i64 k = 0; k < cl; k++) if (cmd[k] == 0) cmd[k] = ' ';
        char line[256]; scopy(line, ""); { char nb[16]; u2s(nb, (u64)pids[i]); scat(line, nb); }
        scat(line, "  "); scat(line, comm); scat(line, "  "); scat(line, cmd);
        print2(line, 0);
    }
    return 0;
}

static int cmd_tail(char *name, int lines)
{
    if (!name) { print2("usage: h7lab tail <name> [lines]", 0); return 1; }
    char path[160]; scopy(path, LAB_LOGS "/"); scat(path, name); scat(path, ".log");
    int fd = open_rd(path); if (fd < 0) { print2("no such log", 0); return 1; }
    static char buf[131072]; i64 n = SY3(SYS_read, fd, (i64)buf, sizeof(buf) - 1);
    SY1(SYS_close, fd);
    if (n <= 0) return 0;
    buf[n] = 0;
    /* count lines */
    i64 count = 1; for (i64 i = 0; i < n; i++) if (buf[i] == '\n') count++;
    i64 skip = count - lines; if (skip < 0) skip = 0;
    i64 i = 0; while (skip > 0 && i < n) { if (buf[i] == '\n') skip--; i++; }
    write_n(1, buf + i, n - i);
    return 0;
}

static int cmd_stop(const char *name)
{
    char pf[160]; scopy(pf, LAB_RUN "/"); scat(pf, name); scat(pf, ".pid");
    char b[32]; i64 n = read_file(pf, b, sizeof(b));
    if (n <= 0) { print2("no such process", 0); return 1; }
    i64 v = 0, seen = 0;
    for (i64 i = 0; i < n; i++) { if (b[i] >= '0' && b[i] <= '9') { v = v * 10 + (b[i] - '0'); seen = 1; } else if (seen) break; }
    if (seen) { SY2(SYS_kill, v, SIGTERM); SY2(SYS_kill, v, SIGKILL); }
    SY3(SYS_unlinkat, AT_FDCWD, (i64)pf, 0);
    print2("stopped", 0);
    return 0;
}

static char *build_argv(char *const *in, char **out, int max, int extra, char *const *ext)
{
    int n = 0;
    for (int i = 0; i < extra && n < max - 1; i++) out[n++] = ext[i];
    for (int i = 0; in[i] && n < max - 1; i++) out[n++] = in[i];
    out[n] = 0;
    return (char *)out;
}

static int spawn_argv(const char *name, char *const *argv)
{
    char logp[160]; scopy(logp, LAB_LOGS "/"); scat(logp, name); scat(logp, ".log");
    return run_in_lab(argv, logp, 1, name);
}

static int cmd_svc(const char *which)
{
    static char *samgr_av[] = { (char *)"/system/bin/samgr", 0 };
    static char *hdf_av[] = { (char *)"/system/bin/hdf_devmgr", 0 };
    static char *composer_av[] = { (char *)"/vendor/bin/hdf_devhost", (char *)"-i", (char *)"12", (char *)"-n", (char *)"composer_host", (char *)"-p", (char *)"-8", (char *)"-s", (char *)"2", 0 };
    static char *alloc_av[] = { (char *)"/vendor/bin/hdf_devhost", (char *)"-i", (char *)"11", (char *)"-n", (char *)"allocator_host", 0 };
    static char *render_av[] = { (char *)"/system/bin/render_service", 0 };
    int do_all = scmp(which, "all") == 0;
    if (do_all || scmp(which, "samgr") == 0) spawn_argv("samgr", samgr_av);
    if (do_all) { struct { i64 s, ns; } ts; ts.s = 1; ts.ns = 0; SY3(SYS_nanosleep, (i64)&ts, 0, 0); }
    if (do_all || scmp(which, "hdf") == 0) spawn_argv("hdf", hdf_av);
    if (do_all || scmp(which, "composer") == 0) spawn_argv("composer", composer_av);
    if (do_all || scmp(which, "allocator") == 0) spawn_argv("allocator", alloc_av);
    if (do_all) { struct { i64 s, ns; } ts; ts.s = 1; ts.ns = 0; SY3(SYS_nanosleep, (i64)&ts, 0, 0); }
    if (do_all || scmp(which, "render") == 0) spawn_argv("render", render_av);
    return 0;
}

static int cmd_exec(char *const *argv)
{
    if (!argv[0]) { print2("usage: h7lab exec <cmd> [args...]", 0); return 1; }
    return run_in_lab(argv, 0, 0, 0);
}


/* ---------- syscall tracer (PTRACE_SYSCALL) ---------- */
struct pregs { i64 r[31]; i64 sp; i64 pc; i64 pstate; };
struct piovec { void *base; i64 len; };

static const char *sysname(i64 nr)
{
    switch (nr) {
    case 25: return "fcntl"; case 29: return "ioctl"; case 39: return "umount2";
    case 40: return "mount"; case 49: return "chdir"; case 51: return "chroot";
    case 56: return "openat"; case 57: return "close"; case 61: return "getdents64";
    case 62: return "lseek"; case 63: return "read"; case 64: return "write";
    case 78: return "readlinkat"; case 79: return "fstatat"; case 82: return "fsync";
    case 93: return "exit"; case 94: return "exit_group"; case 98: return "futex";
    case 101: return "nanosleep"; case 117: return "ptrace"; case 129: return "kill";
    case 198: return "socket"; case 200: return "bind"; case 201: return "listen";
    case 202: return "accept"; case 203: return "connect"; case 206: return "sendto";
    case 207: return "recvfrom"; case 208: return "setsockopt"; case 209: return "getsockopt";
    case 210: return "shutdown"; case 211: return "sendmsg"; case 212: return "recvmsg";
    case 215: return "munmap"; case 220: return "clone"; case 221: return "execve";
    case 222: return "mmap"; case 226: return "mprotect"; case 278: return "getrandom";
    default: return "?";
    }
}

static int ptrace_regs(i64 pid, struct pregs *rg)
{
    struct piovec iov;
    iov.base = (void *)rg; iov.len = (i64)sizeof(*rg);
    for (i64 k = 0; k < (i64)sizeof(*rg); k++) ((char *)rg)[k] = 0;
    return (int)SY4(117 /*ptrace*/, 0x4204 /*PTRACE_GETREGSET*/, pid, 1 /*NT_PRSTATUS*/, (i64)&iov);
}

static i64 trace_mem_read(i64 pid, i64 addr, char *buf, i64 cap)
{
    static char mp[48]; static int mfd = -1;
    if (mfd < 0) {
        scopy(mp, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(mp, b); } scat(mp, "/mem");
        mfd = open_rd(mp);
    }
    if (mfd < 0 || addr <= 0x10000) return -1;
    i64 n = SY4(67 /*pread64*/, mfd, (i64)buf, cap - 1, addr);
    if (n <= 0) { SY1(SYS_close, mfd); mfd = -1; return -1; }
    buf[n] = 0;
    for (i64 i = 0; i < n; i++) if (buf[i] == 0) { n = i; break; }
    return n;
}

static void trace_emit(const char *tag, i64 nr, struct pregs *rg)
{
    char line[320]; int k = 0;
    const char *nm = sysname(nr);
    for (const char *q = tag; *q; q++) line[k++] = *q;
    line[k++] = ' ';
    for (const char *q = nm; *q; q++) line[k++] = *q;
    line[k++] = '(';
    for (int i = 0; i < 4; i++) {
        char nb[24]; i2s(nb, rg->r[i]);
        if (i) { line[k++] = ','; line[k++] = ' '; }
        for (const char *q = nb; *q; q++) line[k++] = *q;
    }
    line[k++] = ')'; line[k++] = '\n';
    write_n(1, line, k);
}


static int hexval(int c)
{
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

/* find the /proc/<pid>/maps line containing addr, print it */
static void maps_lookup(i64 pid, i64 addr)
{
    char p[48]; scopy(p, "/proc/"); { char b[24]; u2s(b, (u64)pid); scat(p, b); } scat(p, "/maps");
    static char buf[131072];
    i64 n = read_file(p, buf, sizeof(buf) - 1);
    if (n <= 0) { writes(1, "    maps: <unreadable>" NL); return; }
    i64 line = 0;
    for (i64 i = 0; i <= n; i++) {
        if (i == n || buf[i] == '\n') {
            i64 j = line;
            i64 lo = 0, hi = 0; int ok = 0, dash = 0;
            for (; j < i; j++) {
                int h = hexval((unsigned char)buf[j]);
                if (h >= 0) { if (!dash) lo = lo * 16 + h; else hi = hi * 16 + h; }
                else if (buf[j] == '-') dash = 1;
                else break;
            }
            if (dash && lo <= (u64)addr && (u64)addr < hi) ok = 1;
            if (ok) {
                writes(1, "    maps: ");
                write_n(1, buf + line, i - line);
                writes(1, NL);
                return;
            }
            line = i + 1;
        }
    }
    writes(1, "    maps: <no mapping found>" NL);
}

static int trace_siginfo(i64 pid, i64 *addr_out)
{
    char si[32];
    for (int i = 0; i < 32; i++) si[i] = 0;
    i64 r = SY4(117 /*ptrace*/, 0x4202 /*PTRACE_GETSIGINFO*/, pid, 0, (i64)si);
    if (r != 0) return -1;
    /* struct siginfo: si_signo@0, si_errno@4, si_code@8, pad@12, si_addr@16 */
    i64 addr = 0;
    for (int i = 0; i < 8; i++) ((char *)&addr)[i] = si[16 + i];
    *addr_out = addr;
    return 0;
}

static int cmd_trace(char *const *argv)
{
    if (!argv[0]) { print2("usage: h7lab trace <cmd> [args...]", 0); return 1; }
    i64 sup = enter_lab();
    if (sup < 0) return 1;
    i64 pid = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (pid == 0) {
        SY4(117, 0, 0, 0, 0);              /* PTRACE_TRACEME */
        SY2(SYS_kill, SY1(SYS_getpid, 0), 19 /*SIGSTOP*/);
        SY1(SYS_chroot, (i64)LAB_USR);
        SY1(SYS_chdir, (i64)"/");
        SY3(SYS_execve, (i64)argv[0], (i64)argv, (i64)envp_fixed);
        writes(2, "trace: exec failed\n");
        SY1(SYS_exit_group, 127);
    }
    int st = 0;
    SY4(SYS_wait4, pid, (i64)&st, 0, 0);
    struct pregs rg;
    i64 stops = 0, lines = 0;
    const i64 maxlines = 6000;
    for (;;) {
        SY4(117, 24 /*PTRACE_SYSCALL*/, pid, 0, 0);
        st = 0;
        i64 w = SY4(SYS_wait4, pid, (i64)&st, 0, 0);
        if (w <= 0) break;
        int stopped = ((st & 0xff) == 0x7f);
        if (!stopped) {
            char b[96]; scopy(b, "trace: child status 0x"); { char nb[24]; u2s(nb, (u64)st); scat(b, nb); } print2(b, 0);
            break;
        }
        int sig = (st >> 8) & 0xff;
        if (sig != 0 && sig != 5) {
            char b[96]; scopy(b, "trace: signal "); { char nb[16]; u2s(nb, (u64)sig); scat(b, nb); }
            i64 fa = 0;
            if (trace_siginfo(pid, &fa) == 0) {
                char ab[32]; scopy(ab, " addr=0x"); { char hb[24]; int k = 0; u64 v = (u64)fa; char t[16]; int tz = 0; if (!v) t[tz++] = '0'; while (v) { int d = (int)(v & 15); t[tz++] = (char)(d < 10 ? '0' + d : 'a' + d - 10); v >>= 4; } for (int x = 0; x < tz; x++) hb[k++] = t[tz - 1 - x]; hb[k] = 0; scat(ab, hb); }
                scat(b, ab);
                print2(b, 0);
                maps_lookup(pid, fa);
            } else print2(b, 0);
            SY2(SYS_kill, pid, 9);
            break;
        }
        if (ptrace_regs(pid, &rg) != 0) continue;
        i64 entry = (stops % 2) == 0;
        stops++;
        if (entry) {
            i64 nr = rg.r[8];
            if (lines < maxlines) trace_emit("SYSCALL", nr, &rg);
            lines++;
            if (nr == 56 || nr == 221 || nr == 78) {
                char sb[160];
                if (trace_mem_read(pid, rg.r[1], sb, sizeof(sb)) > 0) {
                    writes(1, "    path: "); writes(1, sb); writes(1, NL);
                }
            } else if (nr == 203) {
                char sa[160];
                if (trace_mem_read(pid, rg.r[1], sa, sizeof(sa)) > 2) {
                    if ((unsigned char)sa[0] == 1 /*AF_UNIX*/) { writes(1, "    sun_path: "); writes(1, sa + 2); writes(1, NL); }
                }
            }
        }
    }
    char b[96]; scopy(b, "trace: done, syscalls="); { char nb[24]; u2s(nb, (u64)(lines)); scat(b, nb); } print2(b, 0);
    return 0;
}


/* ---------- boot H7 init as PID1 in a fresh pid namespace ---------- */

static int cmd_size(char *const *argv)
{
    if (!argv[0]) { print2("usage: h7lab size <path>", 0); return 1; }
    if (enter_lab() < 0) return 1;
    static char st[128];
    i64 r = SY4(79 /*fstatat*/, AT_FDCWD, (i64)argv[0], (i64)st, 0);
    if (r != 0) { print2("size: stat failed", 0); return 1; }
    i64 sz = 0;
    for (int i = 0; i < 8; i++) ((char *)&sz)[i] = st[48 + i]; /* aarch64 struct stat: st_size@48 */
    char b[96]; scopy(b, "size="); { char nb[24]; i2s(nb, sz); scat(b, nb); scat(b, "  "); }
    scat(b, argv[0]);
    print2(b, 0);
    return 0;
}

/* ---------- traced H7 init boot ---------- */
static i64 g_init_log = -2;

static void initlog(const char *tag, i64 n, i64 a, i64 b, i64 c, i64 d, i64 e)
{
    if (g_init_log == -2) g_init_log = open_wr("/data/h7-lab/logs/init-syscalls.log");
    if (g_init_log < 0) return;
    char buf[200]; int k = 0;
    for (const char *q = tag; *q; q++) buf[k++] = *q;
    i64 vals[6]; vals[0] = n; vals[1] = a; vals[2] = b; vals[3] = c; vals[4] = d; vals[5] = e;
    for (int i = 0; i < 6; i++) {
        buf[k++] = ' ';
        char nb[24]; i2s(nb, vals[i]);
        for (const char *q = nb; *q; q++) buf[k++] = *q;
    }
    buf[k++] = '\n';
    SY3(SYS_write, g_init_log, (i64)buf, k);
    SY1(SYS_fsync, g_init_log);
}

static int init_ptrace_regs(i64 pid, struct pregs *rg)
{
    struct piovec iov;
    iov.base = (void *)rg; iov.len = (i64)sizeof(*rg);
    for (i64 k = 0; k < (i64)sizeof(*rg); k++) ((char *)rg)[k] = 0;
    return (int)SY4(117, 0x4204, pid, 1, (i64)&iov);
}

static int init_ptrace_setregs(i64 pid, struct pregs *rg)
{
    struct piovec iov;
    iov.base = (void *)rg; iov.len = (i64)sizeof(*rg);
    return (int)SY4(117, 0x4205 /*PTRACE_SETREGSET*/, pid, 1, (i64)&iov);
}

/* tracer daemon: T (Android pid ns) -> G (PID1 of a new pid ns) */
static void traced_init_daemon(void)
{
    SY1(SYS_setsid, 0);
    {
        int dn = open_rd("/dev/null");
        if (dn >= 0) { SY3(24, dn, 0, 0); SY3(24, dn, 1, 0); SY3(24, dn, 2, 0); if (dn > 2) SY1(SYS_close, dn); }
    }
    g_init_log = open_wr("/data/h7-lab/logs/init-syscalls.log");
    initlog("DAEMON start", 0, 0, 0, 0, 0, 0);
    SY1(SYS_unshare, CLONE_NEWPID);
    i64 g = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (g == 0) {
        /* PID 1 */
        SY4(117, 0, 0, 0, 0); /* PTRACE_TRACEME */
        initlog("G traceme", 0, 0, 0, 0, 0, 0);
        SY2(SYS_kill, SY1(SYS_getpid, 0), 19 /*SIGSTOP*/);
        initlog("G resumed", 0, 0, 0, 0, 0, 0);
        i64 r1 = SY2(SYS_umount2, (i64)(LAB_USR "/proc"), 2);
        i64 r2 = SY6(SYS_mount, (i64)"proc", (i64)(LAB_USR "/proc"), (i64)"proc", 0, 0, 0);
        int lf = open_wr("/data/h7-lab/logs/h7-init.out");
        if (lf >= 0) { SY3(24, lf, 1, 0); SY3(24, lf, 2, 0); if (lf > 2) SY1(SYS_close, lf); }
        i64 r3 = SY1(SYS_chroot, (i64)LAB_USR);
        i64 r4 = SY1(SYS_chdir, (i64)"/");
        initlog("G steps", r1, r2, r3, r4, 0, 0);
        char *av[4]; av[0] = (char *)"/bin/init"; av[1] = (char *)"--second-stage"; av[2] = (char *)"20000000"; av[3] = 0;
        SY3(SYS_execve, (i64)av[0], (i64)av, (i64)envp_fixed);
        i64 ev = SY1(SYS_getpid, 0);
        initlog("G exec failed", ev, 0, 0, 0, 0, 0);
        SY1(SYS_exit_group, 127);
    }
    int st = 0;
    SY4(SYS_wait4, g, (i64)&st, 0, 0);
    initlog("G pid", g, 0, 0, 0, 0, 0);
    struct pregs rg;
    int entry = 1;
    i64 count = 0;
    for (;;) {
        SY4(117, 24 /*PTRACE_SYSCALL*/, g, 0, 0);
        st = 0;
        i64 w = SY4(SYS_wait4, g, (i64)&st, 0, 0);
        if (w <= 0) { initlog("WAITFAIL", w, 0, 0, 0, 0, 0); break; }
        if (((st & 0xff) != 0x7f)) { initlog("G exit status", st, 0, 0, 0, 0, 0); break; }
        int sig = (st >> 8) & 0xff;
        if (sig != 0 && sig != 5 && sig != 19) initlog("SIGNAL", sig, 0, 0, 0, 0, 0);
        if (init_ptrace_regs(g, &rg) != 0) continue;
        if (sig == 0) {
            if (entry) {
                i64 nr = rg.r[8];
                count++;
                if (nr == 142 /*reboot*/ || nr == 104 /*kexec_load*/ || nr == 294 /*kexec_file_load*/
                    || nr == 105 /*init_module*/ || nr == 106 /*delete_module*/) {
                    initlog("SKIP", nr, rg.r[0], rg.r[1], rg.r[2], rg.r[3], rg.r[4]);
                    rg.r[8] = (i64)-1; /* -1 -> -ENOSYS, do not execute */
                    init_ptrace_setregs(g, &rg);
                } else if (count < 20000) {
                    initlog("S", nr, rg.r[0], rg.r[1], rg.r[2], rg.r[3], rg.r[4]);
                }
            }
            entry = !entry;
        }
    }
    initlog("DAEMON end", count, 0, 0, 0, 0, 0);
    SY1(SYS_exit_group, 0);
}

static int cmd_init(void)
{
    if (!sup_alive()) { print2("lab is down (run: h7lab up)", 0); return 1; }
    if (enter_lab() < 0) return 1;

    /* /dev/kmsg -> FIFO so init's logs can be captured */
    SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), 0);
    SY4(SYS_mknodat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), 0010000 /*S_IFIFO*/ | 0600, 0);

    /* fake /proc/cmdline with selinux=permissive */
    {
        static char cl[2048];
        i64 n = read_file("/proc/cmdline", cl, sizeof(cl) - 1);
        if (n > 0) {
            static char out[2200];
            i64 k = 0;
            for (i64 i = 0; i < n; i++) {
                if (cl[i] == 's' && i + 28 <= n && sncmp(cl + i, "selinux=enforcing", 17) == 0) {
                    const char *rep = "selinux=permissive";
                    for (int z = 0; rep[z] && k < 2100; z++) out[k++] = rep[z];
                    i += 17;
                } else if (cl[i] == 'b' && i + 24 <= n && sncmp(cl + i, "boot_detector_enable=1", 22) == 0) {
                    const char *rep = "boot_detector_enable=0";
                    for (int z = 0; rep[z] && k < 2100; z++) out[k++] = rep[z];
                    i += 21;
                } else out[k++] = cl[i];
            }
            out[k] = 0;
            int fd = open_wr("/data/h7-lab/logs/fake-cmdline");
            if (fd >= 0) { writes(fd, out); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
            SY6(SYS_mount, (i64)"/data/h7-lab/logs/fake-cmdline",
                (i64)(LAB_USR "/proc/cmdline"), 0, MS_BIND, 0, 0);
        }
    }

    /* FIFO reader: drain to /data/h7-lab/logs/h7-kmsg.log */
    i64 rd = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (rd == 0) {
        int dn = open_rd("/dev/null");
        if (dn >= 0) { SY3(24, dn, 0, 0); SY3(24, dn, 1, 0); SY3(24, dn, 2, 0); if (dn > 2) SY1(SYS_close, dn); }
        int rf = (int)SY4(SYS_openat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), O_RDONLY, 0);
        int lf = open_wr("/data/h7-lab/logs/h7-kmsg.log");
        if (rf >= 0) {
            static char b[8192];
            for (;;) {
                i64 n = SY3(SYS_read, rf, (i64)b, sizeof(b));
                if (n > 0) { if (lf >= 0) { SY3(SYS_write, lf, (i64)b, n); SY1(SYS_fsync, lf); } }
                else {
                    struct { i64 s, ns; } ts; ts.s = 0; ts.ns = 150 * 1000 * 1000;
                    SY3(SYS_nanosleep, (i64)&ts, 0, 0);
                }
            }
        }
        SY1(SYS_exit_group, 0);
    }

    /* create harmless files used as fake proc nodes */
    {
        int nf = open_wr("/data/h7-lab/logs/null");
        if (nf >= 0) SY1(SYS_close, nf);
    }

    /* untraced PID1 init: new pid namespace, fresh proc, fake sysrq-trigger */
    i64 pid = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (pid == 0) {
        SY1(SYS_unshare, CLONE_NEWPID);
        i64 gg = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
        if (gg > 0) SY1(SYS_exit_group, 0);
        /* PID 1 in the new namespace */
        SY2(SYS_umount2, (i64)(LAB_USR "/proc"), 2 /*MNT_DETACH*/);
        SY6(SYS_mount, (i64)"proc", (i64)(LAB_USR "/proc"), (i64)"proc", 0, 0, 0);
        /* neutralize bootfail's kernel-crash trigger */
        SY6(SYS_mount, (i64)"/data/h7-lab/logs/null",
            (i64)(LAB_USR "/proc/sysrq-trigger"), 0, MS_BIND, 0, 0);
        int lf = open_wr("/data/h7-lab/logs/h7-init.out");
        if (lf >= 0) { SY3(24, lf, 1, 0); SY3(24, lf, 2, 0); if (lf > 2) SY1(SYS_close, lf); }
        SY1(SYS_chroot, (i64)LAB_USR);
        SY1(SYS_chdir, (i64)"/");
        char *av[4];
        av[0] = (char *)"/bin/init";
        av[1] = (char *)"--second-stage";
        av[2] = (char *)"20000000";
        av[3] = 0;
        SY3(SYS_execve, (i64)av[0], (i64)av, (i64)envp_fixed);
        int ef = open_wr("/data/h7-lab/logs/h7-init.out");
        if (ef >= 0) { writes(ef, "init exec failed\n"); SY1(SYS_close, ef); }
        SY1(SYS_exit_group, 127);
    }
    {
        int fd = open_wr("/data/h7-lab/run/init.pid");
        if (fd >= 0) { char b[24]; u2s(b, (u64)pid); writes(fd, b); writes(fd, NL); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
        char b[64]; scopy(b, "h7 init started pid "); { char nb[24]; u2s(nb, (u64)pid); scat(b, nb); }
        print2(b, 0);
    }
    return 0;
}

/* ---------- entry ---------- */
static char *g_argv[64];
static int g_argc;

__attribute__((used, noinline)) void cstart(long *sp)
{
    g_argc = (int)sp[0];
    g_argv[0] = (char *)0;
    for (int i = 0; i < g_argc && i < 63; i++) g_argv[i] = (char *)sp[1 + i];
    g_argv[g_argc < 63 ? g_argc : 63] = 0;

    envp_fixed[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
    envp_fixed[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
    envp_fixed[2] = (char *)"HOME=/";
    envp_fixed[3] = (char *)0;

    if (g_argc < 2) {
        writes(1, "h7lab: Android-side H7 lab\n"
                  "commands: up down status ps exec spawn stop tail svc killall sh mounts shadow trace init size\n");
        SY1(SYS_exit_group, 1);
    }
    const char *cmd = g_argv[1];
    int rc = 0;
    if (scmp(cmd, "up") == 0) rc = cmd_up();
    else if (scmp(cmd, "down") == 0) rc = cmd_down();
    else if (scmp(cmd, "status") == 0) rc = cmd_status();
    else if (scmp(cmd, "ps") == 0) rc = cmd_ps();
    else if (scmp(cmd, "exec") == 0) rc = cmd_exec(&g_argv[2]);
    else if (scmp(cmd, "spawn") == 0) {
        if (!g_argv[2] || !g_argv[3]) { print2("usage: h7lab spawn <name> <cmd> [args...]", 0); rc = 1; }
        else rc = spawn_argv(g_argv[2], &g_argv[3]);
    } else if (scmp(cmd, "stop") == 0) rc = cmd_stop(g_argv[2] ? g_argv[2] : "");
    else if (scmp(cmd, "tail") == 0 || scmp(cmd, "log") == 0) {
        int lines = 60;
        if (g_argv[3]) { lines = 0; for (const char *p = g_argv[3]; *p >= '0' && *p <= '9'; p++) lines = lines * 10 + (*p - '0'); if (lines <= 0) lines = 60; }
        rc = cmd_tail(g_argv[2], lines);
    } else if (scmp(cmd, "svc") == 0) rc = cmd_svc(g_argv[2] ? g_argv[2] : "all");
    else if (scmp(cmd, "devmode") == 0) {
        const char *v = g_argv[2] ? g_argv[2] : "safe";
        int fd = open_wr(LAB "/devmode");
        if (fd >= 0) { writes(fd, v); writes(fd, "\n"); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
        writes(1, "devmode="); writes(1, v); writes(1, " (restart lab: down; up)" NL);
    }
    else if (scmp(cmd, "shadow") == 0) {
        i64 sup = enter_lab();
        (void)sup;
        rc = (int)shadow_platformsdk();
    }
    else if (scmp(cmd, "mounts") == 0) {
        char p[64]; scopy(p, "/proc/"); { char b[24]; i2s(b, read_sup_pid()); scat(p, b); } scat(p, "/mountinfo");
        int fd = open_rd(p);
        if (fd < 0) { print2("lab is down", 0); rc = 1; }
        else {
            static char buf[65536]; i64 n = SY3(SYS_read, fd, (i64)buf, sizeof(buf) - 1);
            SY1(SYS_close, fd);
            if (n > 0) { buf[n] = 0; write_n(1, buf, n); }
        }
    }
    else if (scmp(cmd, "trace") == 0) rc = cmd_trace(&g_argv[2]);
    else if (scmp(cmd, "init") == 0) rc = cmd_init();
    else if (scmp(cmd, "size") == 0) rc = cmd_size(&g_argv[2]);
    else if (scmp(cmd, "killall") == 0) {
        int pids[256]; int n = lab_pids(pids, 256);
        for (int i = 0; i < n; i++) SY2(SYS_kill, pids[i], SIGKILL);
        char b[64]; scopy(b, "killed "); { char nb[16]; u2s(nb, (u64)n); scat(b, nb); } print2(b, 0);
    } else if (scmp(cmd, "sh") == 0) {
        static char *sh_av[8];
        sh_av[0] = (char *)"/system/bin/sh";
        int n = 1;
        for (int i = 2; i < g_argc && n < 7; i++) sh_av[n++] = g_argv[i];
        sh_av[n] = 0;
        rc = run_in_lab(sh_av, 0, 0, 0);
    } else {
        print2("unknown command", 0); rc = 1;
    }
    SY1(SYS_exit_group, rc);
}

__attribute__((naked)) void _start(void)
{
    asm volatile("mov x0, sp\n\tbl cstart\n\t");
}
