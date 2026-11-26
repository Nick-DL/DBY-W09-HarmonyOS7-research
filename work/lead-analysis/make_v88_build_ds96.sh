#!/bin/bash
# v88 = v87 but the auditor probe is installed into the overlay /system/lib64 path
# (known-good injection path from ds87 where samgr tracing worked) and loaded from there.
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
cp "$H/h7_preinit_v87.c" "$H/h7_preinit_v88.c"
python3 - "$H/h7_preinit_v88.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

old_copy = '    mlog("rdtrace bytes", copy_file("/rdtrace.so", "/usr/rdtrace.so"));'
assert old_copy in s
new_copy = '''    {
        i64 rb = copy_file("/rdtrace.so", "/mnt/ovl/upper/system/lib64/librtrace.so");
        mlog("rdtrace bytes", rb);
        status_log("rdtrace_bytes", rb);
    }'''
s = s.replace(old_copy, new_copy, 1)

old_env = '            ev[3] = (char *)"LD_PRELOAD=/rdtrace.so";'
assert old_env in s
s = s.replace(old_env, '            ev[3] = (char *)"LD_PRELOAD=/system/lib64/librtrace.so";', 1)
p.write_text(s)
print("v88 written")
PY
grep -n 'librtrace.so\|rdtrace_bytes' "$H/h7_preinit_v88.c" | head

cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds96 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v88.c \
  --extra-file "work/graphics-line/syscall-probe/librtrace.so:/rdtrace.so" 2>&1 | tail -4
