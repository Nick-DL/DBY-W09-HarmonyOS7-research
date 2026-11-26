/* ptrace-based syscall tracer for render_service (task: locate the fatal syscall).
 * Inserted into h7_preinit as a single call before the fb child fork:
 *   - tracer process spawns render child under PTRACE_SYSCALL
 *   - render child sleeps 20s (to keep the original timing), then chroots and execs
 *   - every syscall entry/exit is appended+fsynced to /mnt/cache/h7-bringup/ptrace.log
 *     so the evidence survives the device reset.
 */
static int ptlog_fd = -2;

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
                             (i64)"/mnt/cache/h7-bringup/ptrace.log",
                             0x241 /*WRONLY|CREAT|TRUNC|APPEND*/, 0644);
    }
    if (ptlog_fd < 0) return;
    char buf[192]; int n = 0; int i = 0;
    for (; tag[i]; i++) buf[n++] = tag[i];
    const char *sep = " ";
    i64 vals[6]; vals[0] = a; vals[1] = b; vals[2] = c;
    vals[3] = d; vals[4] = e; vals[5] = f;
    for (int q = 0; q < 6; q++) {
        for (int k = 0; sep[k]; k++) buf[n++] = sep[k];
        n += pt_u2s(buf + n, vals[q]);
    }
    buf[n++] = '\n';
    sys3(SYS_write, ptlog_fd, (i64)buf, n);
    sys1(82 /*fsync*/, ptlog_fd);
}

struct pt_regs64 { i64 r[31]; i64 sp; i64 pc; i64 pstate; };

static void ptrace_render_launch(void)
{
    i64 tpid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (tpid == 0) {
        /* tracer: launch render child under ptrace */
        i64 rpid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (rpid == 0) {
            /* render child: PTRACE_TRACEME then stop so the tracer attaches */
            sys4(117 /*ptrace*/, 0 /*PTRACE_TRACEME*/, 0, 0, 0);
            i64 self = sys1(172 /*getpid*/, 0);
            sys3(129 /*kill*/, self, 19 /*SIGSTOP*/, 0);
            /* resumed by tracer: preserve original 20s delay */
            i64 slept = 0;
            while (slept < 20000) {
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
            {
                int mf = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/dev/kmsg", O_WRONLY, 0);
                if (mf >= 0) {
                    const char *mk = "R98-PTRACE-EXEC render now\n";
                    int ml = 0; while (mk[ml]) ml++;
                    sys3(SYS_write, mf, (i64)mk, ml);
                    sys1(SYS_close, mf);
                }
            }
            char *av[2];
            av[0] = (char *)"/system/bin/render_service";
            av[1] = 0;
            char *ev[4];
            ev[0] = (char *)"PATH=/system/bin:/vendor/bin:/bin";
            ev[1] = (char *)"LD_LIBRARY_PATH=/system/lib64:/system/lib64/platformsdk:/vendor/lib64";
            ev[2] = (char *)"HOME=/";
            ev[3] = 0;
            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);
            sys1(SYS_exit, 0);
        }
        /* tracer parent: first stop (post-TRACEME SIGSTOP) */
        {
            int st = 0;
            sys4(260 /*wait4*/, rpid, (i64)&st, 0, 0);
            ptlog("TRACE-START", rpid, 0, 0, 0, 0, 0);
            struct pt_regs64 rg;
            int first = 1;
            for (;;) {
                sys4(117 /*ptrace*/, 24 /*PTRACE_SYSCALL*/, rpid, 0, 0);
                int status = 0;
                i64 w = sys4(260, rpid, (i64)&status, 0, 0);
                if (w <= 0) { ptlog("TRACE-WAITFAIL", w, 0, 0, 0, 0, 0); break; }
                int stopped = ((status & 0xff) == 0x7f);
                int sig = (status >> 8) & 0xff;
                if (!stopped) {
                    ptlog("TRACE-EXIT", status, 0, 0, 0, 0, 0);
                    break;
                }
                if (sig != 0 && sig != 5 /*SIGTRAP*/) {
                    ptlog("TRACE-SIGNAL", sig, 0, 0, 0, 0, 0);
                    continue;
                }
                for (int k = 0; k < (int)sizeof(rg); k++) ((char *)&rg)[k] = 0;
                if (first) { first = 0; continue; }
                sys4(117, 12 /*PTRACE_GETREGS*/, rpid, (i64)&rg, 0);
                ptlog("SYS", rg.r[8], rg.r[0], rg.r[1], rg.r[2], rg.r[3], rg.r[4]);
            }
        }
        sys1(SYS_exit, 0);
    }
    mlog("ptrace tracer pid", tpid);
}
