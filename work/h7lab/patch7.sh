#!/bin/bash
# Patch h7lab: create /dev/__parameters__ (H7 param-permission files) so services that
# consult init's param server (samgr etc.) don't spin on missing files.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

old = '''    /* private binderfs + symlinks (never Android's /dev/binder) */'''
new = '''    /* H7 init exposes parameter-permission files under /dev/__parameters__.
     * Without them samgr spins on /dev/__parameters__/param_sec_dac and exits. */
    {
        mkdir_p(LAB_USR "/dev/__parameters__");
        const char *pf[] = {
            "param_selinux", "param_sec_dac", "param_dac", "param_log",
            "param_sandbox", "param_sched", "param_control", "param_default"
        };
        int pcnt = 0;
        for (int i = 0; i < 8; i++) {
            char path[128];
            path_join(path, LAB_USR "/dev/__parameters__/", pf[i]);
            int fd = open_wr(path);
            if (fd >= 0) {
                writes(fd, "");
                SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                pcnt++;
            }
        }
        char lb[80]; char nb[16]; u2s(nb, (u64)pcnt);
        scopy(lb, "param files="); scat(lb, nb); bootlog(lb);
    }

    /* private binderfs + symlinks (never Android's /dev/binder) */'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print('patched7')
PY
bash build.sh 2>&1 | tail -4
