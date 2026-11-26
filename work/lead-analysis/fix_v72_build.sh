#!/bin/bash
set -eu
F=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7/h7_preinit_v72.c
python3 - "$F" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = 'sys6(SYS_openat, AT_FDCWD, (i64)"/dev/dri/card0", 2 /*O_RDWR*/, 0, 0, 0, 0)'
new = 'sys6(SYS_openat, AT_FDCWD, (i64)"/dev/dri/card0", 2 /*O_RDWR*/, 0, 0, 0)'
assert old in s, "pattern not found"
p.write_text(s.replace(old, new, 1))
print("patched sys6 openat")
PY
bash /mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/lead-analysis/build_ds80.sh
