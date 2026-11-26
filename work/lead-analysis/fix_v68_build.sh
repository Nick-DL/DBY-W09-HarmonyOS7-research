#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/h7_preinit_v68.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = 'sys1(SYS_wait4, gp, 0, 0, 0);'
assert old in s
s = s.replace(old, 'sys4(260 /*SYS_wait4*/, gp, 0, 0, 0);', 1)
p.write_text(s)
print("patched wait4")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds76 --plan work/lead-analysis/plans/ds75.txt --deadman 150 --base work/boot-image/h7/h7_preinit_v68.c 2>&1 | tail -5
