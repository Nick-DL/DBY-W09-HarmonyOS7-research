#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/h7_preinit_v97.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
# remove any previous attempts
s = s.replace('static int g_oobe_preopened_fd = -1;\n', '', 1) if 'static int g_oobe_preopened_fd = -1;\n' in s else s
# insert right after mlog() definition end (top-level)
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
s = s[:j] + '\nstatic int g_oobe_preopened_fd = -1;\n' + s[j:]
p.write_text(s)
print("inserted at top-level after mlog")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds109 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v97.c 2>&1 | tail -4
