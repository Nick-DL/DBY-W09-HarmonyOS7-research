#!/bin/bash
# v43:
#  - neutralise watchdog.cfg (watchdog_service arms the PMIC charger watchdog;
#    its bark resets the device ~7 s later -> our early reboot)
#  - remove the hilogd/samgr probe children (avoid interfering with H7 services)
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v42.c" "$H/h7_preinit_v43.c"
python3 - "$H/h7_preinit_v43.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) neutralise watchdog.cfg together with boot_detector.cfg
old = '    neutralise_cfg("boot_detector.cfg");'
assert old in s
s = s.replace(old, old + '\n    neutralise_cfg("watchdog.cfg");', 1)

# 2) remove probe children (hilogd + samgr manual exec)
import re
pat = re.compile(r'    \{\n        i64 pid = sys6\(SYS_clone, SIGCHLD, 0, 0, 0, 0, 0\);\n        if \(pid == 0\) \{ run_probe\("/system/bin/(hilogd|samgr)".*?\n    \}\n', re.S)
s2, n = pat.subn('', s)
print("removed probe blocks:", n)
assert n == 2
p.write_text(s2)
print("v43 written")
PY
grep -n 'neutralise_cfg\|run_probe' "$H/h7_preinit_v43.c" | head
