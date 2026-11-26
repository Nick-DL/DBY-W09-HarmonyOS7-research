#!/bin/bash
# Patch h7lab: fill /dev/__parameters__/* with zeros (samgr mmaps them; empty file => SIGBUS).
set -eu
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/h7lab
python3 - <<'PY'
import pathlib
p = pathlib.Path('h7lab.c')
s = p.read_text()
old = '''            int fd = open_wr(path);
            if (fd >= 0) {
                writes(fd, "");
                SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                pcnt++;
            }'''
new = '''            int fd = open_wr(path);
            if (fd >= 0) {
                /* samgr mmaps these; a short/empty file gives SIGBUS. 256 KiB of
                 * zeros parses as "no label rules", i.e. permissive. */
                static const char zeros[8192];
                for (int z = 0; z < 32; z++) SY3(SYS_write, fd, (i64)zeros, sizeof(zeros));
                SY1(SYS_fsync, fd); SY1(SYS_close, fd);
                pcnt++;
            }'''
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print('patched7b')
PY
bash build.sh 2>&1 | tail -4
