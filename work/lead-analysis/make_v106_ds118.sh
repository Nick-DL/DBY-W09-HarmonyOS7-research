#!/bin/bash
# v106 = v105 minus the real /dev/hw_shutdown_watchdog + /dev/power_watchdog nodes
# (candidate reset source: Kickdog's ENABLE ioctl stops MSM watchdog petting).
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v105.c" "$H/h7_preinit_v106.c"
python3 - "$H/h7_preinit_v106.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
old = '''    mknod_hardcoded("/dev/power_watchdog", 10, 14, S_IFCHR | 0600);
    mknod_hardcoded("/dev/hw_shutdown_watchdog", 10, 45, S_IFCHR | 0600);'''
assert old in s, "watchdog mknod lines not found"
new = '''    /* v106: do NOT expose the real shutdown/power watchdog drivers to H7 userspace:
     * Kickdog's ENABLE ioctl stops MSM watchdog petting and resets the device. */
    mlog("skip watchdog nodes", 1);
    status_log("skip_watchdog_nodes", 1);'''
s = s.replace(old, new, 1)
p.write_text(s)
print("v106 written (watchdog nodes removed)")
PY
grep -n 'skip watchdog nodes' "$H/h7_preinit_v106.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds118 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v106.c 2>&1 | tail -4
