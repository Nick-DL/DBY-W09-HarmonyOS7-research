#!/bin/bash
# v104: freeze render child right after execve (hold it ptrace-stopped after set_tid_address)
# to test whether the reset is caused by ongoing syscalls or by the exec itself.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/ptrace_block.h" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''                } else if (nr == 221) {
                    ptlog_path(rg.r[0]);
                    if (pt_memfd >= 0) sys1(SYS_close, pt_memfd);
                    pt_open_mem(g_pt_pid);
                }'''
assert old in s, "exec branch missing"
new = old + '''
                if (nr == 96 && !g_pt_held) {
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
s = s.replace(old, new, 1)

# declare g_pt_held near g_pt_pid
old2 = 'static i64 g_pt_pid = -1;'
assert old2 in s
s = s.replace(old2, old2 + '\nstatic int g_pt_held = 0;', 1)
p.write_text(s)
print("v104 hold-after-exec patched")
PY
grep -n 'HOLD-AFTER-EXEC\|g_pt_held' "$H/ptrace_block.h" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
cp "$H/h7_preinit_v103.c" "$H/h7_preinit_v104.c"
bash work/harness-v2/tools/build_probe_image.sh --tag ds116 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v104.c 2>&1 | tail -4
