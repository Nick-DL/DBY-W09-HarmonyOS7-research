#!/bin/bash
# v83 = v82 + (a) both services run as root (no setuid for render this test),
# (b) LD_PRELOAD trace applied to BOTH services -> verify preload mechanism works
# and capture render syscalls.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v82.c" "$H/h7_preinit_v83.c"
python3 - "$H/h7_preinit_v83.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# a) drop the setuid/setgid block for render
old = '''                if (si == 1) {
                    /* render_service: uid graphics(1003), gids from donor cfg */
                    i64 gids[5];
                    gids[0] = 1000; gids[1] = 5000; gids[2] = 1065; gids[3] = 3070; gids[4] = 3036;
                    sys3(159 /*setgroups*/, 5, (i64)gids, 0);
                    sys1(144 /*setgid*/, 1000);
                    sys1(146 /*setuid*/, 1003);
                }
'''
assert old in s
s = s.replace(old, '', 1)

# b) LD_PRELOAD trace for both services
old2 = '''                if (si == 1) {
                    ev[3] = (char *)"LD_PRELOAD=/system/lib64/librender_trace.so";
                } else {
                    ev[3] = (char *)"LD_PRELOAD=";
                }'''
assert old2 in s
new2 = '''                ev[3] = (char *)"LD_PRELOAD=/system/lib64/librender_trace.so";'''
s = s.replace(old2, new2, 1)
p.write_text(s)
print("v83 written")
PY
grep -n 'LD_PRELOAD=/system/lib64/librender_trace' "$H/h7_preinit_v83.c" | head
