/* ptrace-based syscall tracer for render_service — v100
 * Adds PTRACE_PEEKDATA string dumps for path-taking syscalls.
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

static void ptlog_str(i64 pid, const char *tag, i64 addr)
{
    char s[96]; int n = 0;
    i64 a = addr;
    for (int w = 0; w < 12; w++) {
        i64 word = sys4(117 /*ptrace*/, 2 /*PEEKDATA*/, pid, a, 0);
        char *p = (char *)&word;
        for (int k = 0; k < 8; k++) {
            if (p[k] == 0) { s[n] = 0; goto out; }
            if (n < 90) s[n++] = p[k];
        }
        a += 8;
    }
    s[n] = 0;
out:
    if (ptlog_fd == -2) {
        ptlog_fd = (int)sys4(SYS_openat, AT_FDCWD,
                             (i64)"/mnt/cache/h7-bringup/ptrace.log", 0x241, 0644);
    }
    if (ptlog_fd < 0) return;
    char buf[180]; int m = 0; int i = 0;
    for (; tag[i]; i++) buf[m++] = tag[i];
    buf[m++] = ' ';
    for (i = 0; i < n && m < 170; i++) buf[m++] = s[i];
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
    i64 r = sys4(117, 0x4204 /*GETREGSET*/, pid, 1 /*NT_PRSTATUS*/, (i64)&iov);
    return (int)r;
}

static void ptrace_render_launch(void)
{
    i64 tpid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
    if (tpid == 0) {
        i64 rpid = sys6(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0);
        if (rpid == 0) {
            sys4(117, 0, 0, 0, 0);
            i64 self = sys1(172, 0);
            sys3(129, self, 19, 0);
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
                    const char *mk = "R100-PTRACE-EXEC render now\n";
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
        {
            int st = 0;
            sys4(260, rpid, (i64)&st, 0, 0);
            ptlog("TRACE-START", rpid, 0, 0, 0, 0, 0);
            struct pt_regs64 rg;
            int toggle = 0;
            for (;;) {
                sys4(117, 24 /*SYSCALL*/, rpid, 0, 0);
                int status = 0;
                i64 w = sys4(260, rpid, (i64)&status, 0, 0);
                if (w <= 0) { ptlog("TRACE-WAITFAIL", w, 0, 0, 0, 0, 0); break; }
                int stopped = ((status & 0xff) == 0x7f);
                int sig = (status >> 8) & 0xff;
                if (!stopped) { ptlog("TRACE-EXIT", status, 0, 0, 0, 0, 0); break; }
                if (sig != 0 && sig != 5) { ptlog("TRACE-SIGNAL", sig, 0, 0, 0, 0, 0); continue; }
                if (pt_getregs(rpid, &rg) != 0) { continue; }
                toggle ^= 1;
                i64 nr = rg.r[8];
                ptlog(toggle ? "E" : "X", nr, rg.r[0], rg.r[1], rg.r[2], rg.r[3], rg.r[4]);
                if (toggle) {
                    if (nr == 56 || nr == 59 || nr == 322 || nr == 221 || nr == 78 || nr == 80) {
                        i64 p = (nr == 78) ? rg.r[1] : ((nr == 56 || nr == 59 || nr == 322) ? rg.r[1] : rg.r[0]);
                        ptlog_str(rpid, "PATH", p);
                    }
                }
            }
        }
        sys1(SYS_exit, 0);
    }
    mlog("ptrace tracer pid", tpid);
}
