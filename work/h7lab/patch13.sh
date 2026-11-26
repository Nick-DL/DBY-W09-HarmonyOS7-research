#!/bin/bash
# Patch h7lab: FIFO reader child must not inherit the adb shell stdio (otherwise the shell hangs).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
old = '''    i64 rd = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (rd == 0) {
        int rf = (int)SY4(SYS_openat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), O_RDONLY, 0);'''
new = '''    i64 rd = SY6(SYS_clone, 17, 0, 0, 0, 0, 0);
    if (rd == 0) {
        int dn = open_rd("/dev/null");
        if (dn >= 0) { SY3(24, dn, 0, 0); SY3(24, dn, 1, 0); SY3(24, dn, 2, 0); if (dn > 2) SY1(SYS_close, dn); }
        int rf = (int)SY4(SYS_openat, AT_FDCWD, (i64)(LAB_USR "/dev/kmsg"), O_RDONLY, 0);'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print('patched13')
PY
bash build.sh 2>&1 | tail -4
