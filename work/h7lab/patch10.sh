#!/bin/bash
# Patch h7lab: add 'h7lab init' (boot H7 init as PID1 in a new pid namespace, kmsg -> FIFO log)
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
if 'cmd_init' in s:
    print('already'); raise SystemExit

code = r'''
/* ---------- boot H7 init as PID1 in a fresh pid namespace ---------- */
static int cmd_init(void)
{
    if (!sup_alive()) { print2("lab is down (run: h7lab up)", 0); return 1; }
    i64 sup = read_sup_pid();
    (void)sup;
    if (enter_lab() < 0) return 1;

    /* /dev/kmsg -> FIFO so init's logs can be captured */
    SY3(SYS_unlinkat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), 0);
    SY4(SYS_mknodat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), 0010000 /*S_IFIFO*/ | 0600, 0);

    /* FIFO reader: drain to /data/h7-lab/logs/h7-kmsg.log */
    i64 rd = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (rd == 0) {
        int rf = (int)SY4(SYS_openat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), O_RDONLY, 0);
        int lf = open_wr("/data/h7-lab/logs/h7-kmsg.log");
        if (rf >= 0) {
            static char b[8192];
            for (;;) {
                i64 n = SY3(SYS_read, rf, (i64)b, sizeof(b));
                if (n > 0) { if (lf >= 0) { SY3(SYS_write, lf, (i64)b, n); SY1(SYS_fsync, lf); } }
                else if (n == 0) {
                    /* no writer: wait a moment; new writers may appear later */
                    struct { i64 s, ns; } ts; ts.s = 0; ts.ns = 200 * 1000 * 1000;
                    SY3(SYS_nanosleep, (i64)&ts, 0, 0);
                } else {
                    struct { i64 s, ns; } ts; ts.s = 0; ts.ns = 100 * 1000 * 1000;
                    SY3(SYS_nanosleep, (i64)&ts, 0, 0);
                }
            }
        }
        SY1(SYS_exit_group, 0);
    }

    /* init child: create new pid namespace, then PID1 execs the H7 init */
    i64 g = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (g == 0) {
        SY1(SYS_unshare, CLONE_NEWPID);
        i64 gg = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
        if (gg > 0) SY1(SYS_exit_group, 0);
        /* PID 1 in the new namespace */
        SY2(SYS_umount2, (i64)(LAB_USR "/proc"), 2 /*MNT_DETACH*/);
        SY6(SYS_mount, (i64)"proc", (i64)(LAB_USR "/proc"), (i64)"proc", 0, 0, 0);
        SY6(SYS_mount, (i64)"sysfs", (i64)(LAB_USR "/sys"), (i64)"sysfs", 0, 0, 0);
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
        if (fd >= 0) { char b[24]; u2s(b, (u64)g); writes(fd, b); writes(fd, NL); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
        char b[64]; scopy(b, "h7 init started pid "); { char nb[24]; u2s(nb, (u64)g); scat(b, nb); }
        print2(b, 0);
    }
    return 0;
}

'''
anchor = '/* ---------- entry ---------- */'
s = s.replace(anchor, code + anchor, 1)

old = '    else if (scmp(cmd, "trace") == 0) rc = cmd_trace(&g_argv[2]);'
new = '    else if (scmp(cmd, "trace") == 0) rc = cmd_trace(&g_argv[2]);\n    else if (scmp(cmd, "init") == 0) rc = cmd_init();'
assert old in s
s = s.replace(old, new, 1)
s = s.replace('commands: up down status ps exec spawn stop tail svc killall sh mounts shadow trace\\n',
              'commands: up down status ps exec spawn stop tail svc killall sh mounts shadow trace init\\n')
p.write_text(s)
print('patched10')
PY
bash build.sh 2>&1 | tail -4
