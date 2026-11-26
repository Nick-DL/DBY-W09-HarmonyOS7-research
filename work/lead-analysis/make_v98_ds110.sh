#!/bin/bash
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$P/work/lead-analysis/ptrace_block.h" "$H/ptrace_block.h"
cp "$H/h7_preinit_v75.c" "$H/h7_preinit_v98.c"
python3 - "$H/h7_preinit_v98.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
s = s[:j] + '\nstatic int g_oobe_preopened_fd = -1;\n#include "ptrace_block.h"\n' + s[j:]
marker = '    /* DRM/framebuffer live-log child'
k = s.index(marker)
s = s[:k] + '    /* v98: ptrace-based render_service syscall tracer */\n    ptrace_render_launch();\n\n' + s[k:]
p.write_text(s)
print("v98 written")
PY
grep -n 'ptrace_block.h\|ptrace_render_launch' "$H/h7_preinit_v98.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds110 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v98.c 2>&1 | tail -4
