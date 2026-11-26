#!/bin/bash
# v115 = v114 with O_DIRECTORY removed from the platformsdk dir open (EINVAL workaround).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v114.c" "$H/h7_preinit_v115.c"
python3 - "$H/h7_preinit_v115.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''    int df = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/usr/system/lib64/platformsdk",
                       O_RDONLY | 0200000 /*O_DIRECTORY*/, 0);'''
assert old in s, "dir open block not found"
new = '''    int df = (int)sys4(SYS_openat, AT_FDCWD, (i64)"/usr/system/lib64/platformsdk",
                       O_RDONLY, 0);'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v115 written")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds127 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v115.c 2>&1 | tail -4
