#!/bin/bash
# Patch h7lab init: give H7 init a fake /proc/cmdline with androidboot.selinux=permissive
# (lab Android boot is enforcing; recovery was permissive, which is why init got further there).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
anchor = '''    /* init child: create new pid namespace, then PID1 execs the H7 init */'''
new = '''    /* fake /proc/cmdline: lab Android boots with selinux=enforcing, while H7 init
     * (in recovery) saw a permissive cmdline and loaded its policy successfully. */
    {
        static char cl[2048];
        i64 n = read_file("/proc/cmdline", cl, sizeof(cl) - 1);
        if (n > 0) {
            /* rewrite androidboot.selinux=enforcing -> permissive */
            static char out[2200];
            i64 k = 0;
            for (i64 i = 0; i < n; i++) {
                if (cl[i] == 's' && i + 28 <= n &&
                    sncmp(cl + i, "selinux=enforcing", 17) == 0) {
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
            bootlog("fake cmdline mounted (selinux=permissive)");
        }
    }

''' + anchor
assert anchor in s
s = s.replace(anchor, new, 1)
p.write_text(s)
print('patched15')
PY
bash build.sh 2>&1 | tail -4
