#!/bin/bash
set -eu
H=/mnt/d/MatePad11/HarmonyOS7-DBY-W09/work/boot-image/h7
python3 - "$H/h7_preinit_v97.c" <<'PY'
import pathlib, sys
p = pathlib.Path(sys.argv[1])
s = p.read_text()
if 'g_oobe_preopened_fd' not in s.split('#include "fb_screen.h"')[0]:
    # insert definition right after the includes block that precedes fb_screen.h usage
    anchor = '/* task-26: create /dev/input/eventN nodes from sysfs (no devtmpfs in recovery) */'
    add = 'static int g_oobe_preopened_fd = -1;\n'
    if anchor in s:
        s = s.replace(anchor, add + anchor, 1)
    else:
        # fallback: before first use of fb_screen_child
        idx = s.index('fb_screen_child')
        s = s[:idx] + add + s[idx:]
    p.write_text(s)
    print("added g_oobe_preopened_fd")
else:
    print("already present")
PY
cd /mnt/d/MatePad11/HarmonyOS7-DBY-W09
bash work/harness-v2/tools/build_probe_image.sh --tag ds109 \
  --plan work/lead-analysis/plans/ds84.txt --deadman 150 \
  --base work/boot-image/h7/h7_preinit_v97.c 2>&1 | tail -4
