#!/bin/bash
# v97 = v92 + set panic_on_oops=0 (and printk=8): if the reset is panic-on-oops,
# this prevents the reboot and lets the kmsg logger capture the oops text.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v92.c" "$H/h7_preinit_v97.c"
python3 - "$H/h7_preinit_v97.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old = '''    mlog("printk 8", fw_put("/proc/sys/kernel/printk", "8"));'''
assert old in s
s = s.replace(old, old + '''
    mlog("panic_on_oops 0", fw_put("/proc/sys/kernel/panic_on_oops", "0"));
    mlog("panic_on_oops now", 0);''', 1)
p.write_text(s)
print("v97 written")
PY
grep -n 'panic_on_oops' "$H/h7_preinit_v97.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds109 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v97.c 2>&1 | tail -4
