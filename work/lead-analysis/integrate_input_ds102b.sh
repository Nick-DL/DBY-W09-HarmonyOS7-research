#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v93.c"
python3 - "$H/h7_preinit_v93.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
s = s[:j] + '\n/* task-26: create /dev/input/eventN nodes from sysfs (no devtmpfs in recovery) */\n#include "input_bringup_section.h"\n' + s[j:]

marker = '    /* DRM/framebuffer live-log child'
k = s.index(marker)
s = s[:k] + '    /* task-26: input bring-up for OOBE touch (eventN nodes) */\n    input_bringup_init();\n\n' + s[k:]
p.write_text(s)
print("v93 written ok")
PY
grep -n 'input_bringup_section\|input_bringup_init' "$H/h7_preinit_v93.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds102 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v93.c 2>&1 | tail -4
