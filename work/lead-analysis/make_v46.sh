#!/bin/bash
# v46: preload kick_pid1.so (PID1 main-thread hungtask userlist kicker)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v45.c" "$H/h7_preinit_v46.c"
python3 - "$H/h7_preinit_v46.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''        mlog("trap bytes", copy_file("/reboot_trap.so",
              "/mnt/ovl/upper/system/lib64/reboot_trap.so"));'''
assert old in s
new = old + '''
        mlog("kick bytes", copy_file("/kick_pid1.so",
              "/mnt/ovl/upper/system/lib64/kick_pid1.so"));'''
s = s.replace(old, new, 1)

old2 = 'envp[2] = (char *)"LD_PRELOAD=/system/lib64/trace_lite.so:/system/lib64/reboot_trap.so";'
assert old2 in s
s = s.replace(old2, 'envp[2] = (char *)"LD_PRELOAD=/system/lib64/trace_lite.so:/system/lib64/reboot_trap.so:/system/lib64/kick_pid1.so";')
p.write_text(s)
print("v46 written")
PY
grep -n 'kick_pid1' "$H/h7_preinit_v46.c" | head
