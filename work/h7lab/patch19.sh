#!/bin/bash
# Patch h7lab: revert cmd_init to the working (untraced) PID1 flow, and additionally
# bind a harmless file over /proc/sysrq-trigger inside the lab, so H7 init's bootfail
# panic handler ("write c to sysrq-trigger") cannot crash the Android kernel.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
start = s.index('    /* tracer daemon */\n    i64 t = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);')
end = s.index('/* ---------- entry ---------- */')
new = r'''    /* create harmless files used as fake proc nodes */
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

'''
s = s[:start] + new + s[end:]
p.write_text(s)
print('patched19')
PY
bash build.sh 2>&1 | tail -5
