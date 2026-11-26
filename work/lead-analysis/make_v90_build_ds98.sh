#!/bin/bash
# v90 = v88 + task-24 ftrace/uprobe forensic tracer (kernel-side, bypasses AT_SECURE).
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
FP=$P/work/graphics-line/ftrace-probe

cp "$FP/patch/ftrace_probe_section.h" "$H/ftrace_probe_section.h"
cp "$H/h7_preinit_v88.c" "$H/h7_preinit_v90.c"

python3 - "$H/h7_preinit_v90.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) include after mlog() definition
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
# find end of mlog function: next "\n}\n" after i
j = s.index('\n}\n', i) + 3
inc = '\n/* task-24: kernel-side ftrace/uprobe forensic tracer */\n#include "ftrace_probe_section.h"\n'
s = s[:j] + inc + s[j:]

# 2) init before render launcher
anchor2 = '    /* single render_service launcher (auditor syscall probe + kmsg markers) */'
assert anchor2 in s, "render launcher anchor missing"
init = '''    /* task-24: mount tracefs, register libc/EGL uprobes, start fsync dumpers */
    ftrace_probe_init();
    ftrace_probe_mark("PREINIT-FTRACE-READY");
''' + anchor2
s = s.replace(anchor2, init, 1)

# 3) attach after mlog("render probe pid", pid);
anchor3 = '        mlog("render probe pid", pid);'
assert anchor3 in s
s = s.replace(anchor3, anchor3 + '\n        ftrace_probe_attach(pid);', 1)

# 4) mark in child before execve (after R87 kmsg marker block)
anchor4 = '''            sys3(SYS_execve, (i64)av[0], (i64)av, (i64)ev);'''
# first occurrence inside render launcher after R87 marker - find via R87 marker
r87 = s.index('R87-EXEC-RENDER')
ex = s.index(anchor4, r87)
s = s[:ex] + '            ftrace_probe_mark("RENDER-EXEC");\n' + s[ex:]
p.write_text(s)
print("v90 written")
PY
grep -n 'ftrace_probe_section\|ftrace_probe_init\|ftrace_probe_attach\|RENDER-EXEC' "$H/h7_preinit_v90.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds98 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v90.c 2>&1 | tail -4
