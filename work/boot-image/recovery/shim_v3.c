/*
 * H7 recovery shim v3: diagnose why f2fs mount returns EPERM.
 * Same misc logging + BCB clearing as v2, plus detailed mount/capability probes.
 */
typedef long i64;

#define AT_FDCWD (-100)
#define O_RDONLY 0
#define O_WRONLY 1
#define O_RDWR 2
#define O_CREAT 0100
#define O_TRUNC 01000
#define SEEK_SET 0

#define S_IFCHR 0020000
#define S_IFBLK 0060000

#define MS_RDONLY 1
#define MS_NOATIME 1024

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
#define SYS_getuid 174
#define SYS_geteuid 175

static i64 makedev(i64 maj, i64 min) { return (min & 0xff) | ((maj & 0xfff) << 8) | ((i64)(min & ~0xff) << 12); }
static i64 slen(const char *s) { i64 n = 0; while (s[n]) n++; return n; }

static long kfd = -1, mfd = -1;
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
    while (*tag && i < 140) line[i++] = *tag++;
    if (val != -999) { line[i++] = ' '; line[i++] = '='; line[i++] = ' '; dec(line, &i, val); }
    line[i++] = '\n';
    sys3(SYS_lseek, mfd, moff, SEEK_SET);
    sys3(SYS_write, mfd, (i64)line, i);
    moff += i;
    if (moff > 65536 + 16384) moff = 65536 + 32;
    sys1(SYS_fsync, mfd);
}
static void reboot_system(void) {
    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    for (;;) { i64 ts[2] = {30, 0}; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
}

void _start(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/tmp", 0777);

    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0600, makedev(5, 1));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0600, makedev(1, 11));
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/misc", S_IFBLK | 0600, makedev(8, 4));
    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    mfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/misc", O_RDWR, 0, 0, 0);

    stage = 1; mlog("start uid", sys1(SYS_getuid, 0)); mlog("euid", sys1(SYS_geteuid, 0)); mlog("pid", sys1(SYS_getpid, 0));

    /* clear BCB immediately */
    {
        char zero[1024];
        for (int i = 0; i < 1024; i++) zero[i] = 0;
        sys3(SYS_lseek, mfd, 0, SEEK_SET);
        i64 w = sys3(SYS_write, mfd, (i64)zero, 1024);
        sys1(SYS_fsync, mfd);
        stage = 2; mlog("bcb clear", w);
    }

    /* test tmpfs + proc mounts first (both need CAP_SYS_ADMIN) */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/tmp/t", 0755);
    stage = 3; i64 r = sys6(SYS_mount, (i64)"tmpfs", (i64)"/tmp/t", (i64)"tmpfs", 0, (i64)"size=1m", 0);
    mlog("mount tmpfs", r);
    stage = 4; r = sys6(SYS_mount, (i64)"proc", (i64)"/proc", (i64)"proc", 0, 0, 0);
    mlog("mount proc", r);

    /* dump capability/status info from /proc/self/status into misc */
    stage = 5;
    {
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/self/status", O_RDONLY, 0, 0, 0);
        mlog("open proc status", fd);
        if (fd >= 0) {
            char b[4096]; i64 n = sys3(SYS_read, fd, (i64)b, 4095);
            sys1(SYS_close, fd);
            if (n > 0) {
                b[n] = 0;
                /* copy the interesting lines one by one: Uid, Gid, Cap */
                i64 s = 0;
                for (i64 e = 0; e <= n; e++) {
                    if (e == n || b[e] == '\n') {
                        if ((b[s] == 'U' || b[s] == 'G' || b[s] == 'C') && e - s < 80) {
                            char line[96]; int k = 0;
                            for (i64 q = s; q < e && k < 90; q++) line[k++] = b[q];
                            line[k++] = '\n';
                            sys3(SYS_lseek, mfd, moff, SEEK_SET);
                            sys3(SYS_write, mfd, (i64)line, k);
                            moff += k;
                        }
                        s = e + 1;
                    }
                }
            }
        }
    }

    /* block device + f2fs probes */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda40", S_IFBLK | 0600, makedev(259, 24));
    stage = 6;
    {
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/sda40", O_RDWR, 0, 0, 0);
        mlog("open sda40 rdwr", fd);
        if (fd >= 0) {
            char sb[8];
            sys3(SYS_lseek, fd, 1024, SEEK_SET);
            i64 n = sys3(SYS_read, fd, (i64)sb, 4);
            mlog("read f2fs magic bytes", n);
            if (n == 4) {
                i64 m = (unsigned char)sb[0] | ((unsigned char)sb[1] << 8) | ((unsigned char)sb[2] << 16) | ((unsigned char)sb[3] << 24);
                mlog("f2fs magic", m);
            }
            sys1(SYS_close, fd);
        }
    }
    stage = 7; r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", 0, 0, 0);
    mlog("mount f2fs plain", r);
    if (r != 0) {
        stage = 8; r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", MS_RDONLY, (i64)"", 0);
        mlog("mount f2fs ro", r);
    }
    if (r != 0) {
        stage = 9; r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"ext4", MS_RDONLY, (i64)"", 0);
        mlog("mount ext4 ro", r);
    }
    if (r == 0) {
        stage = 10;
        int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/data/h7-bringup/preinit", O_RDONLY, 0, 0, 0);
        mlog("data mounted; open preinit", fd);
        if (fd >= 0) {
            sys1(SYS_close, fd);
            char *argv[2]; argv[0] = (char *)"/mnt/data/h7-bringup/preinit"; argv[1] = 0;
            char *envp[4]; envp[0] = (char *)"PATH=/sbin:/bin"; envp[1] = (char *)"HOME=/";
            envp[2] = (char *)"H7_RECOVERY=1"; envp[3] = 0;
            sys3(SYS_execve, (i64)argv[0], (i64)argv, (i64)envp);
            mlog("exec preinit FAILED", -999);
        }
    }
    stage = 11; mlog("done, rebooting", -999);
    reboot_system();
    sys1(SYS_exit, 0);
    for (;;) { i64 ts[2] = {60, 0}; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
}
