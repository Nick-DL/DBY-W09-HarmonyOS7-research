#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/h7_preinit_v89.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''                int out = (int)sys6(SYS_openat, AT_FDCWD,
                                    (i64)"/mnt/cache/h7-bringup/ftrace-last.txt",
                                    0x241 /*O_WRONLY|O_CREAT|O_TRUNC*/,
                                    0644, 0, 0, 0);'''
new = '''                int out = (int)sys4(SYS_openat, AT_FDCWD,
                                    (i64)"/mnt/cache/h7-bringup/ftrace-last.txt",
                                    0x241 /*O_WRONLY|O_CREAT|O_TRUNC*/, 0644);'''
assert old in s, "dumper open pattern not found"
s = s.replace(old, new, 1)
p.write_text(s)
print("fixed dumper openat")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds97 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v89.c 2>&1 | tail -4
