#!/bin/bash
# Patch h7lab: replace cmd_init with a traced version:
#  - PID1 H7 init runs in a fresh pid namespace
#  - a tracer outside the namespace logs every syscall to /data/h7-lab/logs/init-syscalls.log
#    (fsync per line, so a kernel panic still leaves the last syscall on disk)
#  - dangerous syscalls (reboot / kexec / init_module) are skipped (x8 = -1)
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

start = s.index('static int cmd_init(void)')
end = s.index('/* ---------- entry ---------- */')
new = r'''/* ---------- traced H7 init boot ---------- */
static i64 g_init_log = -2;

static void initlog(const char *tag, i64 n, i64 a, i64 b, i64 c, i64 d, i64 e)
{
    if (g_init_log == -2) g_init_log = open_wr("/data/h7-lab/logs/init-syscalls.log");
    if (g_init_log < 0) return;
    char buf[200]; int k = 0;
    for (const char *q = tag; *q; q++) buf[k++] = *q;
    i64 vals[6]; vals[0] = n; vals[1] = a; vals[2] = b; vals[3] = c; vals[4] = d; vals[5] = e;
    for (int i = 0; i < 6; i++) { buf[k++] = ' '; k += i2s(buf + k, vals[i]); }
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
        SY2(SYS_kill, SY1(SYS_getpid, 0), 19 /*SIGSTOP*/);
        SY2(SYS_umount2, (i64)(LAB_USR "/proc"), 2);
        SY6(SYS_mount, (i64)"proc", (i64)(LAB_USR "/proc"), (i64)"proc", 0, 0, 0);
        int lf = open_wr("/data/h7-lab/logs/h7-init.out");
        if (lf >= 0) { SY3(24, lf, 1, 0); SY3(24, lf, 2, 0); if (lf > 2) SY1(SYS_close, lf); }
        SY1(SYS_chroot, (i64)LAB_USR);
        SY1(SYS_chdir, (i64)"/");
        char *av[4]; av[0] = (char *)"/bin/init"; av[1] = (char *)"--second-stage"; av[2] = (char *)"20000000"; av[3] = 0;
        SY3(SYS_execve, (i64)av[0], (i64)av, (i64)envp_fixed);
        initlog("G exec failed", 0, 0, 0, 0, 0, 0);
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

    /* tracer daemon */
    i64 t = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (t == 0) { traced_init_daemon(); SY1(SYS_exit_group, 0); }
    {
        int fd = open_wr("/data/h7-lab/run/init.pid");
        if (fd >= 0) { char b[24]; u2s(b, (u64)t); writes(fd, b); writes(fd, NL); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
        char b[64]; scopy(b, "traced h7 init daemon pid "); { char nb[24]; u2s(nb, (u64)t); scat(b, nb); }
        print2(b, 0);
    }
    return 0;
}

'''
s = s[:start] + new + s[end:]
p.write_text(s)
print('patched17')
PY
bash build.sh 2>&1 | tail -6
