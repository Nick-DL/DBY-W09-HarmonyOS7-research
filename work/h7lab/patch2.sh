#!/bin/bash
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
if '#define SYS_setsid' not in s:
    s = s.replace('#define SYS_exit_group 94', '#define SYS_exit_group 94\n#define SYS_setsid 157')
# sysfs fallback
old_sysfs = '    mnt("sysfs", LAB_USR "/sys", "sysfs", MS_RDONLY, 0, "mount sysfs(ro)");'
new_sysfs = ('    if (mnt("sysfs", LAB_USR "/sys", "sysfs", MS_RDONLY, 0, "mount sysfs(ro)") != 0)\n'
             '        mnt("sysfs", LAB_USR "/sys", "sysfs", 0, 0, "mount sysfs(rw fallback)");')
if old_sysfs in s:
    s = s.replace(old_sysfs, new_sysfs, 1)
# setsid + stdio redirect in supervisor child
old = '    SY3(SYS_prctl, PR_SET_CHILD_SUBREAPER, 1, 0);\n'
new = ('    SY3(SYS_prctl, PR_SET_CHILD_SUBREAPER, 1, 0);\n'
       '    SY1(SYS_setsid, 0);\n'
       '    {\n'
       '        int dn = open_rd("/dev/null");\n'
       '        if (dn >= 0) { SY3(24, dn, 0, 0); SY3(24, dn, 1, 0); SY3(24, dn, 2, 0); if (dn > 2) SY1(SYS_close, dn); }\n'
       '    }\n')
if 'SY1(SYS_setsid, 0);' not in s:
    s = s.replace(old, new, 1)
p.write_text(s)
print('patched-ds')
PY
bash build.sh 2>&1 | tail -8
