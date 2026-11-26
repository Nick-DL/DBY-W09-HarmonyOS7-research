#!/bin/bash
# v107: hold render at syscall #1900 after exec for 20s, then release and keep tracing —
# if the reset trigger is after #1900, the post-release syscalls reveal it directly.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/ptrace_block.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''                if (g_pt_after_exec) {
                    g_pt_count++;
                    if ((g_pt_count % 100) == 0) {
                        ptlog("PHASE", g_pt_count, 0, 0, 0, 0, 0);
                        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                        ts.tv_sec = 0; ts.tv_nsec = 300 * 1000 * 1000;
                        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    }
                }'''
assert old in s, "v105 phase block missing"
new = '''                if (g_pt_after_exec) {
                    g_pt_count++;
                    if (!g_pt_held && g_pt_count == 1900) {
                        g_pt_held = 1;
                        ptlog("HOLD-AT", g_pt_count, 0, 0, 0, 0, 0);
                        for (int i = 0; i < 20; i++) {
                            struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                            ts.tv_sec = 1; ts.tv_nsec = 0;
                            sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                        }
                        ptlog("RELEASE", g_pt_count, 0, 0, 0, 0, 0);
                    }
                }'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v107 hold-at-1900 patched")
PY
grep -n 'HOLD-AT\|RELEASE\|g_pt_held' "$H/ptrace_block.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
cp "$H/h7_preinit_v106.c" "$H/h7_preinit_v107.c"
bash work/harness-v2/tools/build_probe_image.sh --tag ds119 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v107.c 2>&1 | tail -4
