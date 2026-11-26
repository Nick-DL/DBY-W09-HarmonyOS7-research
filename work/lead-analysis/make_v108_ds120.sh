#!/bin/bash
# v108: ladder-hold at syscall counts 1900,1906,1912,...,1972 (6s each), skip disabled.
# The last HOLD/RELEASE marker before reset pinpoints a 6-syscall window.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/ptrace_block.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) disable libhdi skip (match plain behaviour)
old = '''                    if (nr == 56 && pt_has(g_pt_lastpath, "libhdi")) {'''
assert old in s
s = s.replace(old, '''                    if (0 && nr == 56 && pt_has(g_pt_lastpath, "libhdi")) {''', 1)

# 2) replace single hold at 1900 with ladder holds
old2 = '''                    if (!g_pt_held && g_pt_count == 1900) {
                        g_pt_held = 1;
                        ptlog("HOLD-AT", g_pt_count, 0, 0, 0, 0, 0);
                        for (int i = 0; i < 20; i++) {
                            struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                            ts.tv_sec = 1; ts.tv_nsec = 0;
                            sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                        }
                        ptlog("RELEASE", g_pt_count, 0, 0, 0, 0, 0);
                    }'''
assert old2 in s
new2 = '''                    if (g_pt_count >= 1900 && g_pt_count <= 1972 &&
                        ((g_pt_count - 1900) % 6) == 0) {
                        ptlog("HOLD-AT", g_pt_count, 0, 0, 0, 0, 0);
                        for (int i = 0; i < 6; i++) {
                            struct timespec { i64 tv_sec; i64 tv_nsec; } ts;
                            ts.tv_sec = 1; ts.tv_nsec = 0;
                            sys3(SYS_nanosleep, (i64)&ts, 0, 0);
                        }
                        ptlog("RELEASE", g_pt_count, 0, 0, 0, 0, 0);
                    }'''
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v108 ladder patched")
PY
grep -n 'HOLD-AT\|RLADDER\|g_pt_count >= 1900' "$H/ptrace_block.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
cp "$H/h7_preinit_v107.c" "$H/h7_preinit_v108.c"
bash work/harness-v2/tools/build_probe_image.sh --tag ds120 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v108.c 2>&1 | tail -4
