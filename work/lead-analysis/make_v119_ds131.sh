#!/bin/bash
# v119 = v117 (known-good chain) with:
#   - only samgr kept; other chain services delayed to never run
#   - ptrace tracer on hdf_devmgr at 18s (set path/delay globals)
# No blocks deleted, so logger/fb/init paths stay intact.
set -eu
P=/mnt/d/MatePad11/HarmonyOS7-DBY-W09
H=$P/work/boot-image/h7
cp "$H/h7_preinit_v117.c" "$H/h7_preinit_v119.c"
python3 - "$H/h7_preinit_v119.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()

# 1) include ptrace tracer after mlog()
anchor = 'static void mlog(const char *tag, i64 val)'
i = s.index(anchor)
j = s.index('\n}\n', i) + 3
s = s[:j] + '\n#include "ptrace_block.h"\n' + s[j:]

# 2) slow down non-samgr services (keep table intact, no deletions)
old_delays = '''        svc_paths[0] = "/system/bin/samgr";            svc_delays[0] = 18000; svc_tags[0] = "samgr";
        svc_paths[1] = "/system/bin/hdf_devmgr";       svc_delays[1] = 20000; svc_tags[1] = "hdf";
        svc_paths[2] = "/vendor/bin/hdf_devhost";      svc_delays[2] = 22000; svc_tags[2] = "composer";
        svc_paths[3] = "/vendor/bin/hdf_devhost";      svc_delays[3] = 24000; svc_tags[3] = "allocator";
        svc_paths[4] = "/system/bin/render_service";   svc_delays[4] = 26000; svc_tags[4] = "render";'''
assert old_delays in s, "delay table not found"
new_delays = '''        svc_paths[0] = "/system/bin/samgr";            svc_delays[0] = 15000; svc_tags[0] = "samgr";
        svc_paths[1] = "/system/bin/hdf_devmgr";       svc_delays[1] = 600000; svc_tags[1] = "hdf";
        svc_paths[2] = "/vendor/bin/hdf_devhost";      svc_delays[2] = 600000; svc_tags[2] = "composer";
        svc_paths[3] = "/vendor/bin/hdf_devhost";      svc_delays[3] = 600000; svc_tags[3] = "allocator";
        svc_paths[4] = "/system/bin/render_service";   svc_delays[4] = 600000; svc_tags[4] = "render";'''
s = s.replace(old_delays, new_delays, 1)

# 3) insert ptrace launch before the chroot+exec init marker
marker = '    /* chroot and exec the H7 second-stage init as PID1 */'
assert marker in s, "chroot marker not found"
s = s.replace(marker, '''    /* v119: ptrace-trace hdf_devmgr startup */
    g_pt_target = "/system/bin/hdf_devmgr";
    g_pt_delay_ms = 18000;
    ptrace_launch();

''' + marker, 1)
p.write_text(s)
print("v119 written")
PY
grep -n 'ptrace_launch();\|g_pt_target = ' "$H/h7_preinit_v119.c" | head

cd "$P"
bash work/harness-v2/tools/build_probe_image.sh --tag ds131 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v119.c 2>&1 | tail -4
