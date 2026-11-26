/* ptrace syscall tracer (v118): configurable target path/delay, logs syscalls + paths. */
static int ptlog_fd = -2;
static int pt_memfd = -1;
static i64 g_pt_pid = -1;
static const char *g_pt_target = "/system/bin/hdf_devmgr";
static i64 g_pt_delay_ms = 18000;

static int pt_u2s(char *b, i64 v)
{
    char t[24]; int n = 0;
    if (v < 0) { b[0] = '-'; return 1 + pt_u2s(b + 1, -v); }
    if (v == 0) { b[0] = '0'; return 1; }
    while (v > 0 && n < 23) { t[n++] = (char)('0' + (v % 10)); v /= 10; }
    for (int i = 0; i < n; i++) b[i] = t[n - 1 - i];
    return n;
}

static void ptlog(const char *tag, i64 a, i64 b, i64 c, i64 d, i64 e, i64 f)
{
    if (ptlog_fd == -2) {
        ptlog_fd = (int)sys4(SYS_openat, AT_FDCWD,
                             (i64)"/mnt/cache/h7-bringup/ptrace.log", 0x241, 0644);
    }
    if (ptlog_fd < 0) return;
    char buf[240]; int n = 0; int i = 0;
    for (; tag[i]; i++) buf[n++] = tag[i];
    i64 vals[6]; vals[0] = a; vals[1] = b; vals[2] = c;
    vals[3] = d; vals[4] = e; vals[5] = f;
    for (int q = 0; q < 6; q++) { buf[n++] = ' '; n += pt_u2s(buf + n, vals[q]); }
    buf[n++] = '\n';
    sys3(SYS_write, ptlog_fd, (i64)buf, n);
    sys1(82, ptlog_fd);
}

static void pt_open_mem(i64 pid)
{
    char p[48]; int n = 0;
    const char *pre = "/proc/";
    for (; pre[n]; n++) p[n] = pre[n];
    n += pt_u2s(p + n, pid);
    p[n++] = '/'; p[n++] = 'm'; p[n++] = 'e'; p[n++] = 'm';
    p[n] = 0;
    pt_memfd = (int)sys4(SYS_openat, AT_FDCWD, (i64)p, O_RDONLY, 0);
    ptlog("MEMFD", pt_memfd, 0, 0, 0, 0, 0);
}

static void ptlog_path(i64 addr)
{
    char s[96]; int n = 0;
    if (addr <= 0x10000) return;
    i64 got = sys4(67 /*pread64*/, pt_memfd, (i64)s, 90, addr);
    if (got <= 0 && g_pt_pid > 0) {
        if (pt_memfd >= 0) sys1(SYS_close, pt_memfd);
        pt_open_mem(g_pt_pid);
        got = sys4(67, pt_memfd, (i64)s, 90, addr);
    }
    if (got <= 0) return;
    for (int i = 0; i < got && i < 90; i++) { if (s[i] == 0) break; n++; }
    if (ptlog_fd == -2) {
        ptlog_fd = (int)sys4(SYS_openat, AT_FDCWD,
                             (i64)"/mnt/cache/h7-bringup/ptrace.log", 0x241, 0644);
    }
    if (ptlog_fd < 0) return;
    char buf[160]; int m = 0;
    const char *tag = "PATH ";
    for (int i = 0; tag[i]; i++) buf[m++] = tag[i];
    for (int i = 0; i < n && m < 150; i++) buf[m++] = s[i];
    buf[m++] = '\n';
    sys3(SYS_write, ptlog_fd, (i64)buf, m);
    sys1(82, ptlog_fd);
}

struct pt_regs64 { i64 r[31]; i64 sp; i64 pc; i64 pstate; };
struct pt_iov { void *base; i64 len; };

static int pt_getregs(i64 pid, struct pt_regs64 *rg)
{
    struct pt_iov iov;
    iov.base = (void *)rg;
    iov.len = (i64)sizeof(*rg);
    for (int k = 0; k < (int)sizeof(*rg); k++) ((char *)rg)[k] = 0;
    i64 r = sys4(117, 0x4204, pid, 1, (i64)&iov);
    return (int)r;
}

static void ptrace_launch(void)
{
    i64 tpid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (tpid == 0) {
        i64 rpid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (rpid == 0) {
            sys4(117, 0, 0, 0, 0);
            i64 self = sys1(172, 0);
            sys3(129, self, 19, 0);
            i64 slept = 0;
            while (slept < g_pt_delay_ms) {
                struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                ts.tv_sec = 0; ts.tv_nsec = 100 * 1000 * 1000;
                sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                slept += 100;
            }
            sys1(SYS_chroot, (i64)"/usr");
            sys1(SYS_chdir, (i64)"/");
            sys4(SYS_mknodat, AT_FDCWD, (i64)"/dev/kmsg", S_IFCHR | 0660, makedev(1, 11));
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
            {
                int mf = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0);
                if (mf >= 0) {
                    const char *mk = "R118-PTRACE-EXEC target\n";
                    int ml = 0; while (mk[ml]) ml++;
                    sys3(SYS_write, mf, (i64)mk, ml);
                    sys1(SYS_close, mf);
                }
            }
            char *av[2];
            av[0] = (char *)g_pt_target;
            av[1] = 0;
            char *ev[4];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = 0;
            sys3(SYS_execve, (i64)g_pt_target, (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        {
            int st = 0;
            sys4(260, rpid, (i64)&st, 0, 0);
            ptlog("TRACE-START", rpid, 0, 0, 0, 0, 0);
            g_pt_pid = rpid;
            pt_open_mem(rpid);
            struct pt_regs64 rg;
            int stops = 0;
            for (;;) {
                sys4(117, 24, rpid, 0, 0);
                int status = 0;
                i64 w = sys4(260, rpid, (i64)&status, 0, 0);
                if (w <= 0) { ptlog("TRACE-WAITFAIL", w, 0, 0, 0, 0, 0); break; }
                int stopped = ((status & 0xff) == 0x7f);
                int sig = (status >> 8) & 0xff;
                if (!stopped) { ptlog("TRACE-EXIT", status, 0, 0, 0, 0, 0); break; }
                if (sig != 0 && sig != 5) { ptlog("TRACE-SIGNAL", sig, 0, 0, 0, 0, 0); continue; }
                if (pt_getregs(rpid, &rg) != 0) continue;
                stops++;
                i64 nr = rg.r[8];
                ptlog(stops & 1 ? "E" : "X", nr, rg.r[0], rg.r[1], rg.r[2], rg.r[3], rg.r[4]);
                if (nr == 56 || nr == 59 || nr == 322 || nr == 78) ptlog_path(rg.r[1]);
                else if (nr == 221) ptlog_path(rg.r[0]);
            }
        }
        sys1(SYS_exit, 0);
    }
    mlog("ptrace tracer pid", tpid);
}
