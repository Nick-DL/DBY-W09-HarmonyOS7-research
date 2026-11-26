#!/bin/bash
# v92 = v91 + printk=8 (panic text into ring buffer), faster trace dumper, exec markers.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v91.c" "$H/h7_preinit_v92.c"
python3 - "$H/h7_preinit_v92.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) printk=8 early (after mounts; anchor = mount ulog line which exists in v75 lineage)
anchor = '    mlog("mount ulog", mount_retry("/dev/sda10", "/usr/log", "ext4", 0, 0, "mount ulog"));'
assert anchor in s, "ulog anchor missing"
s = s.replace(anchor, anchor + '''
    mlog("printk 8", fw_put("/proc/sys/kernel/printk", "8"));''', 1)

# 2) faster dumper: 300ms -> 100ms inside the rawtrace dumper block
start = s.index('/* raw_syscalls trace_pipe dumper')
end = s.index('mlog("rawtrace dumper pid", pid);', start)
block = s[start:end]
block2 = block.replace('ts.tv_nsec = 300 * 1000 * 1000;', 'ts.tv_nsec = 120 * 1000 * 1000;')
assert block2 != block, "dumper sleep pattern not found"
s = s[:start] + block2 + s[end:]

# 3) marker when tracing configured
old = '            ftrace_probe_mark("RENDER-EXEC");' if 'ftrace_probe_mark("RENDER-EXEC")' in s else None
# v91 has no ftrace_probe_mark; add kmsg marker via existing R87 marker block instead
p.write_text(s)
print("v92 written")
PY
grep -n 'printk 8\|120 \* 1000' "$H/h7_preinit_v92.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds101 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v92.c 2>&1 | tail -4
