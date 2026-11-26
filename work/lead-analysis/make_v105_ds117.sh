#!/bin/bash
# v105: ptrace tracer logs a PHASE marker every 100 syscalls; if the device resets, the
# last PHASE marker tells how many loader syscalls had executed before the trigger.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/ptrace_block.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# remove the v104 hold logic (replace with phase counting)
old = '''                if (nr == 96 && !g_pt_held) {
                    /* first syscall after execve: freeze the child and hold it */
                    g_pt_held = 1;
                    ptlog("HOLD-AFTER-EXEC", 96, rg.r[0], 0, 0, 0, 0);
                    for (int i = 0; i < 60; i++) {
                        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                        ts.tv_sec = 1; ts.tv_nsec = 0;
                        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    }
                    ptlog("HOLD-END", 0, 0, 0, 0, 0, 0);
                    sys1(SYS_exit, 0);
                }'''
assert old in s, "v104 hold block missing"
new = '''                if (nr == 96) g_pt_after_exec = 1;
                if (g_pt_after_exec) {
                    g_pt_count++;
                    if ((g_pt_count % 100) == 0) {
                        ptlog("PHASE", g_pt_count, 0, 0, 0, 0, 0);
                        struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                        ts.tv_sec = 0; ts.tv_nsec = 300 * 1000 * 1000;
                        sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                    }
                }'''
s = s.replace(old, new, 1)

# declare counters
s = s.replace('static int g_pt_held = 0;', 'static int g_pt_after_exec = 0;\nstatic i64 g_pt_count = 0;', 1)
p.write_text(s)
print("v105 phase-counting patched")
PY
grep -n 'PHASE\|g_pt_count\|g_pt_after_exec' "$H/ptrace_block.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
cp "$H/h7_preinit_v104.c" "$H/h7_preinit_v105.c"
bash work/harness-v2/tools/build_probe_image.sh --tag ds117 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v105.c 2>&1 | tail -4
