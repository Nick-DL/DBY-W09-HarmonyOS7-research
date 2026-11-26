#!/bin/bash
set -eu
BI=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image
cp "$BI/h7/h7_preinit_v22.c" "$BI/h7/h7_preinit_v23.c"
python3 - "$BI/h7/h7_preinit_v23.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) logger: no self-reboot, capture 240 s
s = s.replace('while (elapsed_ms < 180000) {', 'while (elapsed_ms < 240000) {')
s = s.replace('''    sys1(SYS_sync, 0);
    sys4(SYS_reboot, LINUX_REBOOT_MAGIC1, LINUX_REBOOT_MAGIC2, LINUX_REBOOT_CMD_RESTART, 0);
    sys1(SYS_exit, 0);''', '''    sys1(SYS_sync, 0);
    sys1(SYS_exit, 0);  /* v23: do NOT reboot here (deadman covers us) */''')

# 2) snapshot items: add wchan + stack, drop cmdline
s = s.replace('''            const char *items[4] = {"mounts", "1/comm", "1/cmdline", "1/status"};
            const char *tags[4] = {"=== MOUNTS ===", "=== PID1 COMM ===", "=== PID1 CMDLINE ===", "=== PID1 STATUS ==="};
            for (int it = 0; it < 4; it++) {''',
'''            const char *items[5] = {"mounts", "1/comm", "1/wchan", "1/stack", "1/status"};
            const char *tags[5] = {"=== MOUNTS ===", "=== PID1 COMM ===", "=== PID1 WCHAN ===", "=== PID1 KSTACK ===", "=== PID1 STATUS ==="};
            for (int it = 0; it < 5; it++) {''')
p.write_text(s)
print("v23 written")
PY
grep -n 'elapsed_ms <\|PID1 WCHAN\|do NOT reboot' "$BI/h7/h7_preinit_v23.c" | head
