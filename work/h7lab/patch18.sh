#!/bin/bash
# Patch h7lab: add step logging in the traced-init PID1 process to find why exec fails.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
old = '''        SY4(117, 0, 0, 0, 0); /* PTRACE_TRACEME */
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
        SY1(SYS_exit_group, 127);'''
new = '''        SY4(117, 0, 0, 0, 0); /* PTRACE_TRACEME */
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
        SY1(SYS_exit_group, 127);'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print('patched18')
PY
bash build.sh 2>&1 | tail -4
