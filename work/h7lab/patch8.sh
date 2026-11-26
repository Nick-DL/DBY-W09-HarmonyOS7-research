#!/bin/bash
# Patch h7lab: proper H7 param workspace layout:
#   /dev/__parameters__/<name>            (flat files, mmap'd; need real size)
#   /dev/__parameters__/<selinux-label>/  (workspace dirs, e.g. u:object_r:default_param:s0)
# Files are sparse via ftruncate (mmap reads zeros), sized 3 MiB (> samgr's 2 MiB mmap).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

start = s.index('    /* H7 init exposes parameter-permission files under /dev/__parameters__.')
end = s.index('    /* private binderfs + symlinks (never Android\'s /dev/binder) */')
new = '''    /* H7 init exposes parameter workspaces under /dev/__parameters__:
     *   <workspace>/<name> where workspace derives from the SELinux label.
     * samgr mmaps these files (sizes up to 2 MiB), so they must be sparse-sized
     * rather than empty, and the workspace dir must exist. */
    {
        const char *pnames[8] = {
            "param_selinux", "param_sec_dac", "param_dac", "param_log",
            "param_sandbox", "param_sched", "param_control", "param_default"
        };
        const char *labels[3] = {
            "u:object_r:default_param:s0",
            "u:object_r:system_param:s0",
            "u:object_r:param_service:s0"
        };
        mkdir_p(LAB_USR "/dev/__parameters__");
        i64 pcnt = 0;
        for (int w = -1; w < 3; w++) {
            char base[256];
            if (w < 0) scopy(base, LAB_USR "/dev/__parameters__");
            else {
                path_join(base, LAB_USR "/dev/__parameters__/", labels[w]);
                mkdir_p(base);
            }
            for (int i = 0; i < 8; i++) {
                char path[384];
                path_join(path, base, "/"); scat(path, pnames[i]);
                int fd = open_wr(path);
                if (fd >= 0) {
                    SY3(77 /*ftruncate*/, fd, (i64)3 * 1024 * 1024, 0);
                    SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                    pcnt++;
                }
            }
        }
        char lb[80]; char nb[16]; u2s(nb, (u64)pcnt);
        scopy(lb, "param files="); scat(lb, nb); bootlog(lb);
    }

'''
s = s[:start] + new + s[end:]
p.write_text(s)
print('patched8')
PY
bash build.sh 2>&1 | tail -4
