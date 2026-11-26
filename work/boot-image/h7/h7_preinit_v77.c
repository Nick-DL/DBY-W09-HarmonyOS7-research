/*
 * H7 direct second-stage launcher (aarch64 static, no libc) for DBY-W09.
 *
 * Instead of handing PID1 to the donor init_early (whose switch_root throws away
 * our helper mounts), this builds the complete H7 root itself and execs the
 * second-stage init directly:
 *
 *   /usr  = overlayfs(lower=H7 system EROFS, upper=tmpfs)  -> writable root
 *   /usr/{vendor,chip_prod,sys_prod,cust} = donor EROFS images
 *   /usr/{proc,sys}  = proc/sysfs
 *   /usr/dev         = tmpfs (writable) + /dev/unix/socket/hilogInput fake
 *                      hilog server so the OH init's HiLog logs can be captured
 *   /usr/data        = f2fs data.img      /usr/metadata = ext4 metadata.img
 *   /usr/log         = physical cache ext4 (reused)
 *
 * A child process runs the fake hilog server and dumps received datagrams to
 * /mnt/cache/h7-bringup/hilog.bin (raw) + printable runs into the misc ring.
 * Then PID1 chroots to /usr and execs /bin/init --second-stage.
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

#define AF_UNIX 1
#define SOCK_DGRAM 2
#define SOL_SOCKET 1
#define SO_PASSCRED 16
#define SO_RCVBUF 8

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
#define SYS_mmap 222
#define SYS_ioctl 29
#define SYS_fsync 82
#define SYS_sync 81
#define SYS_clone 220
#define SYS_execve 221
#define SYS_prctl_k 167
#define PR_CAPBSET_DROP_k 24
#define CAP_SYS_BOOT_k 22
#define SYS_reboot 142
#define SYS_nanosleep 101
#define SYS_exit 93
#define SYS_getpid 172
#define SYS_dup3 24
#define SYS_unlinkat 35
#define SYS_fchmodat 53
#define SYS_symlinkat 36
#define SYS_UNLINK_DEV(p) sys3(SYS_unlinkat, AT_FDCWD, (i64)(p), 0)
#define SYS_chroot 51
#define SYS_chdir 49
#define SYS_socket 198
#define SYS_bind 200
#define SYS_recvfrom 207
#define SYS_setsockopt 208
#define SYS_getdents64 61
#define SYS_readlinkat 78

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
    char line[200]; int i = 0;
    while (*tag && i < 150) line[i++] = *tag++;
    if (val != -999) { line[i++] = ' '; line[i++] = '='; line[i++] = ' '; dec(line, &i, val); }
    line[i++] = '\n';
    /* mirror into the kernel log: most reliable channel for stage results */
    if (kfd >= 0) sys3(SYS_write, kfd, (i64)"[H7MLOG] ", 9);
    if (kfd >= 0) sys3(SYS_write, kfd, (i64)line, i);
    if (mfd < 0) return;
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
static void logboth_dec(const char *pfx, i64 v) {
    char b[160]; int i = 0;
    while (*pfx) b[i++] = *pfx++;
    dec(b, &i, v); b[i++] = '\n'; b[i] = 0;
    logboth(b);
}
static void sleep_ms(i64 ms) { i64 ts[2]; ts[0] = ms / 1000; ts[1] = (ms % 1000) * 1000000L; sys6(SYS_nanosleep, (i64)ts, 0, 0, 0, 0, 0); }
static void sleep_s(i64 s) { sleep_ms(s * 1000); }

static int open_rd(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0, 0, 0); }
static int open_wr(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY | O_CREAT | O_TRUNC, 0644, 0, 0); }
static int open_dir(const char *p) { return (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY | O_DIRECTORY, 0, 0, 0); }

/* persistent text ring in misc spare area [1 MiB, 1.5 MiB) */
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
static void ring_flush(void) { if (mfd >= 0) sys1(SYS_fsync, mfd); }

static void reboot_system(void) {
    logboth("H7DS: rebooting to normal system\n");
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
    reboot_system();
}

/* Huawei's init is monitored by the kernel hung-task userlist: PID1 must write
 * "kick" to /sys/kernel/hungtask/userlist every <30 s or the PMIC barks/snarls
 * and the device resets ~22 s after boot. Recovered from the stock Android init
 * binary: StartInitWatchdog writes "on" / "on,30", KickInitWatchdog writes
 * "kick" (4 bytes). */
static i64 hungtask_write(const char *payload, i64 len) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/hungtask/userlist", O_WRONLY, 0, 0, 0);
    if (fd < 0) fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/kernel/hungtask/userlist", O_RDWR, 0, 0, 0);
    if (fd < 0) return -1000 + fd;
    i64 r = sys3(SYS_write, fd, (i64)payload, len);
    sys1(SYS_close, fd);
    return r;
}

static void watchdog_kicker(void) {
    /* arm/enable the userlist monitor once, then keep kicking */
    hungtask_write("on,30", 5);
    for (;;) {
        hungtask_write("kick", 4);
        sleep_s(4);
    }
    sys1(SYS_exit, 0);
}

/* write a plain text line to both the kernel log and the misc stage area */
static void log_text(const char *s) {
    if (kfd >= 0) sys3(SYS_write, kfd, (i64)s, slen(s));
    if (mfd >= 0) {
        sys3(SYS_lseek, mfd, moff, SEEK_SET);
        sys3(SYS_write, mfd, (i64)s, slen(s));
        moff += slen(s);
        if (moff > 65536 + 30720) moff = 65536 + 32;
        sys1(SYS_fsync, mfd);
    }
}

static i64 write_sys_file(const char *path, const char *val) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_WRONLY, 0, 0, 0);
    if (fd < 0) return fd;
    i64 r = sys3(SYS_write, fd, (i64)val, slen(val));
    sys1(SYS_close, fd);
    return r;
}

static void status_log(const char *key, i64 val);

/* copy any regular files from /sys/fs/pstore (previous crash) to cache */
static void dump_pstore(void) {
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys/fs/pstore", 0755);
    i64 mr = sys6(SYS_mount, (i64)"pstore", (i64)"/sys/fs/pstore", (i64)"pstore", 0, 0, 0);
    mlog("mount pstore", mr);
    status_log("pstore_mount", mr);
    int df = open_dir("/sys/fs/pstore");
    if (df < 0) { status_log("pstore_dir", df); return; }
    int copied = 0;
    for (;;) {
        char db[2048];
        i64 n = sys3(SYS_getdents64, df, (i64)db, 2048);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = (unsigned short)(((unsigned char)db[off + 16]) |
                                                     ((unsigned short)((unsigned char)db[off + 17]) << 8));
            if (reclen < 20) break;
            const char *name = db + off + 19;
            if (name[0] != '.' && name[0] != 0) {
                char src[160], dst[160];
                int a = 0;
                const char *pre = "/sys/fs/pstore/";
                while (*pre) src[a++] = *pre++;
                int b = 0;
                while (name[b] && b < 48) { src[a++] = name[b]; b++; }
                src[a] = 0;
                int c = 0;
                const char *pre2 = "/mnt/cache/h7-bringup/pstore-";
                while (*pre2) dst[c++] = *pre2++;
                b = 0;
                while (name[b] && b < 48) { dst[c++] = name[b]; b++; }
                dst[c] = 0;
                int sf = open_rd(src);
                if (sf >= 0) {
                    int tf = open_wr(dst);
                    if (tf >= 0) {
                        i64 total = 0;
                        char buf[4096];
                        for (;;) {
                            i64 r = sys3(SYS_read, sf, (i64)buf, 4096);
                            if (r <= 0) break;
                            sys3(SYS_write, tf, (i64)buf, r);
                            total += r;
                            if (total > 1048576) break;
                        }
                        sys1(SYS_close, tf);
                    }
                    sys1(SYS_close, sf);
                    copied++;
                }
            }
            off += reclen;
        }
    }
    sys1(SYS_close, df);
    status_log("pstore_files", copied);
}

/* append "key=val" to a status file on the cache partition (post-run proof) */
static void status_log(const char *key, i64 val) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup/preinit-status.txt",
                       0x441 /*O_WRONLY|O_CREAT|O_APPEND*/, 0644, 0, 0);
    if (fd < 0) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup/preinit-status.txt",
                       0x441, 0644, 0, 0);
        if (fd < 0) return;
    }
    char b[128];
    int n = 0;
    while (key[n] && n < 80) { b[n] = key[n]; n++; }
    b[n++] = '=';
    char t[24]; int k = 0;
    i64 v = val < 0 ? -val : val;
    if (val < 0) b[n++] = '-';
    if (v == 0) t[k++] = '0';
    while (v > 0) { t[k++] = (char)('0' + (v % 10)); v /= 10; }
    while (k > 0) b[n++] = t[--k];
    b[n++] = '\n';
    sys3(SYS_write, fd, (i64)b, n);
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
}

static void dump_file_to_log(const char *path, const char *tag) {
    log_text(tag);
    int fd = open_rd(path);
    if (fd < 0) { log_text(" <open-fail>\n"); return; }
    char b[512];
    i64 n = sys3(SYS_read, fd, (i64)b, 511);
    sys1(SYS_close, fd);
    if (n > 0) sys3(SYS_write, kfd, (i64)b, n);
    log_text("\n");
}

/* Disable the Huawei hung-task userlist enforcement if the interface allows it,
 * and dump its state for the record. */
static void setup_hungtask(void) {
    dump_file_to_log("/sys/kernel/hungtask/enable", "[H7MLOG] hungtask enable: ");
    dump_file_to_log("/sys/kernel/hungtask/userlist", "[H7MLOG] hungtask userlist: ");
    mlog("hungtask disable write", write_sys_file("/sys/kernel/hungtask/enable", "0"));
    mlog("hungtask off write", write_sys_file("/sys/kernel/hungtask/userlist", "off"));
    dump_file_to_log("/sys/kernel/hungtask/enable", "[H7MLOG] hungtask enable now: ");
    dump_file_to_log("/sys/kernel/hungtask/userlist", "[H7MLOG] hungtask userlist now: ");
}
static void mknod_hardcoded(const char *node, i64 maj, i64 min, i64 flags) {
    sys4(SYS_mknodat, AT_FDCWD, (i64)node, flags, makedev(maj, min));
}

static i64 attach_loop(int num, const char *backing) {
    char node[40], spp[96], buf[32];
    int i = 0;
    const char *pre = "/dev/loop"; while (*pre) node[i++] = *pre++;
    if (num >= 10) { node[i++] = '0' + num / 10; node[i++] = '0' + num % 10; }
    else node[i++] = '0' + num;
    node[i] = 0;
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
    int lfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)node, O_RDWR, 0, 0, 0);
    if (lfd < 0) { mlog("open loop FAIL", lfd); sys1(SYS_close, bfd); return -2; }
    i64 r = sys4(SYS_ioctl, lfd, LOOP_SET_FD, bfd, 0);
    sys1(SYS_close, lfd);
    sys1(SYS_close, bfd);
    return r;
}

/* ------------ fake hilog server: receive OH HiLog datagrams ------------- */
static void hilog_catcher(int sock, int dumpfd, int txtfd) {
    int one = 1;
    sys6(SYS_setsockopt, sock, SOL_SOCKET, SO_PASSCRED, (i64)&one, 4, 0);
    i64 msgs = 0;
    for (;;) {
        char buf[8192];
        i64 n = sys6(SYS_recvfrom, sock, (i64)buf, 8192, 0, 0, 0);
        if (n <= 0) { sleep_ms(5); continue; }
        if (dumpfd >= 0) {
            char hdr[32]; int i = 0;
            hdr[i++] = '['; dec(hdr, &i, n); hdr[i++] = ']'; hdr[i++] = '\n';
            sys3(SYS_write, dumpfd, (i64)hdr, i);
            sys3(SYS_write, dumpfd, (i64)buf, n);
            sys3(SYS_write, dumpfd, (i64)"\n", 1);
        }
        /* printable-run extraction into the text log */
        char txt[4096]; int k = 0; int run = 0;
        for (i64 j = 0; j < n && k < 4000; j++) {
            unsigned char c = (unsigned char)buf[j];
            int pr = (c >= 32 && c < 127) || c == '\t';
            if (pr) { txt[k++] = (char)c; run++; }
            else if (c == '\n') { if (run >= 3) txt[k++] = '\n'; else if (k) txt[k++] = ' '; run = 0; }
            else { run = 0; }
        }
        txt[k++] = '\n';
        if (txtfd >= 0) sys3(SYS_write, txtfd, (i64)txt, k);
        msgs++;
        if ((msgs % 64) == 0) {
            if (dumpfd >= 0) sys1(SYS_fsync, dumpfd);
            if (txtfd >= 0) sys1(SYS_fsync, txtfd);
        }
    }
}

/* ===== DBY VDI injection (bind-mount replacement of Kirin display VDI) ===== */
#define VDI_DIR_A "/dby-vdi"
#define VDI_DIR_B "/mnt/data/h7-port-test-store/dby-vdi"
#define VDI_COMPOSER_NAME "libdisplay_composer_vdi_impl.z.so"
#define VDI_BUFFER_NAME "libdisplay_buffer_vdi_impl.z.so"
#define VDI_SELFTEST_NAME "dby_vdi_selftest"
#define VDI_TGT_COMPOSER "/usr/vendor/lib64/" VDI_COMPOSER_NAME
#define VDI_TGT_BUFFER "/usr/vendor/lib64/passthrough/indirect/" VDI_BUFFER_NAME
#define VDI_MS_BIND 4096

static i64 vdi_file_exists(const char *p)
{
    int fd = open_rd(p);
    if (fd >= 0) { sys1(SYS_close, fd); return 1; }
    return 0;
}
static i64 vdi_mkdir(const char *p)
{
    i64 r = sys3(SYS_mkdirat, AT_FDCWD, (i64)p, 0755);
    return (r == 0 || r == -17) ? 0 : r;
}
static i64 vdi_bind(const char *src, const char *dst, const char *tag)
{
    i64 r = sys6(SYS_mount, (i64)src, (i64)dst, 0, VDI_MS_BIND, 0, 0);
    mlog(tag, r);
    return r;
}
static i64 vdi_dri_nodes(void)
{
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/dri", 0755);
    mlog("vdi host card0", sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0)));
    mlog("vdi chroot card0", sys4(SYS_mknodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0)));
    sys4(SYS_fchmodat, AT_FDCWD, (i64)"/dev/dri/card0", 0666, 0);
    sys4(SYS_fchmodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", 0666, 0);
    if (vdi_file_exists("/dev/kgsl-3d0"))
        sys4(SYS_fchmodat, AT_FDCWD, (i64)"/dev/kgsl-3d0", 0666, 0);
    return 0;
}
static i64 vdi_inject(void)
{
    const char *dir = 0;
    if (vdi_file_exists(VDI_DIR_A "/" VDI_COMPOSER_NAME)) dir = VDI_DIR_A;
    else if (vdi_file_exists(VDI_DIR_B "/" VDI_COMPOSER_NAME)) dir = VDI_DIR_B;
    mlog("vdi asset dir found", dir ? 1 : 0);
    if (!dir) return -2;
    vdi_mkdir("/usr/vendor/lib64/passthrough/indirect");
    i64 r1 = vdi_bind(VDI_DIR_A "/" VDI_COMPOSER_NAME, VDI_TGT_COMPOSER, "vdi bind composer");
    i64 r2 = vdi_bind(VDI_DIR_A "/" VDI_BUFFER_NAME, VDI_TGT_BUFFER, "vdi bind buffer");
    mlog("vdi inject result", (r1 == 0 && r2 == 0) ? 0 : -1);
    return (r1 == 0 && r2 == 0) ? 0 : -1;
}
static i64 vdi_selftest(i64 seconds)
{
    const char *bin = VDI_DIR_A "/" VDI_SELFTEST_NAME;
    if (!vdi_file_exists(bin)) { mlog("vdi selftest missing", 1); return -1; }
    i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (pid == 0) {
        char *av[3];
        char secbuf[24];
        int k = 0;
        const char *pre = "--seconds=";
        while (pre[k]) { secbuf[k] = pre[k]; k++; }
        {
            char tmp[8]; int n = 0; i64 v = seconds;
            if (v <= 0) tmp[n++] = '5';
            while (v > 0 && n < 7) { tmp[n++] = (char)('0' + (v % 10)); v /= 10; }
            while (n > 0) secbuf[k++] = tmp[--n];
        }
        secbuf[k] = 0;
        av[0] = (char *)bin; av[1] = secbuf; av[2] = 0;
        char *ev[2]; ev[0] = (char *)"PATH=/"; ev[1] = 0;
        int lf = open_wr("/mnt/cache/h7-bringup/vdi-selftest.log");
        if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
        sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
        sys1(SYS_exit, 127);
    }
    mlog("vdi selftest pid", pid);
    i64 st = 0;
    sys4(260 /*SYS_wait4*/, pid, (i64)&st, 0, 0);
    mlog("vdi selftest status", st);
    return (st == 0) ? 0 : -1;
}
/* ===== end DBY VDI injection ===== */

/* logger: kmsg capture + snapshots (paths on the cache fs) */
static void write_sysctl(const char *p, const char *v) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)p, O_WRONLY, 0, 0, 0);
    if (fd >= 0) { sys3(SYS_write, fd, (i64)v, slen(v)); sys1(SYS_close, fd); }
}

/* v24 helpers: tiny /proc readers for the process snapshot */
static i64 read_path(const char *path, char *buf, i64 cap) {
    int fd = (int)sys6(SYS_openat, AT_FDCWD, (i64)path, O_RDONLY, 0, 0, 0);
    if (fd < 0) return -1;
    i64 n = sys3(SYS_read, fd, (i64)buf, cap);
    sys1(SYS_close, fd);
    return n;
}
static void write_cstr(int fd, const char *s) {
    if (fd >= 0 && s) sys3(SYS_write, fd, (i64)s, slen(s));
}
static void write_int(int fd, i64 v) {
    char t[24]; int n = 0;
    if (v < 0) v = 0;
    if (v == 0) t[n++] = '0';
    while (v > 0) { t[n++] = '0' + (v % 10); v /= 10; }
    char o[24];
    for (int i = 0; i < n; i++) o[i] = t[n - 1 - i];
    if (fd >= 0) sys3(SYS_write, fd, (i64)o, n);
}
static void dump_pid(int snap, i64 pid) {
    char path[96]; int pi = 0;
    const char *pre = "/proc/"; while (*pre) path[pi++] = *pre++;
    char num[16]; int ni = 0; i64 q = pid;
    while (q > 0) { num[ni++] = '0' + (q % 10); q /= 10; }
    while (ni > 0) path[pi++] = num[--ni];
    int base = pi;
    const char *sufs[3] = {"/comm", "/cmdline", "/stat"};
    char b[512];
    for (int k = 0; k < 3; k++) {
        int sl = base; const char *suf = sufs[k];
        while (*suf) path[sl++] = *suf++;
        path[sl] = 0;
        i64 n = read_path(path, b, 500);
        write_cstr(snap, (k == 0) ? "  PID " : (k == 1) ? "   cmd=" : "   stat=");
        if (n > 0) {
            if (k == 1) { for (i64 i = 0; i < n && i < 200; i++) if (b[i] == 0) b[i] = ' '; }
            if (k == 2) n = n > 160 ? 160 : n;
            sys3(SYS_write, snap, (i64)b, n);
        } else write_cstr(snap, "<gone>");
        write_cstr(snap, "\n");
        path[base] = 0;
    }
}
/* dump PID1's open fds + fdinfo (epoll watch list) to the snapshot file */
static void dump_pid1_fds(int snap) {
    if (snap < 0) return;
    char path[64];
    char buf[512];
    write_cstr(snap, "=== PID1 FDS ===\n");
    for (int fd = 0; fd < 64; fd++) {
        int pi = 0;
        const char *pre = "/proc/1/fd/";
        while (*pre) path[pi++] = *pre++;
        char num[16]; int ni = 0; int q = fd;
        if (q == 0) num[ni++] = '0';
        while (q > 0) { num[ni++] = (char)('0' + (q % 10)); q /= 10; }
        while (ni > 0) path[pi++] = num[--ni];
        path[pi] = 0;
        i64 n = sys4(SYS_readlinkat, AT_FDCWD, (i64)path, (i64)buf, 255);
        if (n <= 0) continue;
        buf[n < 255 ? n : 255] = 0;
        write_cstr(snap, "FD ");
        write_int(snap, fd);
        write_cstr(snap, " -> ");
        sys3(SYS_write, snap, (i64)buf, n);
        write_cstr(snap, "\n");
    }
    write_cstr(snap, "=== PID1 FDINFO ===\n");
    for (int fd = 0; fd < 64; fd++) {
        int pi = 0;
        const char *pre = "/proc/1/fdinfo/";
        while (*pre) path[pi++] = *pre++;
        char num[16]; int ni = 0; int q = fd;
        if (q == 0) num[ni++] = '0';
        while (q > 0) { num[ni++] = (char)('0' + (q % 10)); q /= 10; }
        while (ni > 0) path[pi++] = num[--ni];
        path[pi] = 0;
        int f = open_rd(path);
        if (f < 0) continue;
        i64 n = sys3(SYS_read, f, (i64)buf, 500);
        sys1(SYS_close, f);
        if (n <= 0) continue;
        write_cstr(snap, "-- fd ");
        write_int(snap, fd);
        write_cstr(snap, " --\n");
        sys3(SYS_write, snap, (i64)buf, n > 500 ? 500 : n);
        write_cstr(snap, "\n");
    }
}

/* dump /proc/net/unix so init socket fds can be mapped to peers */
static void dump_net_unix(int snap) {
    if (snap < 0) return;
    write_cstr(snap, "=== NET UNIX ===\n");
    int f = open_rd("/proc/net/unix");
    if (f < 0) { write_cstr(snap, " <open-fail>\n"); return; }
    char b[512];
    i64 total = 0;
    for (;;) {
        i64 n = sys3(SYS_read, f, (i64)b, 500);
        if (n <= 0) break;
        sys3(SYS_write, snap, (i64)b, n);
        total += n;
        if (total > 6000) break;
    }
    sys1(SYS_close, f);
    write_cstr(snap, "\n");
}

static void dump_child_stacks(int snap) {
    if (snap < 0) return;
    char path[96];
    char b[768];
    write_cstr(snap, "=== CHILD_STACKS ===\n");
    for (i64 pid = 2; pid <= 1200; pid++) {
        int pi = 0;
        const char *pre = "/proc/";
        while (*pre) path[pi++] = *pre++;
        char num[16]; int ni = 0; i64 q = pid;
        while (q > 0) { num[ni++] = '0' + (q % 10); q /= 10; }
        while (ni > 0) path[pi++] = num[--ni];
        const char *suf = "/stat";
        while (*suf) path[pi++] = *suf++;
        path[pi] = 0;
        i64 n = read_path(path, b, 500);
        if (n <= 0) continue;
        i64 l = 0, r = -1;
        for (i64 k = 0; k < n; k++) if (b[k] == '(') { l = k; break; }
        for (i64 k = n - 1; k > l; k--) if (b[k] == ')') { r = k; break; }
        if (l <= 0 || r <= l || r + 2 >= n) continue;
        char st = b[r + 2];
        i64 k2 = r + 3;
        i64 ppid = 0; int got = 0;
        while (k2 < n) {
            while (k2 < n && b[k2] == ' ') k2++;
            if (k2 >= n) break;
            i64 t0 = k2;
            while (k2 < n && b[k2] != ' ') k2++;
            i64 v = 0;
            for (i64 x = t0; x < k2; x++) if (b[x] >= '0' && b[x] <= '9') v = v * 10 + (b[x] - '0');
            ppid = v; got = 1;
            break;
        }
        if (!got || ppid != 1) continue;
        write_cstr(snap, "CH ");
        write_int(snap, pid);
        write_cstr(snap, " comm=");
        int ci = 0;
        for (i64 k = l + 1; k < r && ci < 24; k++) { char c = b[k]; if (c < 32 || c > 126) c = '?'; char cc[2] = {c, 0}; write_cstr(snap, cc); ci++; }
        write_cstr(snap, " state=");
        char sc[2] = {st, 0};
        write_cstr(snap, sc);
        if (st == 'Z') { write_cstr(snap, " (zombie)\n"); continue; }
        /* wchan */
        {
            int wp = 0;
            const char *w1 = "/proc/";
            while (*w1) path[wp++] = *w1++;
            char num2[16]; int ni2 = 0; q = pid;
            while (q > 0) { num2[ni2++] = '0' + (q % 10); q /= 10; }
            while (ni2 > 0) path[wp++] = num2[--ni2];
            const char *w2 = "/wchan";
            while (*w2) path[wp++] = *w2++;
            path[wp] = 0;
            i64 wn = read_path(path, b, 120);
            write_cstr(snap, " wchan=");
            if (wn > 0) { sys3(SYS_write, snap, (i64)b, wn > 100 ? 100 : wn); }
            write_cstr(snap, "\n");
        }
        /* kernel stack */
        {
            int sp = 0;
            const char *s1 = "/proc/";
            while (*s1) path[sp++] = *s1++;
            char num3[16]; int ni3 = 0; q = pid;
            while (q > 0) { num3[ni3++] = '0' + (q % 10); q /= 10; }
            while (ni3 > 0) path[sp++] = num3[--ni3];
            const char *s2 = "/stack";
            while (*s2) path[sp++] = *s2++;
            path[sp] = 0;
            i64 sn = read_path(path, b, 700);
            write_cstr(snap, " stack:");
            if (sn > 0) sys3(SYS_write, snap, (i64)b, sn > 600 ? 600 : sn);
            else write_cstr(snap, " <unreadable>");
            write_cstr(snap, "\n");
        }
    }
}

/* mount empty tmpfs over chipset-side init cfg dirs so H7 init only loads
 * the core (/system/etc/init) service configs.  The chipset sandbox sub-init
 * is spawned for those cfg jobs and its 40 s poll timeout is what stalls the
 * init event loop on this device. */
/* replace an H7 cfg in the overlay upper dir with a neutral one */
/* copy /usr/system/etc/init/<name> into the overlay upper dir, dropping every
 * line that contains <needle> (used to strip critical flags from cfg files). */
static void override_cfg_drop(const char *name, const char *needle) {
    char src[160], dst[160];
    int n = 0;
    const char *pre = "/usr/system/etc/init/";
    while (*pre) src[n++] = *pre++;
    const char *q = name;
    while (*q) src[n++] = *q++;
    src[n] = 0;
    int m = 0;
    const char *pre2 = "/usr/system/etc/init/";
    while (*pre2) dst[m++] = *pre2++;
    q = name;
    while (*q) dst[m++] = *q++;
    dst[m] = 0;
    int in = open_rd(src);
    if (in < 0) { mlog("override cfg src fail", in); return; }
    static char buf[32768];
    i64 len = sys3(SYS_read, in, (i64)buf, 32767);
    sys1(SYS_close, in);
    if (len <= 0) { mlog("override cfg read", len); return; }
    buf[len] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/system/etc/init", 0755);
    int out = open_wr(dst);
    if (out < 0) { mlog("override cfg dst fail", out); return; }
    i64 nl = slen(needle);
    i64 start = 0, dropped = 0;
    for (i64 i = 0; i <= len; i++) {
        if (i == len || buf[i] == '\n') {
            i64 l = i - start;
            int skip = 0;
            for (i64 k = start; k + nl <= start + l && !skip; k++) {
                int mt = 1;
                for (i64 z = 0; z < nl; z++) if (buf[k + z] != needle[z]) { mt = 0; break; }
                if (mt) skip = 1;
            }
            if (skip) dropped++;
            else {
                if (l > 0) sys3(SYS_write, out, (i64)(buf + start), l);
                sys3(SYS_write, out, (i64)"\n", 1);
            }
            start = i + 1;
        }
    }
    sys1(SYS_fsync, out);
    sys1(SYS_close, out);
    mlog("override cfg dropped", dropped);
}

static void neutralise_cfg(const char *name) {
    char path[160];
    int n = 0;
    const char *pre = "/usr/system/etc/init/";
    while (*pre) path[n++] = *pre++;
    const char *q = name;
    while (*q) path[n++] = *q++;
    path[n] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/system/etc/init", 0755);
    int fd = open_wr(path);
    if (fd < 0) { mlog("neutralise cfg fail", fd); return; }
    const char *body = "{\"jobs\":[],\"services\":[]}\n";
    sys3(SYS_write, fd, (i64)body, slen(body));
    sys1(SYS_fsync, fd);
    sys1(SYS_close, fd);
    {
        char chk[256];
        i64 rn = read_path(path, chk, 255);
        mlog("neutralised cfg bytes", rn);
    }
}

/* strip critical flags from every cfg in /system/etc/init (overlay copies) */
static int cfg_name_is(const char *n, const char *suf) {
    i64 nl = 0, sl = 0;
    while (n[nl]) nl++;
    while (suf[sl]) sl++;
    if (nl <= sl) return 0;
    for (i64 i = 0; i < sl; i++) if (n[nl - sl + i] != suf[i]) return 0;
    return 1;
}
static void strip_critical_all(void) {
    int df = open_dir("/usr/system/etc/init");
    if (df < 0) { mlog("strip critical: no dir", df); return; }
    int done = 0;
    for (;;) {
        char db[2048];
        i64 n = sys3(SYS_getdents64, df, (i64)db, 2048);
        if (n <= 0) break;
        i64 off = 0;
        while (off < n) {
            unsigned short reclen = (unsigned short)(((unsigned char)db[off + 16]) |
                                                     ((unsigned short)((unsigned char)db[off + 17]) << 8));
            if (reclen < 20) break;
            const char *name = db + off + 19;
            if (cfg_name_is(name, ".cfg")) {
                override_cfg_drop(name, "\"critical\"");
                done++;
            }
            off += reclen;
        }
    }
    sys1(SYS_close, df);
    mlog("strip critical cfgs", done);
}

static void mask_cfg_dirs(void) {
    const char *dirs[4];
    dirs[0] = "/usr/chipset/etc/init";
    dirs[1] = "/usr/vendor/etc/init";
    dirs[2] = "/usr/chip_prod/etc/init";
    dirs[3] = "/usr/sys_prod/etc/init";
    for (int i = 0; i < 4; i++) {
        i64 r = sys6(SYS_mount, (i64)"tmpfs", (i64)dirs[i], (i64)"tmpfs", 0,
                     (i64)"size=1m,mode=0755", 0);
        mlog(dirs[i], r);
    }
}

/* copy an initramfs file to a target path (used before overlay mount) */
static i64 copy_file(const char *src, const char *dst) {
    int sf = open_rd(src);
    if (sf < 0) return -1;
    int df = open_wr(dst);
    if (df < 0) { sys1(SYS_close, sf); return -2; }
    i64 total = 0;
    for (;;) {
        char b[8192];
        i64 n = sys3(SYS_read, sf, (i64)b, 8192);
        if (n <= 0) break;
        sys3(SYS_write, df, (i64)b, n);
        total += n;
    }
    sys1(SYS_fsync, df);
    sys1(SYS_close, df);
    sys1(SYS_close, sf);
    return total;
}

/* write a modified /system/etc/init.cfg into the overlay upper dir:
 * drop the "mksandbox chipset" command to test whether the chipset sandbox
 * sub-init handshake is what stalls the H7 init stage machine. */
static void patch_init_cfg(void) {
    int in = open_rd("/usr/system/etc/init.cfg");
    if (in < 0) { mlog("patch initcfg in fail", in); return; }
    static char buf[32768];
    i64 n = sys3(SYS_read, in, (i64)buf, 32767);
    sys1(SYS_close, in);
    if (n <= 0) { mlog("patch initcfg read", n); return; }
    buf[n] = 0;
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
    int out = open_wr("/mnt/ovl/upper/system/etc/init.cfg");
    if (out < 0) { mlog("patch initcfg out fail", out); return; }
    const char *needle = "mksandbox ";
    i64 nl = 10;
    i64 removed = 0, kept = 0;
    i64 start = 0;
    for (i64 i = 0; i <= n; i++) {
        if (i == n || buf[i] == '\n') {
            i64 len = i - start;
            int skip = 0;
            for (i64 k = start; k + nl <= start + len && !skip; k++) {
                int m = 1;
                for (i64 z = 0; z < nl; z++) if (buf[k + z] != needle[z]) { m = 0; break; }
                if (m) skip = 1;
            }
            {
                const char *needle2 = "start watchdog_service";
                i64 nl2 = 22;
                for (i64 k = start; k + nl2 <= start + len && !skip; k++) {
                    int m = 1;
                    for (i64 z = 0; z < nl2; z++) if (buf[k + z] != needle2[z]) { m = 0; break; }
                    if (m) skip = 1;
                }
            }
            if (skip) removed++;
            else {
                if (len > 0) sys3(SYS_write, out, (i64)(buf + start), len);
                sys3(SYS_write, out, (i64)"\n", 1);
                kept++;
            }
            start = i + 1;
        }
    }
    sys1(SYS_fsync, out);
    sys1(SYS_close, out);
    mlog("patch initcfg removed", removed);
    mlog("patch initcfg kept", kept);
}

static void logger_child(const char *km_path, const char *snap_path) {
    int in = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_RDONLY | O_NONBLOCK, 0, 0, 0);
    int out = open_wr(km_path);
    int snap = open_wr(snap_path);
    int proc = open_dir("/proc");
    if (in >= 0) sys3(SYS_lseek, in, 0, SEEK_SET);
    i64 elapsed_ms = 0;
    while (elapsed_ms < 280000) {
        if (in >= 0) {
            for (;;) {
                char b[4096];
                i64 n = sys3(SYS_read, in, (i64)b, 4096);
                if (n <= 0) break;
                if (out >= 0) sys3(SYS_write, out, (i64)b, n);
            }
            if (out >= 0) sys1(SYS_fsync, out);
        }
        if (elapsed_ms % 2000 == 0 && snap >= 0) {
            char b[4096];
            const char *items[5] = {"mounts", "1/comm", "1/wchan", "1/stack", "1/status"};
            const char *tags[5] = {"=== MOUNTS ===", "=== PID1 COMM ===", "=== PID1 WCHAN ===", "=== PID1 KSTACK ===", "=== PID1 STATUS ==="};
            for (int it = 0; it < 5; it++) {
                sys3(SYS_write, snap, (i64)tags[it], slen(tags[it]));
                int fd = proc >= 0 ? (int)sys6(SYS_openat, proc, (i64)items[it], O_RDONLY, 0, 0, 0) : -1;
                if (fd < 0) { sys3(SYS_write, snap, (i64)" <fail>", 7); }
                else {
                    for (;;) {
                        i64 n = sys3(SYS_read, fd, (i64)b, 4095);
                        if (n <= 0) break;
                        sys3(SYS_write, snap, (i64)b, n);
                        if (n < 4095) break;
                    }
                    sys1(SYS_close, fd);
                }
                sys3(SYS_write, snap, (i64)"\n", 1);
            }
            /* v26: pid scan (DBY procfs has no /proc/1/task/1/children).
             * Every 10 s count all /proc/<pid>/stat entries and dump the
             * processes whose ppid == 1 (init's services). */
            if ((elapsed_ms % 10000) == 0 && snap >= 0) {
                char path[96];
                char b[512];
                i64 total = 0;
                write_cstr(snap, "=== PROCS ===\n");
                for (i64 pid = 1; pid <= 1200; pid++) {
                    int pi = 0;
                    const char *pre = "/proc/";
                    while (*pre) path[pi++] = *pre++;
                    char num[16]; int ni = 0; i64 q = pid;
                    while (q > 0) { num[ni++] = '0' + (q % 10); q /= 10; }
                    while (ni > 0) path[pi++] = num[--ni];
                    const char *suf = "/stat";
                    while (*suf) path[pi++] = *suf++;
                    path[pi] = 0;
                    i64 n = read_path(path, b, 500);
                    if (n <= 0) continue;
                    total++;
                    /* parse: "pid (comm) S ppid ..." */
                    i64 l = 0, r = -1;
                    for (i64 k = 0; k < n; k++) { if (b[k] == '(') { l = k; break; } }
                    for (i64 k = n - 1; k > l; k--) { if (b[k] == ')') { r = k; break; } }
                    if (l <= 0 || r <= l || r + 3 >= n) continue;
                    char st = b[r + 2];
                    i64 k2 = r + 4;
                    i64 ppid = 0;
                    int got = 0;
                    while (k2 < n && b[k2] >= '0' && b[k2] <= '9') { ppid = ppid * 10 + (b[k2] - '0'); k2++; got = 1; }
                    if (!got) continue;
                    if (ppid == 1 || pid == 1) {
                        write_cstr(snap, " PID ");
                        write_int(snap, pid);
                        write_cstr(snap, " comm=");
                        i64 cl = l + 1, cr2 = r;
                        if (cr2 > cl + 40) cr2 = cl + 40;
                        sys3(SYS_write, snap, (i64)(b + cl), cr2 - cl);
                        write_cstr(snap, " state=");
                        sys3(SYS_write, snap, (i64)&st, 1);
                        write_cstr(snap, " ppid=");
                        write_int(snap, ppid);
                        write_cstr(snap, "\n");
                    }
                }
                write_cstr(snap, " TOTAL procs=");
                write_int(snap, total);
                write_cstr(snap, "\n=== LOADAVG ===\n");
                char lb[128];
                i64 ln = read_path("/proc/loadavg", lb, 127);
                if (ln > 0) sys3(SYS_write, snap, (i64)lb, ln);
                write_cstr(snap, "\n");
            }
            if ((elapsed_ms % 10000) == 0 && snap >= 0) dump_child_stacks(snap);
            if ((elapsed_ms % 10000) == 0 && snap >= 0) dump_pid1_fds(snap);
            if ((elapsed_ms % 20000) == 0 && snap >= 0) dump_net_unix(snap);
            sys1(SYS_fsync, snap);
        }
        sleep_ms(100);
        elapsed_ms += 100;
    }
    sys1(SYS_sync, 0);
    sys1(SYS_exit, 0);  /* v23: do NOT reboot here (deadman covers us) */
}

static i64 mount_retry(const char *src, const char *tgt, const char *fstype, i64 flags, const char *data, const char *tag) {
    i64 r = -1;
    for (int i = 0; i < 3; i++) {
        r = sys6(SYS_mount, (i64)src, (i64)tgt, (i64)fstype, flags, (i64)data, 0);
        if (r == 0) break;
        sleep_ms(200);
    }
    mlog(tag, r);
    return r;
}

/* Create a block device node using the real major:minor from sysfs. */
static i64 ensure_blk_node(const char *sysname, const char *nodepath) {
    char p[96]; int i = 0;
    const char *pre = "/sys/class/block/"; while (*pre) p[i++] = *pre++;
    const char *nm = sysname; while (*nm) p[i++] = *nm++;
    const char *suf = "/dev"; while (*suf) p[i++] = *suf++;
    p[i] = 0;
    int fd = open_rd(p);
    if (fd < 0) { mlog("sysfs blk open FAIL", fd); return -1; }
    char buf[32]; i64 n = sys3(SYS_read, fd, (i64)buf, 31);
    sys1(SYS_close, fd);
    if (n <= 0) return -2;
    buf[n] = 0;
    i64 maj = 0, min = 0; int seg = 0;
    for (i64 k = 0; k < n; k++) {
        char c = buf[k];
        if (c == ':') { seg = 1; continue; }
        if (c < '0' || c > '9') break;
        if (!seg) maj = maj * 10 + (c - '0');
        else min = min * 10 + (c - '0');
    }
    sys3(SYS_unlinkat, AT_FDCWD, (i64)nodepath, 0);
    i64 r = sys4(SYS_mknodat, AT_FDCWD, (i64)nodepath, S_IFBLK | 0600, makedev(maj, min));
    mlog("blk node maj", maj);
    mlog("blk node min", min);
    return r;
}

/* Mount the real userdata f2fs with diagnostics: an intermittent EINVAL was
 * seen, so rebuild the node from sysfs, check the superblock and try several
 * parameter sets (read-only first: nothing writes to the real userdata). */
static i64 try_mount_data(void) {
    ensure_blk_node("sda40", "/dev/sda40");
    int bfd = open_rd("/dev/sda40");
    mlog("data blk open", bfd);
    if (bfd >= 0) {
        char sb[128];
        i64 ls = sys3(SYS_lseek, bfd, 1024, SEEK_SET);
        i64 n = sys3(SYS_read, bfd, (i64)sb, 16);
        mlog("data lseek", ls);
        mlog("data sb read", n);
        if (n >= 4) {
            char hx[80]; int k = 0;
            const char *hexd = "0123456789abcdef";
            for (i64 j = 0; j < 4; j++) {
                unsigned char c = (unsigned char)sb[j];
                hx[k++] = hexd[c >> 4]; hx[k++] = hexd[c & 15]; hx[k++] = ' ';
            }
            hx[k++] = '\n';
            if (mfd >= 0) { sys3(SYS_lseek, mfd, moff, SEEK_SET); sys3(SYS_write, mfd, (i64)"data sb hex: ", 13); sys3(SYS_write, mfd, (i64)hx, k); moff += 13 + k; sys1(SYS_fsync, mfd); }
            if (kfd >= 0) { sys3(SYS_write, kfd, (i64)"[H7MLOG] data sb hex: ", 22); sys3(SYS_write, kfd, (i64)hx, k); }
        }
        sys1(SYS_close, bfd);
    }
    const char *opts[4] = {0, "inlinecrypt", 0, 0};
    i64 flags[4] = {0, 0, MS_RDONLY, MS_RDONLY};
    for (int a = 0; a < 4; a++) {
        for (int i = 0; i < 2; i++) {
            i64 r = sys6(SYS_mount, (i64)"/dev/sda40", (i64)"/mnt/data", (i64)"f2fs", flags[a], (i64)opts[a], 0);
            if (r == 0) {
                mlog("data mount OK a", a * 10 + i);
                return 0;
            }
            mlog("data mount FAIL", r);
            sleep_ms(500);
        }
    }
    return -1;
}

#include "fb_screen.h"

/* run an H7 service binary by hand and capture its stdout/stderr so we can
 * see why it dies (missing libs / devices / params). */
/* after delay: chroot /usr and exec an H7 tool, capturing stdout/stderr */
static void run_h7_tool(const char *bin, char *const argv[], i64 delay_ms, const char *log_path) {
    i64 slept = 0;
    while (slept < delay_ms) {
        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
        ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
        slept += 100;
    }
    int fd = open_wr(log_path);
    if (fd < 0) return;
    sys1(SYS_chroot, (i64)"/usr");
    sys1(SYS_chdir, (i64)"/");
    sys3(24 /*dup3*/, fd, 1, 0);
    sys3(24, fd, 2, 0);
    char *envp[4];
    envp[0] = (char *)"PATH=/system/bin:/bin";
    envp[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
    envp[2] = (char *)"HOME=/";
    envp[3] = 0;
    sys3(221 /*execve*/, (i64)bin, (i64)argv, (i64)envp);
    sys1(SYS_exit, 0);
}

static void run_probe(const char *bin, const char *log_path, i64 delay_ms) {
    /* sleep in small chunks */
    i64 slept = 0;
    while (slept < delay_ms) {
        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
        ts.tv_sec = 0; ts.tv_nsec = 50 * 1000 * 1000;
        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
        slept += 50;
    }
    int fd = open_wr(log_path);
    if (fd < 0) return;
    const char *hdr = "=== probe: ";
    sys3(SYS_write, fd, (i64)hdr, slen(hdr));
    sys3(SYS_write, fd, (i64)bin, slen(bin));
    sys3(SYS_write, fd, (i64)"\n", 1);
    i64 cr = sys1(SYS_chroot, (i64)"/usr");
    sys1(SYS_chdir, (i64)"/");
    sys3(SYS_write, fd, (i64)"chroot=", 7);
    char nb[24]; int ni = 0; i64 q = cr < 0 ? -cr : cr;
    if (q == 0) nb[ni++] = '0';
    while (q > 0) { nb[ni++] = '0' + (q % 10); q /= 10; }
    while (ni > 0) sys3(SYS_write, fd, (i64)(nb + --ni), 1);
    sys3(SYS_write, fd, (i64)"\n", 1);
    /* stdout + stderr -> log */
    /* dup2 via dup3 */
    sys3(24 /*SYS_dup3*/, fd, 1, 0);
    sys3(24, fd, 2, 0);
    char *argv[2];
    argv[0] = (char *)bin;
    argv[1] = 0;
    char *envp[6];
    envp[0] = (char *)"PATH=/system/bin:/bin:/usr/bin";
    envp[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/vendor/lib64:/system/lib:/vendor/lib";
    envp[2] = (char *)"HOME=/";
    envp[3] = (char *)"TMPDIR=/tmp";
    envp[4] = (char *)"MALLOC_CHECK_=0";
    envp[5] = 0;
    i64 er = sys3(221 /*SYS_execve*/, (i64)bin, (i64)argv, (i64)envp);
    const char *fail = "execve failed, ret=";
    sys3(SYS_write, fd, (i64)fail, slen(fail));
    char eb[24]; int ei = 0; i64 eq = er < 0 ? -er : er;
    if (eq == 0) eb[ei++] = '0';
    while (eq > 0) { eb[ei++] = '0' + (eq % 10); eq /= 10; }
    while (ei > 0) sys3(SYS_write, fd, (i64)(eb + --ei), 1);
    sys3(SYS_write, fd, (i64)"\n", 1);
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
    mknod_hardcoded("/dev/access_token_id", 10, 46, S_IFCHR | 0666);
    mknod_hardcoded("/dev/dsm", 10, 254, S_IFCHR | 0600);
    mknod_hardcoded("/dev/dubai", 10, 11, S_IFCHR | 0660);
    mknod_hardcoded("/dev/hw_random", 10, 183, S_IFCHR | 0440);
    mknod_hardcoded("/dev/device-mapper", 10, 236, S_IFCHR | 0600);
    mknod_hardcoded("/dev/ashmem", 10, 54, S_IFCHR | 0666);
    mknod_hardcoded("/dev/ion", 10, 62, S_IFCHR | 0666);
    mknod_hardcoded("/dev/power_watchdog", 10, 14, S_IFCHR | 0600);
    mknod_hardcoded("/dev/hw_shutdown_watchdog", 10, 45, S_IFCHR | 0600);

    kfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0, 0, 0);
    mfd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/misc", O_RDWR, 0, 0, 0);
    mlog("h7-direct-secondstage start pid", sys1(SYS_getpid, 0));

    ring_write("=== RING INIT DS ===\n", 21);
    ring_flush();

    if (mfd >= 0) {
        char zero[1024];
        for (int z = 0; z < 1024; z++) zero[z] = 0;
        sys3(SYS_lseek, mfd, 0, SEEK_SET);
        i64 w = sys3(SYS_write, mfd, (i64)zero, 1024);
        sys1(SYS_fsync, mfd);
        mlog("bcb clear", w);
    }
    early_deadman(280);
    mlog("deadman-armed", 280);

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/proc", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/sys", 0755);
    sys6(SYS_mount, (i64)"proc", (i64)"/proc", (i64)"proc", 0, 0, 0);
    sys6(SYS_mount, (i64)"sysfs", (i64)"/sys", (i64)"sysfs", 0, 0, 0);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/dbg", 0755);
    sys6(SYS_mount, (i64)"debugfs", (i64)"/mnt/dbg", (i64)"debugfs", 0, 0, 0);
    {   /* raise kernel log level + DRM debug so SDE errors become visible */
        int pf = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/sys/kernel/printk", 1, 0, 0, 0);
        if (pf >= 0) { sys3(SYS_write, pf, (i64)"8 8 8 8", 7); sys1(SYS_close, pf); }
        int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/sys/module/drm/parameters/debug", 1, 0, 0, 0);
        if (df >= 0) { sys3(SYS_write, df, (i64)"0x0", 3); sys1(SYS_close, df); }
    }

    /* pet the kernel hung-task userlist monitor (PID1 liveness watchdog) */
    mlog("hungtask kick first", hungtask_write("kick", 4));
    setup_hungtask();
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { watchdog_kicker(); sys1(SYS_exit, 0); }
        mlog("watchdog kicker pid", pid);
    }

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache", 0755);
    sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/sda10", S_IFBLK | 0600, makedev(8, 10));
    mlog("mount cache", mount_retry("/dev/sda10", "/mnt/cache", "ext4", 0, 0, "mount cache"));
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/cache", 0755);
        i64 cb = sys6(SYS_mount, (i64)"/mnt/cache", (i64)"/cache", 0, 4096 /*MS_BIND*/, 0, 0);
        mlog("bind /cache", cb);
    }
    {
        int hf = open_wr("/mnt/cache/h7hook.log");
        if (hf >= 0) { sys1(SYS_close, hf); mlog("truncated h7hook.log", 1); }
    }
    /* v47: the Huawei PMIC charger watchdog is armed without a feeder in this
     * environment (barks, then hard-resets ~15 s after H7 userspace starts).
     * The charger sysfs "shutdown_watchdog" attribute (WATCHDOG_DISABLE) is
     * consumed by the Huawei charging framework to disable it. */
    {
        const char *wd = "/sys/devices/platform/qcom,huawei_charger/shutdown_watchdog";
        i64 wr = write_sys_file(wd, "1\n");
        char rb[32];
        i64 rn = read_path(wd, rb, 31);
        status_log("wdt_disable_write", wr);
        status_log("wdt_disable_read", rn > 0 ? (i64)(rb[0] - '0') : -1);
    }
    int lf = -1;
    if (mfd >= 0) {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/cache/h7-bringup", 0755);
        lf = open_wr("/mnt/cache/h7-bringup/h7-ds.log");
        if (lf >= 0) {
            if (lf != 1) { sys3(SYS_dup3, lf, 1, 0); sys1(SYS_close, lf); }
            sys3(SYS_dup3, 1, 2, 0);
        }
    }
    dump_pstore();
    logboth("H7DS: direct second-stage launcher start\n");

    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/data", 0755);
    ensure_blk_node("sda10", "/dev/sda10");
    {
        i64 dres = try_mount_data();
        mlog("mount data final", dres);
        if (dres != 0) { logboth("H7DS: FATAL cannot mount userdata\n"); reboot_system(); }
    }

    mlog("loop0", attach_loop(0, "/mnt/data/h7-port-test-store/system.img"));
    logboth("H7DS: loop0 done\n");
    mlog("loop1", attach_loop(1, "/mnt/data/h7-port-test-store/donor2/vendor.img"));
    logboth("H7DS: loop1 done\n");
    mlog("loop2", attach_loop(2, "/mnt/data/h7-port-test-store/donor2/chip_prod.img"));
    logboth("H7DS: loop2 done\n");
    mlog("loop3", attach_loop(3, "/mnt/data/h7-port-test-store/donor2/sys_prod.img"));
    logboth("H7DS: loop3 done\n");
    mlog("loop4", attach_loop(4, "/mnt/data/h7-port-test-store/cust.img"));
    logboth("H7DS: loop4 done\n");
    mlog("loop5(data)", attach_loop(5, "/mnt/data/h7-port-test-store/data.img"));
    mlog("loop6(meta)", attach_loop(6, "/mnt/data/h7-port-test-store/metadata.img"));

    /* /usr overlay */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/sysro", 0755);
    mlog("mount sysro", mount_retry("/dev/loop0", "/mnt/sysro", "erofs", MS_RDONLY, 0, "mount sysro"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl", 0755);
    mlog("mount ovl tmpfs", mount_retry("tmpfs", "/mnt/ovl", "tmpfs", 0, "size=256m,mode=0755", "mount ovl"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper", 0755);
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/work", 0755);
    /* pre-create the empty bootfail plugin stub + LD_PRELOAD kick helper
     * inside the overlay upper dir */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64/init", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/lib64/init/autorun", 0755);
        mlog("trap bytes", copy_file("/reboot_trap.so",
              "/mnt/ovl/upper/system/lib64/reboot_trap.so"));
        mlog("kick bytes", copy_file("/kick_pid1.so",
              "/mnt/ovl/upper/system/lib64/kick_pid1.so"));
        mlog("loadpolicy stub bytes", copy_file("/libload_policy_stub.so",
              "/mnt/ovl/upper/system/lib64/libload_policy.z.so"));
        mlog("bootdetector stub bytes", copy_file("/stub_bootdetector.so",
              "/mnt/ovl/upper/system/lib64/init/libinit_bootDetector.z.so"));
        int kf = open_rd("/trace_lite.so");
        mlog("trace helper src fd", kf);
        if (kf >= 0) {
            int kd = open_wr("/mnt/ovl/upper/system/lib64/trace_lite.so");
            mlog("trace helper dst fd", kd);
            if (kd >= 0) {
                i64 total = 0;
                for (;;) {
                    char b[8192];
                    i64 n = sys3(SYS_read, kf, (i64)b, 8192);
                    if (n <= 0) break;
                    sys3(SYS_write, kd, (i64)b, n);
                    total += n;
                }
                sys1(SYS_fsync, kd);
                sys1(SYS_close, kd);
                mlog("trace helper bytes", total);
            }
            sys1(SYS_close, kf);
        }
    }
    /* custom init cfg: trigger "start samgr" via a param condition */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/init", 0755);
        int cf = open_wr("/mnt/ovl/upper/system/etc/init/h7bringup.cfg");
        if (cf >= 0) {
            const char *cfg =
                "{\n"
                "  \"jobs\" : [{\n"
                "    \"name\" : \"param:h7.a=*\",\n"
                "    \"condition\" : \"h7.a=*\",\n"
                "    \"cmds\" : [ \"start h7t_a\" ]\n"
                "  }, {\n"
                "    \"name\" : \"param:h7.b=*\",\n"
                "    \"condition\" : \"h7.b=*\",\n"
                "    \"cmds\" : [ \"start h7t_b\" ]\n"
                "  }, {\n"
                "    \"name\" : \"param:h7.samgr=*\",\n"
                "    \"condition\" : \"h7.samgr=*\",\n"
                "    \"cmds\" : [ \"start samgr\" ]\n"
                "  }],\n"
                "  \"services\" : []\n"
                "}\n";
            sys3(SYS_write, cf, (i64)cfg, slen(cfg));
            sys1(SYS_fsync, cf);
            sys1(SYS_close, cf);
            mlog("custom h7bringup.cfg written", 1);
            {
                const char *svc_a =
                    "{\n"
                    "  \"services\" : [{\n"
                    "    \"name\" : \"h7t_a\",\n"
                    "    \"path\" : [ \"/system/bin/param\" ],\n"
                    "    \"uid\" : \"root\",\n"
                    "    \"gid\" : [ \"root\" ],\n"
                    "    \"start-mode\" : \"condition\"\n"
                    "  }]\n"
                    "}\n";
                const char *svc_b =
                    "{\n"
                    "  \"services\" : [{\n"
                    "    \"name\" : \"h7t_b\",\n"
                    "    \"path\" : [ \"/system/bin/samgr\" ],\n"
                    "    \"uid\" : \"samgr\",\n"
                    "    \"gid\" : [ \"samgr\", \"system\", \"readproc\", \"data_reserve\" ],\n"
                    "    \"start-mode\" : \"condition\"\n"
                    "  }]\n"
                    "}\n";
                int fa = open_wr("/mnt/ovl/upper/system/etc/init/zz-svc-a.cfg");
                if (fa >= 0) { sys3(SYS_write, fa, (i64)svc_a, slen(svc_a)); sys1(SYS_fsync, fa); sys1(SYS_close, fa); }
                int fb = open_wr("/mnt/ovl/upper/system/etc/init/zz-svc-b.cfg");
                if (fb >= 0) { sys3(SYS_write, fb, (i64)svc_b, slen(svc_b)); sys1(SYS_fsync, fb); sys1(SYS_close, fb); }
                mlog("zz svc cfgs", fa * 1000 + fb);
            }
        }
    }

    /* drop const.sandbox line from ohos.para (H7 sandbox root never created here) */
    {
        int sf = open_rd("/mnt/sysro/system/etc/param/ohos.para");
        if (sf >= 0) {
            static char pbuf[65536];
            i64 n = sys3(SYS_read, sf, (i64)pbuf, 65535);
            sys1(SYS_close, sf);
            if (n > 0) {
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/mnt/ovl/upper/system/etc/param", 0755);
                int df = open_wr("/mnt/ovl/upper/system/etc/param/ohos.para");
                if (df >= 0) {
                    i64 out = 0;
                    i64 line_start = 0;
                    for (i64 i = 0; i <= n; i++) {
                        if (i == n || pbuf[i] == '\n') {
                            int is_sandbox = 0;
                            for (i64 k = line_start; k + 14 <= i; k++) {
                                const char *nd = "const.sandbox=";
                                int eq = 1;
                                for (int m = 0; m < 14; m++) {
                                    if (pbuf[k + m] != nd[m]) { eq = 0; break; }
                                }
                                if (eq) { is_sandbox = 1; break; }
                            }
                            if (!is_sandbox && i > line_start) {
                                sys3(SYS_write, df, (i64)(pbuf + line_start), i - line_start);
                                if (i < n) sys3(SYS_write, df, (i64)"\n", 1);
                                out += i - line_start;
                            }
                            line_start = i + 1;
                        }
                    }
                    sys1(SYS_fsync, df);
                    sys1(SYS_close, df);
                    mlog("ohos.para filtered bytes", out);
                }
            }
        }
    }
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr", 0755);
    i64 r = mount_retry("overlay", "/usr", "overlay", 0,
                        "lowerdir=/mnt/sysro,upperdir=/mnt/ovl/upper,workdir=/mnt/ovl/work", "usr overlay");
    if (r != 0) {
        r = mount_retry("/dev/loop0", "/usr", "erofs", MS_RDONLY, 0, "usr erofs");
    }
    logboth("H7DS: /usr ready\n");

    /* bind the recovery cache into the new root: the LD_PRELOAD tracer writes
     * /cache/h7hook.log there so we can read it after the reset. */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/cache", 0755);
        i64 cb = sys6(SYS_mount, (i64)"/mnt/cache", (i64)"/usr/cache", 0, 4096 /*MS_BIND*/, 0, 0);
        mlog("bind usr cache", cb);
    }

    /* donor trees + basic fs under /usr */
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/vendor", 0755);
    mlog("mount vendor", mount_retry("/dev/loop1", "/usr/vendor", "erofs", MS_RDONLY, 0, "mount vendor"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/chip_prod", 0755);
    mlog("mount chip_prod", mount_retry("/dev/loop2", "/usr/chip_prod", "erofs", MS_RDONLY, 0, "mount chip_prod"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/sys_prod", 0755);
    mlog("mount sys_prod", mount_retry("/dev/loop3", "/usr/sys_prod", "erofs", MS_RDONLY, 0, "mount sys_prod"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/cust", 0755);
    mlog("mount cust", mount_retry("/dev/loop4", "/usr/cust", "erofs", MS_RDONLY, 0, "mount cust"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/proc", 0755);
    mlog("mount uproc", mount_retry("proc", "/usr/proc", "proc", 0, 0, "mount uproc"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/sys", 0755);
    mlog("mount usys", mount_retry("sysfs", "/usr/sys", "sysfs", 0, 0, "mount usys"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev", 0755);
    mlog("mount udev", mount_retry("tmpfs", "/usr/dev", "tmpfs", 0, "size=64m,mode=0755", "mount udev"));

    /* create fake nodes for the Kirin devices the donor init waits for; this
     * lets its pre-init `wait` commands succeed instantly instead of 5 s
     * timeouts each. All are char devices pointing at /dev/null (or dirs). */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/block", 0755);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/block/by-name", 0755);
        const char *fakes[13] = {
            "/usr/dev/block/by-name/oeminfo",
            "/usr/dev/block/by-name/nvme",
            "/usr/dev/block/by-name/secure_storage",
            "/usr/dev/block/by-name/userdata",
            "/usr/dev/block/by-name/bootctrl",
            "/usr/dev/block/by-name/version",
            "/usr/dev/hicrypto",
            "/usr/dev/nve0",
            "/usr/dev/tc_ns_client",
            "/usr/dev/code_sign",
            "/usr/dev/xpm",
            "/usr/dev/encaps"
        };
        for (int fi = 0; fi < 12; fi++) {
            sys3(SYS_unlinkat, AT_FDCWD, (i64)fakes[fi], 0);
            sys4(SYS_mknodat, AT_FDCWD, (i64)fakes[fi], S_IFCHR | 0666, makedev(1, 3));
        }
        mlog("fake dev nodes", 13);
    }
    /* real device nodes inside the H7 root: without a working urandom every
     * libc++ service aborts in random_device and dies. */
    {
        struct { const char *path; int maj; int min; int mode; } rn[] = {
            {"/usr/dev/urandom", 1, 9, 0666},
            {"/usr/dev/random", 1, 8, 0666},
            {"/usr/dev/null", 1, 3, 0666},
            {"/usr/dev/zero", 1, 5, 0666},
            {"/usr/dev/full", 1, 7, 0666},
            {"/usr/dev/tty", 5, 0, 0666},
            {"/usr/dev/ptmx", 5, 2, 0666},
            {"/usr/dev/console", 5, 1, 0600},
            {"/usr/dev/binder", 484, 1, 0666},
            {"/usr/dev/hwbinder", 484, 2, 0666},
            {"/usr/dev/vndbinder", 484, 3, 0666},
        };
        int ok = 0;
        for (int i = 0; i < 11; i++) {
            sys3(SYS_unlinkat, AT_FDCWD, (i64)rn[i].path, 0);
            i64 r = sys4(SYS_mknodat, AT_FDCWD, (i64)rn[i].path,
                         S_IFCHR | rn[i].mode, makedev(rn[i].maj, rn[i].min));
            if (r == 0) ok++;
        }
        mlog("real dev nodes ok", ok);
    }
    /* binderfs gives real binder devices on this kernel (major 484 is binderfs) */
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/binderfs", 0755);
        i64 mb = sys6(SYS_mount, (i64)"binder", (i64)"/usr/dev/binderfs",
                      (i64)"binder", 0, 0, 0);
        mlog("mount binderfs", mb);
        status_log("binderfs_mount", mb);
        if (mb == 0) {
            SYS_UNLINK_DEV("/usr/dev/binder");
            SYS_UNLINK_DEV("/usr/dev/hwbinder");
            SYS_UNLINK_DEV("/usr/dev/vndbinder");
            sys3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)"/usr/dev/binder");
            sys3(SYS_symlinkat, (i64)"binderfs/hwbinder", AT_FDCWD, (i64)"/usr/dev/hwbinder");
            sys3(SYS_symlinkat, (i64)"binderfs/vndbinder", AT_FDCWD, (i64)"/usr/dev/vndbinder");
            mlog("binderfs symlinks", 1);
            {
                int bf = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/usr/dev/binder", O_RDWR, 0, 0, 0);
                mlog("binder open fd", bf);
                status_log("binder_open_fd", bf);
                if (bf >= 0) sys1(SYS_close, bf);
            }
        }
    }
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/tmp", 0755);
    mlog("mount utmp", mount_retry("tmpfs", "/usr/tmp", "tmpfs", 0, "size=64m,mode=0777", "mount utmp"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/data", 0755);
    mlog("mount udata", mount_retry("/dev/loop5", "/usr/data", "f2fs", 0, 0, "mount udata"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/metadata", 0755);
    mlog("mount umeta", mount_retry("/dev/loop6", "/usr/metadata", "ext4", 0, 0, "mount umeta"));
    sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/log", 0755);
    mlog("mount ulog", mount_retry("/dev/sda10", "/usr/log", "ext4", 0, 0, "mount ulog"));
    /* DBY VDI: replace Kirin composer/buffer VDI with our msm DRM/KMS versions */
    {
        i64 mk1 = sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
        i64 mk2 = sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/dri", 0755);
        i64 mn1 = sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
        i64 mn2 = sys4(SYS_mknodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
        i64 ch1 = sys4(SYS_fchmodat, AT_FDCWD, (i64)"/dev/dri/card0", 0666, 0);
        i64 ch2 = sys4(SYS_fchmodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", 0666, 0);
        int ofd = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/dev/dri/card0", 2 /*O_RDWR*/, 0, 0, 0);
        status_log("vdi_mkdir_dev", mk1);
        status_log("vdi_mkdir_usrdev", mk2);
        status_log("vdi_mknod_dev", mn1);
        status_log("vdi_mknod_usrdev", mn2);
        status_log("vdi_chmod_dev", ch1);
        status_log("vdi_chmod_usrdev", ch2);
        status_log("vdi_open_card", ofd);
        if (ofd >= 0) sys1(SYS_close, ofd);
        mlog("vdi inject", vdi_inject());
        if (vdi_file_exists(VDI_DIR_A "/SELFTEST_ON")) {
            mlog("vdi selftest requested", 1);
            i64 sr = vdi_selftest(6);
            mlog("vdi selftest result", sr);
            status_log("vdi_selftest_result", sr);
        }
    }

    /* verify the stub is visible through the overlay new root */
    {
        int vf = open_rd("/usr/system/lib64/init/libinit_bootDetector.z.so");
        mlog("stub verify fd", vf);
        if (vf >= 0) {
            char vb[16];
            i64 vn = sys3(SYS_read, vf, (i64)vb, 16);
            mlog("stub verify read", vn);
            sys1(SYS_close, vf);
        }
    }
    /* raise the unix dgram queue so hilog datagrams are not dropped */
    write_sysctl("/usr/proc/sys/net/unix/max_dgram_qlen", "600");
    mlog("set max_dgram_qlen", 600);

    /* fake hilog socket inside the new root (capture init HiLog) */
    int sock = -1, dumpfd = -1, txtfd = -1;
    {
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix", 0777);
        sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/unix/socket", 0777);
        struct sockaddr_un {
            unsigned short sun_family;
            char sun_path[108];
        } sa;
        for (int i = 0; i < (int)sizeof(sa); i++) ((char *)&sa)[i] = 0;
        sa.sun_family = AF_UNIX;
        const char *p2 = "/usr/dev/unix/socket/hilogInput";
        int j = 0; while (p2[j]) { sa.sun_path[j] = p2[j]; j++; }
        sock = (int)sys3(SYS_socket, AF_UNIX, SOCK_DGRAM, 0);
        mlog("hilog socket fd", sock);
        if (sock >= 0) {
            int rcvbuf = 1 << 20;
            sys6(SYS_setsockopt, sock, SOL_SOCKET, SO_RCVBUF, (i64)&rcvbuf, 4, 0);
            sys3(SYS_unlinkat, AT_FDCWD, (i64)p2, 0);
            i64 br = sys3(SYS_bind, sock, (i64)&sa, sizeof(sa));
            mlog("hilog bind", br);
            sys4(SYS_fchmodat, AT_FDCWD, (i64)p2, 0222, 0);
            dumpfd = open_wr("/mnt/cache/h7-bringup/hilog.bin");
            txtfd = open_wr("/mnt/cache/h7-bringup/hilog.txt");
            mlog("hilog dump fd", dumpfd);
            mlog("hilog txt fd", txtfd);
        }
    }
    if (sock >= 0) {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { hilog_catcher(sock, dumpfd, txtfd); sys1(SYS_exit, 0); }
        mlog("hilog catcher pid", pid);
        sys1(SYS_close, sock);
        if (dumpfd >= 0) sys1(SYS_close, dumpfd);
        if (txtfd >= 0) sys1(SYS_close, txtfd);
    }

    /* H7-side parameter helpers (probe init trigger machinery) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"persist.init.bootevent.enable";
            av[3] = (char *)"true";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 20000, "/mnt/cache/h7-bringup/param-bootevent.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper 1 pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"bootevent.boot.completed";
            av[3] = (char *)"true";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 36000, "/mnt/cache/h7-bringup/param-completed.log");
            ;
        }
        mlog("param helper 2 pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"h7.a";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 24000, "/mnt/cache/h7-bringup/param-a.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper 3 pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"h7.b";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 28000, "/mnt/cache/h7-bringup/param-b.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper b pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            char *av[5];
            av[0] = (char *)"/system/bin/param";
            av[1] = (char *)"set";
            av[2] = (char *)"h7.samgr";
            av[3] = (char *)"1";
            av[4] = 0;
            run_h7_tool("/system/bin/param", av, 32000, "/mnt/cache/h7-bringup/param-samgr.log");
            sys1(SYS_exit, 0);
        }
        mlog("param helper samgr pid", pid);
    }
    {
        /* binder feature probe (host root, static binary): /binder_probe */
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int slept = 0;
            while (slept < 6000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            int lf = open_wr("/mnt/cache/h7-bringup/binder-probe.log");
            if (lf >= 0) { sys3(24 /*dup3*/, lf, 1, 0); sys3(24, lf, 2, 0); }
            char *ba[2]; ba[0] = (char *)"/binder_probe"; ba[1] = 0;
            char *be[2]; be[0] = (char *)"PATH=/"; be[1] = 0;
            sys3(SYS_execve, (i64)"/binder_probe", (i64)ba, (i64)be);
            sys1(SYS_exit, 0);
        }
        mlog("binder probe pid", pid);
    }

    /* PID1 introspection child: see what H7 init's root looks like from outside */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int slept = 0;
            while (slept < 12000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            int lf = open_wr("/mnt/cache/h7-bringup/pid1-probe.log");
            if (lf < 0) sys1(SYS_exit, 0);
            char b[2048];
            const char *paths[4];
            paths[0] = "/proc/1/root";
            paths[1] = "/proc/1/cwd";
            paths[2] = "/proc/1/ns/mnt";
            paths[3] = "/proc/1/exe";
            for (int i = 0; i < 4; i++) {
                i64 n = sys4(78 /*SYS_readlinkat*/, AT_FDCWD, (i64)paths[i], (i64)b, 512);
                write_cstr(lf, paths[i]);
                write_cstr(lf, " -> ");
                if (n > 0) sys3(SYS_write, lf, (i64)b, n);
                else write_int(lf, n);
                write_cstr(lf, "\n");
            }
            /* list /proc/1/root/system/bin */
            int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc/1/root/system/bin", O_RDONLY | O_DIRECTORY, 0, 0, 0);
            write_cstr(lf, "open /proc/1/root/system/bin -> ");
            write_int(lf, df);
            write_cstr(lf, "\n");
            if (df >= 0) {
                i64 n = sys3(SYS_getdents64, df, (i64)b, 2000);
                write_cstr(lf, "getdents64 -> ");
                write_int(lf, n);
                write_cstr(lf, "\n");
                if (n > 0) sys3(SYS_write, lf, (i64)b, n);
                sys1(SYS_close, df);
            }
            /* mountinfo of PID1 */
            int mf = open_rd("/proc/1/mountinfo");
            write_cstr(lf, "\n=== /proc/1/mountinfo ===\n");
            if (mf >= 0) {
                i64 total = 0;
                for (;;) {
                    i64 n = sys3(SYS_read, mf, (i64)b, 2000);
                    if (n <= 0) break;
                    sys3(SYS_write, lf, (i64)b, n);
                    total += n;
                    if (total > 12000) break;
                }
                sys1(SYS_close, mf);
            }
            /* ns comparison */
            {
                char n1[64], n2[64];
                i64 a = sys4(78, AT_FDCWD, (i64)"/proc/self/ns/mnt", (i64)n1, 60);
                i64 b2 = sys4(78, AT_FDCWD, (i64)"/proc/1/ns/mnt", (i64)n2, 60);
                write_cstr(lf, "self ns mnt -> ");
                if (a > 0) sys3(SYS_write, lf, (i64)n1, a); else write_int(lf, a);
                write_cstr(lf, "\npid1 ns mnt -> ");
                if (b2 > 0) sys3(SYS_write, lf, (i64)n2, b2); else write_int(lf, b2);
                write_cstr(lf, "\n");
            }
            /* stat/open samgr via /proc/1/root */
            {
                char sb[128];
                for (int k = 0; k < 128; k++) sb[k] = 0;
                i64 r = sys4(79, AT_FDCWD, (i64)"/proc/1/root/system/bin/samgr", (i64)sb, 0);
                write_cstr(lf, "stat /proc/1/root/system/bin/samgr -> ");
                write_int(lf, r);
                write_cstr(lf, "\n");
                int f = (int)sys6(56 /*openat*/, AT_FDCWD, (i64)"/proc/1/root/system/bin/samgr", O_RDONLY, 0, 0, 0);
                write_cstr(lf, "open /proc/1/root/system/bin/samgr -> ");
                write_int(lf, f);
                write_cstr(lf, "\n");
                if (f >= 0) sys1(SYS_close, f);
            }
            /* reproduce init view: chroot /proc/1/root then stat /system/bin/* */
            {
                i64 gp = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
                if (gp == 0) {
                    int f2 = open_wr("/mnt/cache/h7-bringup/pid1-view.log");
                    if (f2 >= 0) { sys3(24, f2, 1, 0); }
                    i64 cr = sys1(SYS_chroot, (i64)"/proc/1/root");
                    char m[64]; int mi = 0;
                    const char *pre = "chroot(/proc/1/root) -> ";
                    while (*pre) m[mi++] = *pre++;
                    m[mi] = 0;
                    write_cstr(f2 >= 0 ? f2 : 1, m);
                    write_int(f2 >= 0 ? f2 : 1, cr);
                    write_cstr(f2 >= 0 ? f2 : 1, "\n");
                    const char *paths[4];
                    paths[0] = "/system";
                    paths[1] = "/system/bin";
                    paths[2] = "/system/bin/samgr";
                    paths[3] = "/system/bin/param";
                    for (int i = 0; i < 4; i++) {
                        char sb[128];
                        for (int k = 0; k < 128; k++) sb[k] = 0;
                        i64 r = sys4(79, AT_FDCWD, (i64)paths[i], (i64)sb, 0);
                        write_cstr(f2 >= 0 ? f2 : 1, paths[i]);
                        write_cstr(f2 >= 0 ? f2 : 1, " -> ");
                        write_int(f2 >= 0 ? f2 : 1, r);
                        write_cstr(f2 >= 0 ? f2 : 1, "\n");
                    }
                    if (f2 >= 0) sys1(SYS_close, f2);
                    sys1(SYS_exit, 0);
                }
                sys4(260 /*SYS_wait4*/, gp, 0, 0, 0);
            }
            sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("pid1 probe pid", pid);
    }
    /* direct samgr probe: late exec after H7 init has set up /dev & sockets */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            i64 slept = 0;
            while (slept < 18000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            int lf = open_wr("/mnt/cache/h7-bringup/samgr-test.log");
            if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
            sys1(SYS_chroot, (i64)"/usr");
            sys1(SYS_chdir, (i64)"/");
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0660, makedev(1, 11));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0660, makedev(5, 1));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
            char *av[2];
            av[0] = (char *)"/system/bin/samgr";
            av[1] = 0;
            char *ev[4];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = 0;
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        mlog("direct samgr probe pid", pid);
    }
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int lf = open_wr("/mnt/cache/h7-bringup/samgr-status.log");
            i64 marks[3];
            marks[0] = 25000; marks[1] = 35000; marks[2] = 60000;
            i64 slept = 0;
            int mi = 0;
            while (mi < 3) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
                if (slept < marks[mi]) continue;
                /* scan /proc for comm == samgr */
                int found = 0, binder_fds = 0, pid_seen = 0;
                int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc", O_RDONLY | O_DIRECTORY, 0, 0, 0);
                if (df >= 0) {
                    char dbuf[4096];
                    for (;;) {
                        i64 n = sys3(SYS_getdents64, df, (i64)dbuf, 4000);
                        if (n <= 0) break;
                        i64 off = 0;
                        while (off < n) {
                            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
                            const char *nm = dbuf + off + 19;
                            int is_num = 1;
                            for (const char *q = nm; *q; q++) if (*q < '0' || *q > '9') { is_num = 0; break; }
                            if (is_num) {
                                char cp[64];
                                int ci = 0;
                                const char *pre = "/proc/";
                                while (*pre) cp[ci++] = *pre++;
                                for (const char *q = nm; *q && ci < 50; q++) cp[ci++] = *q;
                                const char *suf = "/comm";
                                while (*suf) cp[ci++] = *suf++;
                                cp[ci] = 0;
                                int cf = open_rd(cp);
                                if (cf >= 0) {
                                    char cbuf[32];
                                    i64 cn = sys3(SYS_read, cf, (i64)cbuf, 30);
                                    sys1(SYS_close, cf);
                                    if (cn > 4 && cbuf[0] == 's' && cbuf[1] == 'a' && cbuf[2] == 'm' && cbuf[3] == 'g' && cbuf[4] == 'r') {
                                        found = 1;
                                        /* count binder fds by scanning /proc/<pid>/fd readlinks */
                                        char fdpath[64]; int fi = 0;
                                        const char *pre2 = "/proc/";
                                        while (*pre2) fdpath[fi++] = *pre2++;
                                        for (const char *q = nm; *q && fi < 50; q++) fdpath[fi++] = *q;
                                        const char *suf2 = "/fd";
                                        while (*suf2) fdpath[fi++] = *suf2++;
                                        fdpath[fi] = 0;
                                        int fdf = (int)sys6(SYS_openat, AT_FDCWD, (i64)fdpath, O_RDONLY | O_DIRECTORY, 0, 0, 0);
                                        if (fdf >= 0) {
                                            char fdb[2048];
                                            for (;;) {
                                                i64 fn = sys3(SYS_getdents64, fdf, (i64)fdb, 2000);
                                                if (fn <= 0) break;
                                                i64 fo = 0;
                                                while (fo < fn) {
                                                    unsigned short rl = *(unsigned short *)(fdb + fo + 16);
                                                    const char *fname = fdb + fo + 19;
                                                    int is_n2 = 1;
                                                    for (const char *q = fname; *q; q++) if (*q < '0' || *q > '9') { is_n2 = 0; break; }
                                                    if (is_n2) {
                                                        char lp[80]; int li = 0;
                                                        const char *pre3 = "/proc/";
                                                        while (*pre3) lp[li++] = *pre3++;
                                                        for (const char *q = nm; *q && li < 50; q++) lp[li++] = *q;
                                                        const char *m3 = "/fd/";
                                                        while (*m3) lp[li++] = *m3++;
                                                        for (const char *q = fname; *q && li < 70; q++) lp[li++] = *q;
                                                        lp[li] = 0;
                                                        char lb[128]; int lbi = 0;
                                                        i64 ln = sys4(78, AT_FDCWD, (i64)lp, (i64)lb, 100);
                                                        if (ln > 0) {
                                                            for (i64 k2 = 0; k2 + 6 <= ln; k2++) {
                                                                if (lb[k2]=='b'&&lb[k2+1]=='i'&&lb[k2+2]=='n'&&lb[k2+3]=='d'&&lb[k2+4]=='e'&&lb[k2+5]=='r') binder_fds++;
                                                            }
                                                        }
                                                    }
                                                    fo += rl;
                                                }
                                            }
                                            sys1(SYS_close, fdf);
                                        }
                                    }
                                }
                            }
                            off += reclen;
                        }
                    }
                    sys1(SYS_close, df);
                }
                char sb[128]; int si = 0;
                const char *t1 = "t=";
                while (*t1) sb[si++] = *t1++;
                si += (int)fb_u2s(sb + si, (i64)slept);
                const char *t2 = "ms samgr_alive=";
                while (*t2) sb[si++] = *t2++;
                sb[si++] = (char)('0' + found);
                const char *t3 = " binder_fds=";
                while (*t3) sb[si++] = *t3++;
                si += (int)fb_u2s(sb + si, (i64)binder_fds);
                sb[si++] = '\n';
                sys3(SYS_write, lf, (i64)sb, si);
                mlog("samgr sample", (found * 100) + binder_fds);
                mi++;
            }
            sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("samgr sampler pid", pid);
    }
    /* late /dev refresh for B0 runner services (force unlink + mknod in chroot view) */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            i64 slept = 0;
            while (slept < 18000) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            const char *nodes[8];
            i64 shapes[8];
            nodes[0] = "/usr/dev/kmsg";    shapes[0] = makedev(1, 11);
            nodes[1] = "/usr/dev/null";    shapes[1] = makedev(1, 3);
            nodes[2] = "/usr/dev/zero";    shapes[2] = makedev(1, 5);
            nodes[3] = "/usr/dev/random";  shapes[3] = makedev(1, 8);
            nodes[4] = "/usr/dev/urandom"; shapes[4] = makedev(1, 9);
            nodes[5] = "/usr/dev/console"; shapes[5] = makedev(5, 1);
            nodes[6] = "/usr/dev/tty";     shapes[6] = makedev(5, 0);
            nodes[7] = "/usr/dev/ptmx";    shapes[7] = makedev(5, 2);
            int made = 0;
            for (int i = 0; i < 8; i++) {
                sys3(SYS_unlinkat, AT_FDCWD, (i64)nodes[i], 0);
                i64 r = sys4(SYS_mknodat, AT_FDCWD, (i64)nodes[i], S_IFCHR | 0666, shapes[i]);
                if (r == 0) made++;
                mlog(nodes[i], r);
            }
            sys3(SYS_mkdirat, AT_FDCWD, (i64)"/usr/dev/dri", 0755);
            sys3(SYS_unlinkat, AT_FDCWD, (i64)"/usr/dev/dri/card0", 0);
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/usr/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
            /* make the pseudo devices usable by non-root H7 services (samgr uid 5555 etc.) */
            const char *chmods[8];
            int modes[8];
            chmods[0] = "/usr/dev/kmsg";            modes[0] = 0666;
            chmods[1] = "/usr/dev/binderfs";        modes[1] = 0755;
            chmods[2] = "/usr/dev/binderfs/binder"; modes[2] = 0666;
            chmods[3] = "/usr/dev/binderfs/hwbinder"; modes[3] = 0666;
            chmods[4] = "/usr/dev/binderfs/vndbinder"; modes[4] = 0666;
            chmods[5] = "/usr/dev/dri/card0";       modes[5] = 0666;
            chmods[6] = "/usr/dev/unix";            modes[6] = 0755;
            chmods[7] = "/usr/dev/unix/socket";     modes[7] = 0777;
            for (int i = 0; i < 8; i++) {
                sys4(SYS_fchmodat, AT_FDCWD, (i64)chmods[i], modes[i], 0);
            }
            /* /dev/binder style symlinks into binderfs */
            const char *links[3];
            const char *targets[3];
            links[0] = "/usr/dev/binder";    targets[0] = "/dev/binderfs/binder";
            links[1] = "/usr/dev/hwbinder";  targets[1] = "/dev/binderfs/hwbinder";
            links[2] = "/usr/dev/vndbinder"; targets[2] = "/dev/binderfs/vndbinder";
            for (int i = 0; i < 3; i++) {
                sys3(SYS_unlinkat, AT_FDCWD, (i64)links[i], 0);
                sys3(36 /*SYS_symlinkat*/, (i64)targets[i], AT_FDCWD, (i64)links[i]);
            }
            status_log("devrefresh_perm", 1);
            status_log("devrefresh_made", made);
            sys1(SYS_exit, 0);
        }
        mlog("devrefresh pid", pid);
    }
    /* root-mode service runner for bring-up (samgr/hdf/composer/allocator) */
    {
        const char *svc_tags[4];
        i64 svc_delays[4];
        const char *svc_paths[4];
        const char *svc_argv[4][8];
        const char *svc_argp[4];
        svc_tags[0] = "root-samgr";       svc_delays[0] = 20000;
        svc_paths[0] = "/system/bin/samgr";
        svc_argv[0][0] = "/system/bin/samgr"; svc_argv[0][1] = 0;
        svc_argp[0] = 0;
        svc_tags[1] = "root-hdf";         svc_delays[1] = 22000;
        svc_paths[1] = "/system/bin/hdf_devmgr";
        svc_argv[1][0] = "/system/bin/hdf_devmgr"; svc_argv[1][1] = 0;
        svc_argp[1] = 0;
        svc_tags[2] = "root-composer";    svc_delays[2] = 24000;
        svc_paths[2] = "/vendor/bin/hdf_devhost";
        svc_argv[2][0] = "/vendor/bin/hdf_devhost"; svc_argv[2][1] = "-i"; svc_argv[2][2] = "12";
        svc_argv[2][3] = "-n"; svc_argv[2][4] = "composer_host"; svc_argv[2][5] = "-p";
        svc_argv[2][6] = "-8"; svc_argv[2][7] = 0;
        svc_argp[2] = 0;
        svc_tags[3] = "root-allocator";   svc_delays[3] = 26000;
        svc_paths[3] = "/vendor/bin/hdf_devhost";
        svc_argv[3][0] = "/vendor/bin/hdf_devhost"; svc_argv[3][1] = "-i"; svc_argv[3][2] = "11";
        svc_argv[3][3] = "-n"; svc_argv[3][4] = "allocator_host"; svc_argv[3][5] = 0;
        svc_argp[3] = 0;
        for (int si = 0; si < 4; si++) {
            i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
            if (pid == 0) {
                i64 slept = 0;
                while (slept < svc_delays[si]) {
                    struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                    ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                    sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    slept += 100;
                }
                sys1(SYS_chroot, (i64)"/usr");
                sys1(SYS_chdir, (i64)"/");
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/dri", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/binderfs", 0755);
                sys3(SYS_mkdirat, AT_FDCWD, (i64)"/dev/unix/socket", 0777);
                sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/kmsg", 0);
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0666, makedev(1, 11));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/null", S_IFCHR | 0666, makedev(1, 3));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/zero", S_IFCHR | 0666, makedev(1, 5));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/random", S_IFCHR | 0666, makedev(1, 8));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/urandom", S_IFCHR | 0666, makedev(1, 9));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/console", S_IFCHR | 0666, makedev(5, 1));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/tty", S_IFCHR | 0666, makedev(5, 0));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/ptmx", S_IFCHR | 0666, makedev(5, 2));
                sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/dri/card0", S_IFCHR | 0666, makedev(226, 0));
                sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/binder", 0);
                sys3(SYS_symlinkat, (i64)"binderfs/binder", AT_FDCWD, (i64)"/dev/binder");
                int lf;
                if (si == 0) lf = open_wr("/mnt/cache/h7-bringup/root-samgr.log");
                else if (si == 1) lf = open_wr("/mnt/cache/h7-bringup/root-hdf.log");
                else if (si == 2) lf = open_wr("/mnt/cache/h7-bringup/root-composer.log");
                else lf = open_wr("/mnt/cache/h7-bringup/root-allocator.log");
                if (lf >= 0) { sys3(24, lf, 1, 0); sys3(24, lf, 2, 0); }
                char *ev[4];
                ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
                ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
                ev[2] = (char *)"HOME=/";
                ev[3] = 0;
                sys3(SYS_execve, (i64)svc_paths[si], (i64)svc_argv[si], (i64)ev);
                sys1(SYS_exit, 0);
            }
            mlog(svc_tags[si], pid);
        }
    }
    /* status sampler for the two root services */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) {
            int lf = open_wr("/mnt/cache/h7-bringup/root-svc-status.log");
            i64 slept = 0;
            for (int round = 0; round < 14; round++) {
                while (slept < (i64)(26000 + round * 8000)) {
                    struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                    ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                    sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    slept += 100;
                }
                int n_samgr = 0, n_hdf = 0, n_comp = 0, n_alloc = 0, b_samgr = 0, b_hdf = 0;
                int df = (int)sys6(SYS_openat, AT_FDCWD, (i64)"/proc", O_RDONLY | O_DIRECTORY, 0, 0, 0);
                if (df >= 0) {
                    char dbuf[4096];
                    for (;;) {
                        i64 n = sys3(SYS_getdents64, df, (i64)dbuf, 4000);
                        if (n <= 0) break;
                        i64 off = 0;
                        while (off < n) {
                            unsigned short reclen = *(unsigned short *)(dbuf + off + 16);
                            const char *nm = dbuf + off + 19;
                            int is_num = 1;
                            for (const char *q = nm; *q; q++) if (*q < '0' || *q > '9') { is_num = 0; break; }
                            if (is_num) {
                                char cp[64]; int ci = 0;
                                const char *pre = "/proc/";
                                while (*pre) cp[ci++] = *pre++;
                                for (const char *q = nm; *q && ci < 50; q++) cp[ci++] = *q;
                                const char *suf = "/comm";
                                while (*suf) cp[ci++] = *suf++;
                                cp[ci] = 0;
                                int cf = open_rd(cp);
                                char cbuf[32]; i64 cn = 0;
                                if (cf >= 0) { cn = sys3(SYS_read, cf, (i64)cbuf, 30); sys1(SYS_close, cf); }
                                int is_samgr = 0, is_hdf = 0, is_comp = 0, is_alloc = 0;
                                if (cn >= 5) {
                                    if (cbuf[0]=='s'&&cbuf[1]=='a'&&cbuf[2]=='m'&&cbuf[3]=='g'&&cbuf[4]=='r') is_samgr = 1;
                                    if (cn >= 10 && cbuf[0]=='h'&&cbuf[1]=='d'&&cbuf[2]=='f'&&cbuf[3]=='_'&&cbuf[4]=='d'&&cbuf[5]=='e'&&cbuf[6]=='v'&&cbuf[7]=='m'&&cbuf[8]=='g'&&cbuf[9]=='r') is_hdf = 1;
                                    if (cn >= 13 && cbuf[0]=='c'&&cbuf[1]=='o'&&cbuf[2]=='m'&&cbuf[3]=='p'&&cbuf[4]=='o'&&cbuf[5]=='s'&&cbuf[6]=='e'&&cbuf[7]=='r'&&cbuf[8]=='_'&&cbuf[9]=='h') is_comp = 1;
                                    if (cn >= 14 && cbuf[0]=='a'&&cbuf[1]=='l'&&cbuf[2]=='l'&&cbuf[3]=='o'&&cbuf[4]=='c'&&cbuf[5]=='a'&&cbuf[6]=='t'&&cbuf[7]=='o'&&cbuf[8]=='r'&&cbuf[9]=='_') is_alloc = 1;
                                }
                                if (is_samgr || is_hdf || is_comp || is_alloc) {
                                    /* count binder fds */
                                    char fdpath[64]; int fi = 0;
                                    const char *p2 = "/proc/";
                                    while (*p2) fdpath[fi++] = *p2++;
                                    for (const char *q = nm; *q && fi < 50; q++) fdpath[fi++] = *q;
                                    const char *p3 = "/fd";
                                    while (*p3) fdpath[fi++] = *p3++;
                                    fdpath[fi] = 0;
                                    int fdf = (int)sys6(SYS_openat, AT_FDCWD, (i64)fdpath, O_RDONLY | O_DIRECTORY, 0, 0, 0);
                                    int bcnt = 0;
                                    if (fdf >= 0) {
                                        char fb[2048];
                                        for (;;) {
                                            i64 fn = sys3(SYS_getdents64, fdf, (i64)fb, 2000);
                                            if (fn <= 0) break;
                                            i64 fo = 0;
                                            while (fo < fn) {
                                                unsigned short rl = *(unsigned short *)(fb + fo + 16);
                                                const char *fname = fb + fo + 19;
                                                int is_n2 = 1;
                                                for (const char *q = fname; *q; q++) if (*q < '0' || *q > '9') { is_n2 = 0; break; }
                                                if (is_n2) {
                                                    char lp[80]; int li = 0;
                                                    const char *p4 = "/proc/";
                                                    while (*p4) lp[li++] = *p4++;
                                                    for (const char *q = nm; *q && li < 50; q++) lp[li++] = *q;
                                                    const char *p5 = "/fd/";
                                                    while (*p5) lp[li++] = *p5++;
                                                    for (const char *q = fname; *q && li < 70; q++) lp[li++] = *q;
                                                    lp[li] = 0;
                                                    char lb[128];
                                                    i64 ln = sys4(78 /*readlinkat*/, AT_FDCWD, (i64)lp, (i64)lb, 100);
                                                    if (ln > 0) {
                                                        for (i64 k2 = 0; k2 + 6 <= ln; k2++) {
                                                            if (lb[k2]=='b'&&lb[k2+1]=='i'&&lb[k2+2]=='n'&&lb[k2+3]=='d'&&lb[k2+4]=='e'&&lb[k2+5]=='r') bcnt++;
                                                        }
                                                    }
                                                }
                                                fo += rl;
                                            }
                                        }
                                        sys1(SYS_close, fdf);
                                    }
                                    if (is_samgr) { n_samgr++; b_samgr += bcnt; }
                                    if (is_hdf) { n_hdf++; b_hdf += bcnt; }
                                    if (is_comp) n_comp++;
                                    if (is_alloc) n_alloc++;
                                }
                            }
                            off += reclen;
                        }
                    }
                    sys1(SYS_close, df);
                }
                char sb[128]; int si2 = 0;
                const char *h1 = "t=";
                while (*h1) sb[si2++] = *h1++;
                si2 += (int)fb_u2s(sb + si2, (i64)slept);
                const char *h2 = "ms samgr=";
                while (*h2) sb[si2++] = *h2++;
                sb[si2++] = (char)('0' + n_samgr);
                const char *h3 = " hdf=";
                while (*h3) sb[si2++] = *h3++;
                sb[si2++] = (char)('0' + n_hdf);
                const char *h4 = " binder_samgr=";
                while (*h4) sb[si2++] = *h4++;
                si2 += (int)fb_u2s(sb + si2, (i64)b_samgr);
                const char *h5 = " binder_hdf=";
                while (*h5) sb[si2++] = *h5++;
                si2 += (int)fb_u2s(sb + si2, (i64)b_hdf);
                const char *h6 = " comp=";
                while (*h6) sb[si2++] = *h6++;
                sb[si2++] = (char)('0' + n_comp);
                const char *h7 = " alloc=";
                while (*h7) sb[si2++] = *h7++;
                sb[si2++] = (char)('0' + n_alloc);
                sb[si2++] = '\n';
                if (lf >= 0) sys3(SYS_write, lf, (i64)sb, si2);
                mlog("rootsvc sample", (n_samgr * 1000) + (n_hdf * 100) + (b_samgr * 10) + b_hdf);
            }
            if (lf >= 0) sys1(SYS_close, lf);
            sys1(SYS_exit, 0);
        }
        mlog("root-svc sampler pid", pid);
    }
    /* logger child */
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { logger_child("/mnt/cache/h7-bringup/h7-kmsg-ds.txt", "/mnt/cache/h7-bringup/h7-snap-ds.txt"); sys1(SYS_exit, 0); }
        mlog("logger pid", pid);
    }

    /* DRM/framebuffer live-log child (skipped for a one-time VDI selftest run) */
    if (!vdi_file_exists(VDI_DIR_A "/SELFTEST_ON"))
    {
        i64 pid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (pid == 0) { fb_screen_child(); sys1(SYS_exit, 0); }
        mlog("fb log pid", pid);
    }

    /* record presence of paths implicated in SERVICE_ATTR_INVALID */
    {
        struct { const char *p; } chk[] = {
            {"/mnt/sysro/system/bin/samgr"},
            {"/mnt/sysro/system/etc/sandbox/system-sandbox.json"},
            {"/mnt/sysro/system/etc/sandbox/chipset-sandbox.json"},
            {"/mnt/sysro/system/etc/seccomp"},
            {"/mnt/sysro/system/etc/group"},
            {"/mnt/sysro/system/etc/passwd"},
            {0}
        };
        for (int i = 0; chk[i].p; i++) {
            char st[64]; int n = 0;
            const char *q = chk[i].p;
            while (*q && n < 60) st[n++] = *q++;
            st[n] = 0;
            char sbuf[128];
            for (int k = 0; k < 128; k++) sbuf[k] = 0;
            i64 r = sys4(79 /* SYS_newfstatat */, AT_FDCWD, (i64)chk[i].p, (i64)sbuf, 0);
            mlog(st, r);
            status_log("stat", r);
        }
    }
    neutralise_cfg("boot_detector.cfg");
    neutralise_cfg("watchdog.cfg");
    neutralise_cfg("hilogd.cfg");
    status_log("cfg_overrides", 1);
    status_log("status_alive", 2);
    mask_cfg_dirs();
    patch_init_cfg();
    ring_write("=== CHROOT TO /usr ===\n", 23);
    ring_flush();

    /* post-mount stat checks: chroot /usr view of key binaries */
    {
        const char *paths[3];
        paths[0] = "/usr/system/bin/param";
        paths[1] = "/usr/system/bin/samgr";
        paths[2] = "/usr/system/bin/hwnffserver";
        for (int i = 0; i < 3; i++) {
            char sb[128];
            for (int k = 0; k < 128; k++) sb[k] = 0;
            i64 r = sys4(79 /*SYS_newfstatat*/, AT_FDCWD, (i64)paths[i], (i64)sb, 0);
            mlog(paths[i], r);
            status_log("stat2", r);
        }
    }
    /* static binaries (H7 init) ignore LD_PRELOAD; make any reboot() syscall
     * it issues fail by dropping CAP_SYS_BOOT from the bounding set before
     * exec(). */
    {
        i64 cr = sys6(SYS_prctl_k, PR_CAPBSET_DROP_k, CAP_SYS_BOOT_k, 0, 0, 0, 0);
        mlog("cap sys_boot drop", cr);
        status_log("cap_sys_boot_drop", cr);
    }
    /* chroot and exec the H7 second-stage init as PID1 */
    {
        i64 cr = sys1(SYS_chroot, (i64)"/usr");
        mlog("chroot", cr);
        sys1(SYS_chdir, (i64)"/");
        char *argv[4];
        argv[0] = (char *)"/bin/init";
        argv[1] = (char *)"--second-stage";
        argv[2] = (char *)"20000000";
        argv[3] = 0;
        char *envp[4];
        envp[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin:/sbin";
        envp[1] = (char *)"HOME=/";
        envp[2] = (char *)"LD_PRELOAD=/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so";
        envp[3] = 0;
        logboth("H7DS: exec /bin/init --second-stage\n");

        sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/kmsg", 0);   /* let H7 init create its own kmsg node (restore logging) */
    sys3(SYS_execve, (i64)"/bin/init", (i64)argv, (i64)envp);
    }
    mlog("exec second-stage FAILED", -999);
    logboth("H7DS: exec second-stage FAILED\n");
    reboot_system();
    sys1(SYS_exit, 0);
    for (;;) sleep_s(60);
}
