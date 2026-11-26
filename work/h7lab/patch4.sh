#!/bin/bash
# Patch h7lab: safe/real DRM devmode (default safe => /dev/dri/card0 -> /dev/null),
# plus 'devmode' command.
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()

# card0 node: choose real (226,0) only when /data/h7-lab/devmode says "real"
old = '            { LAB_USR "/dev/dri/card0", 226, 0, 0666 },'
new = '            { LAB_USR "/dev/dri/card0", 1, 3, 0666 }, /* default safe: hidden from Android DRM */'
assert old in s
s = s.replace(old, new, 1)
old2 = '        int ok = 0;\n        for (int i = 0; i < 10; i++) if (mknod_chr(rn[i].p, rn[i].maj, rn[i].min, rn[i].mode) == 0) ok++;'
new2 = '''        int ok = 0;
        for (int i = 0; i < 10; i++) if (mknod_chr(rn[i].p, rn[i].maj, rn[i].min, rn[i].mode) == 0) ok++;
        /* real DRM node only when explicitly requested (devmode=real) */
        {
            char dm[16];
            i64 dn = read_file(LAB "/devmode", dm, sizeof(dm));
            int real = 0;
            if (dn >= 4 && sncmp(dm, "real", 4) == 0) real = 1;
            mknod_chr(LAB_USR "/dev/dri/card0", real ? 226 : 1, real ? 0 : 3, 0666);
            bootlog(real ? "drm node: REAL (226,0)" : "drm node: safe stub (1,3)");
        }'''
assert old2 in s
s = s.replace(old2, new2, 1)

# devmode command in dispatcher
old3 = '    else if (scmp(cmd, "shadow") == 0) {'
new3 = '''    else if (scmp(cmd, "devmode") == 0) {
        const char *v = g_argv[2] ? g_argv[2] : "safe";
        int fd = open_wr(LAB "/devmode");
        if (fd >= 0) { writes(fd, v); writes(fd, "\\n"); SY1(SYS_fsync, fd); SY1(SYS_close, fd); }
        writes(1, "devmode="); writes(1, v); writes(1, " (restart lab: down; up)" NL);
    }
    else if (scmp(cmd, "shadow") == 0) {'''
assert old3 in s
s = s.replace(old3, new3, 1)

# restart helper: down then up is easy on PC side, no code needed
p.write_text(s)
print('patched4')
PY
bash build.sh 2>&1 | tail -5
