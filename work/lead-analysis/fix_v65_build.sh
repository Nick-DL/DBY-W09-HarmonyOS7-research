#!/bin/bash
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v65.c
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = 'sys1(SYS_unlink, (i64)"/dev/kmsg");   /* let H7 init create its own kmsg node (restore logging) */'
new = 'sys3(SYS_unlinkat, AT_FDCWD, (i64)"/dev/kmsg", 0);   /* let H7 init create its own kmsg node (restore logging) */'
assert old in s
s = s.replace(old, new, 1)
p.write_text(s)
print("patched unlink")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds73 --plan work/lead-analysis/plans/ds73.txt --deadman 150 --base work/boot-image/h7/h7_preinit_v65.c 2>&1 | tail -10
